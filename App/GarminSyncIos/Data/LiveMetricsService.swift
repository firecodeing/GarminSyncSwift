import Combine
import Foundation
import GarminCore
import UIKit

/// Drives a user-started live metrics session through the BLE communicator.
/// The session stops on user stop, on watch disconnect, and when the app is
/// backgrounded. Live samples are marshaled to the MainActor and republished;
/// they are display-only (no persistence, no HealthKit export).
@MainActor
final class LiveMetricsService: LiveMetricsRepository {
    let snapshotSubject = CurrentValueSubject<LiveMetricsSnapshot?, Never>(nil)
    let isActiveSubject = CurrentValueSubject<Bool, Never>(false)
    let unsupportedMetricsSubject = CurrentValueSubject<Set<LiveMetric>, Never>([])

    private let bleRepository: BLEGarminRepository
    private var session: RealtimeMetricsSession?
    private var cancellables: Set<AnyCancellable> = []

    init(bleRepository: BLEGarminRepository) {
        self.bleRepository = bleRepository
        bleRepository.connectionState.sink { [weak self] state in
            guard state != .connected else { return }
            self?.stop()
        }.store(in: &cancellables)
        NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)
            .sink { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.stop()
                }
            }
            .store(in: &cancellables)
    }

    var snapshot: AnyPublisher<LiveMetricsSnapshot?, Never> {
        snapshotSubject.eraseToAnyPublisher()
    }

    var isActive: AnyPublisher<Bool, Never> {
        isActiveSubject.eraseToAnyPublisher()
    }

    var unsupportedMetrics: AnyPublisher<Set<LiveMetric>, Never> {
        unsupportedMetricsSubject.eraseToAnyPublisher()
    }

    func start() {
        guard !isActiveSubject.value else { return }
        guard bleRepository.connectionStateSubject.value == .connected else { return }
        guard let communicator = bleRepository.communicator else { return }
        let session = RealtimeMetricsSession(communicator: communicator)
        session.onSnapshot = { [weak self] core in
            Task { @MainActor [weak self] in
                self?.publish(core)
            }
        }
        session.onEnded = { [weak self] in
            Task { @MainActor [weak self] in
                self?.handleEnded()
            }
        }
        session.onSupportChanged = { [weak self] services in
            Task { @MainActor [weak self] in
                self?.publishUnsupported(services)
            }
        }
        self.session = session
        isActiveSubject.send(true)
        session.start()
    }

    func stop() {
        guard isActiveSubject.value else { return }
        session?.stop()
        session = nil
        isActiveSubject.send(false)
        snapshotSubject.send(nil)
        unsupportedMetricsSubject.send([])
    }

    private func publish(_ core: RealtimeMetricsSnapshot) {
        guard isActiveSubject.value else { return }
        snapshotSubject.send(LiveMetricsSnapshot(
            heartRate: core.heartRate.map { Int($0.heartRate) },
            steps: core.steps.map { Int($0.steps) },
            calories: core.calories.map { Int($0.totalCalories) },
            activeCalories: core.calories.map { Int($0.activeCalories) },
            floorsAscended: core.floors.map { Int($0.ascended) },
            floorsDescended: core.floors.map { Int($0.descended) },
            bodyBattery: core.bodyBattery.flatMap { $0.level }.map { Int($0) }
        ))
    }

    private func publishUnsupported(_ services: Set<CommunicatorService>) {
        guard isActiveSubject.value else { return }
        unsupportedMetricsSubject.send(Set(services.compactMap(liveMetric(for:))))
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

    private func handleEnded() {
        guard isActiveSubject.value else { return }
        session = nil
        isActiveSubject.send(false)
        snapshotSubject.send(nil)
        unsupportedMetricsSubject.send([])
    }
}
