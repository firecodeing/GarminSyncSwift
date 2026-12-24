import Domain
import Foundation
import GarminCore
import Synchronization
import UIKit

/// Drives a user-started live metrics session through the BLE communicator.
///
/// Concurrency model: `RealtimeMetricsSession` stays confined to the BLE
/// serial delegate queue (where `CommunicatorV2` and its callbacks live), so
/// live samples arrive queue-confined. Samples are aggregated and throttled
/// there — no per-sample `Task { @MainActor }` hop — and published through
/// async streams with thread-safe yield, consumed by Main-actor consumers.
/// The session stops on user stop, on watch disconnect, and when the app is
/// backgrounded. Live samples are display-only (no persistence, no HealthKit
/// export).
///
/// `@unchecked Sendable` with a documented safety invariant: every piece of
/// mutable state is either confined to the BLE delegate queue (`session`,
/// the throttle state) or mutex-protected (`StreamState` storages);
/// `bleRepository` is only used to read its streams and to enqueue onto its
/// delegate queue. Removal plan: once the communicator/session types are
/// `Sendable`, the annotation can be dropped.
public final class LiveMetricsService: LiveMetricsRepository, @unchecked Sendable {
    /// Minimum interval between published snapshots. Samples arriving within
    /// the interval are coalesced into one trailing publication, so a
    /// high-rate notification stream cannot flood stream consumers.
    private static let publishInterval: TimeInterval = 1.0

    private let snapshotStorage = StreamState<LiveMetricsSnapshot?>(nil)
    private let isActiveStorage = StreamState<Bool>(false)
    private let unsupportedMetricsStorage = StreamState<Set<LiveMetric>>([])

    public var snapshot: AsyncStream<LiveMetricsSnapshot?> {
        snapshotStorage.stream
    }

    public var isActive: AsyncStream<Bool> {
        isActiveStorage.stream
    }

    public var unsupportedMetrics: AsyncStream<Set<LiveMetric>> {
        unsupportedMetricsStorage.stream
    }

    private let bleRepository: BLEGarminRepository
    /// BLE-queue-confined state: only touched on the BLE delegate queue (the
    /// session object is queue-confined with `CommunicatorV2`).
    private var session: RealtimeMetricsSession?
    private var isActiveOnQueue = false
    private var pendingSnapshot: LiveMetricsSnapshot?
    private var lastPublishedAt: Date?
    private var trailingPublishItem: DispatchWorkItem?
    /// `var` with a default so every stored property is initialized before
    /// the observer block below (which captures `self` weakly) is registered.
    private var backgroundObserver: NSObjectProtocol? = nil

    private var bleQueue: DispatchQueue? {
        bleRepository.central?.delegateQueue
    }

    public init(bleRepository: BLEGarminRepository) {
        self.bleRepository = bleRepository
        // Replaces the Combine sink: stop the session when the watch
        // disconnects. The subscription task captures only `Sendable`
        // values, so it needs no Main-actor entry. The stream replays its
        // current value on subscription; that initial snapshot is not a
        // disconnect event (no session exists yet — the base Combine sink
        // received it synchronously at subscribe time, before any start),
        // so it is skipped and only subsequent states stop the session.
        Task { @concurrent [weak self] in
            var isInitialSnapshot = true
            for await state in bleRepository.connectionState {
                if isInitialSnapshot {
                    isInitialSnapshot = false
                    continue
                }
                guard state != .connected else { continue }
                await self?.stop()
            }
        }
        backgroundObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: nil
        ) { [weak self] _ in
            Task { @concurrent [weak self] in
                await self?.stop()
            }
        }
    }

    deinit {
        if let backgroundObserver {
            NotificationCenter.default.removeObserver(backgroundObserver)
        }
    }

    // MARK: - Commands (hop onto the BLE delegate queue)

    /// Runs `work` on the BLE delegate queue and resumes the awaiting task
    /// once the work has run. The continuation is resumed exactly once;
    /// `DispatchWorkItem` keeps the hop out of `@Sendable` closure-capture
    /// checking.
    private func hopToBLEQueue(_ work: @escaping () -> Void) async {
        guard let queue = bleQueue else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            queue.async(execute: DispatchWorkItem {
                work()
                continuation.resume()
            })
        }
    }

    public func start() async {
        await hopToBLEQueue(startOnQueue)
    }

    public func stop() async {
        await hopToBLEQueue(stopOnQueue)
    }

    // MARK: - BLE-queue-confined session state

    private func startOnQueue() {
        guard !isActiveOnQueue else { return }
        // A non-nil communicator means the watch is connected (it is set on
        // `didConnect` and cleared on disconnect).
        guard let communicator = bleRepository.communicator else { return }
        let session = RealtimeMetricsSession(communicator: communicator)
        session.onSnapshot = { [weak self] core in
            self?.handleSnapshot(core)
        }
        session.onEnded = { [weak self] in
            self?.handleEnded()
        }
        session.onSupportChanged = { [weak self] services in
            self?.handleSupportChanged(services)
        }
        self.session = session
        isActiveOnQueue = true
        isActiveStorage.value = true
        session.start()
    }

    private func stopOnQueue() {
        guard isActiveOnQueue else { return }
        session?.stop()
        handleEnded()
    }

    /// Called on the BLE delegate queue for every merged sample: throttle and
    /// publish through the stream — no Main-actor hop.
    private func handleSnapshot(_ core: RealtimeMetricsSnapshot) {
        guard isActiveOnQueue else { return }
        pendingSnapshot = Self.map(core)
        let now = Date()
        if let lastPublishedAt {
            let remaining = Self.publishInterval - now.timeIntervalSince(lastPublishedAt)
            if remaining > 0 {
                scheduleTrailingPublish(after: remaining)
                return
            }
        }
        publishPending()
    }

    private func scheduleTrailingPublish(after delay: TimeInterval) {
        guard trailingPublishItem == nil, let queue = bleQueue else { return }
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.trailingPublishItem = nil
            self.publishPending()
        }
        trailingPublishItem = item
        queue.asyncAfter(deadline: .now() + delay, execute: item)
    }

    /// Caller is on the BLE delegate queue.
    private func publishPending() {
        trailingPublishItem?.cancel()
        trailingPublishItem = nil
        guard let snapshot = pendingSnapshot else { return }
        pendingSnapshot = nil
        lastPublishedAt = Date()
        snapshotStorage.value = snapshot
    }

    private func handleSupportChanged(_ services: Set<CommunicatorService>) {
        guard isActiveOnQueue else { return }
        unsupportedMetricsStorage.value = Set(services.compactMap(liveMetric(for:)))
    }

    private func handleEnded() {
        guard isActiveOnQueue else { return }
        session = nil
        isActiveOnQueue = false
        pendingSnapshot = nil
        trailingPublishItem?.cancel()
        trailingPublishItem = nil
        isActiveStorage.value = false
        snapshotStorage.value = nil
        unsupportedMetricsStorage.value = []
    }

    private func liveMetric(for service: CommunicatorService) -> LiveMetric? {
        switch service {
        case .realtimeHeartRate: return .heartRate
        case .realtimeSteps: return .steps
        case .realtimeCalories: return .calories
        case .realtimeFloors: return .floors
        case .realtimeBodyBattery: return .bodyBattery
        default: return nil
        }
    }

    private static func map(_ core: RealtimeMetricsSnapshot) -> LiveMetricsSnapshot {
        LiveMetricsSnapshot(
            heartRate: core.heartRate.map { Int($0.heartRate) },
            steps: core.steps.map { Int($0.steps) },
            calories: core.calories.map { Int($0.totalCalories) },
            activeCalories: core.calories.map { Int($0.activeCalories) },
            floorsAscended: core.floors.map { Int($0.ascended) },
            floorsDescended: core.floors.map { Int($0.descended) },
            bodyBattery: core.bodyBattery.flatMap { $0.level }.map { Int($0) }
        )
    }
}
