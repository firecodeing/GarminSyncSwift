/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift port for garmin_sync_ios.

 This file is part of Gadgetbridge, ported under the terms of the
 GNU Affero General Public License as published by the Free Software
 Foundation, either version 3 of the License, or (at your option) any
 later version.

 This program is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU Affero General Public License for more details.

 You should have received a copy of the GNU Affero General Public License
 along with this program.  If not, see <https://www.gnu.org/licenses/>. */

/// Coordinates a user-started live metrics session: registers the five
/// realtime metric services on a communicator, merges their samples into a
/// snapshot, and closes everything when the session ends.
///
/// The session ends when `stop()` is called or when the watch closes any of
/// the five services (including a close-all on reconnect). After the session
/// ends no further snapshots are published; a new session must be started.
///
/// A service registration the watch rejects does not end the session: the
/// service is recorded in `unsupportedServices` and published through
/// `onSupportChanged` so callers can hide the matching metric.
public final class RealtimeMetricsSession {
    /// Called with the merged snapshot whenever a metric sample arrives.
    public var onSnapshot: ((RealtimeMetricsSnapshot) -> Void)?
    /// Called once when the session ends (user stop or watch-initiated close).
    public var onEnded: (() -> Void)?
    /// Called with the current unsupported set whenever a registration is
    /// rejected by the watch.
    public var onSupportChanged: ((Set<CommunicatorService>) -> Void)?

    public private(set) var isActive = false
    /// Metric services the watch rejected at registration. Their samples can
    /// never arrive; the session keeps running for the remaining services.
    public private(set) var unsupportedServices: Set<CommunicatorService> = []

    private let communicator: CommunicatorV2
    private var snapshot = RealtimeMetricsSnapshot()
    private var writers: [CommunicatorService: ServiceWriter] = [:]

    public init(communicator: CommunicatorV2) {
        self.communicator = communicator
    }

    /// Registers exactly the five realtime metric services, each with its
    /// parser callback. Does nothing if the session is already active.
    public func start() {
        guard !isActive else { return }
        isActive = true
        snapshot = RealtimeMetricsSnapshot()
        unsupportedServices = []

        let heartRate = RealtimeHeartRateCallback()
        heartRate.onSample = { [weak self] in self?.updateHeartRate($0) }
        heartRate.onConnected = { [weak self] in self?.didConnect($0, service: .realtimeHeartRate) }
        heartRate.onServiceClosed = { [weak self] in self?.serviceClosed(.realtimeHeartRate) }
        heartRate.onRegistrationFailure = { [weak self] _ in self?.registrationFailed(.realtimeHeartRate) }
        communicator.registerService(.realtimeHeartRate, callback: heartRate)

        let steps = RealtimeStepsCallback()
        steps.onSample = { [weak self] in self?.updateSteps($0) }
        steps.onConnected = { [weak self] in self?.didConnect($0, service: .realtimeSteps) }
        steps.onServiceClosed = { [weak self] in self?.serviceClosed(.realtimeSteps) }
        steps.onRegistrationFailure = { [weak self] _ in self?.registrationFailed(.realtimeSteps) }
        communicator.registerService(.realtimeSteps, callback: steps)

        let calories = RealtimeCaloriesCallback()
        calories.onSample = { [weak self] in self?.updateCalories($0) }
        calories.onConnected = { [weak self] in self?.didConnect($0, service: .realtimeCalories) }
        calories.onServiceClosed = { [weak self] in self?.serviceClosed(.realtimeCalories) }
        calories.onRegistrationFailure = { [weak self] _ in self?.registrationFailed(.realtimeCalories) }
        communicator.registerService(.realtimeCalories, callback: calories)

        let floors = RealtimeFloorsCallback()
        floors.onSample = { [weak self] in self?.updateFloors($0) }
        floors.onConnected = { [weak self] in self?.didConnect($0, service: .realtimeFloors) }
        floors.onServiceClosed = { [weak self] in self?.serviceClosed(.realtimeFloors) }
        floors.onRegistrationFailure = { [weak self] _ in self?.registrationFailed(.realtimeFloors) }
        communicator.registerService(.realtimeFloors, callback: floors)

        let bodyBattery = RealtimeBodyBatteryCallback()
        bodyBattery.onSample = { [weak self] in self?.updateBodyBattery($0) }
        bodyBattery.onConnected = { [weak self] in self?.didConnect($0, service: .realtimeBodyBattery) }
        bodyBattery.onServiceClosed = { [weak self] in self?.serviceClosed(.realtimeBodyBattery) }
        bodyBattery.onRegistrationFailure = { [weak self] _ in self?.registrationFailed(.realtimeBodyBattery) }
        communicator.registerService(.realtimeBodyBattery, callback: bodyBattery)
    }

    /// Closes all five services and ends the session. Safe to call when the
    /// session is not active; registrations still pending are closed when
    /// their connect callback arrives.
    public func stop() {
        isActive = false
        for writer in writers.values {
            writer.close()
        }
        writers.removeAll()
    }

    private func registrationFailed(_ service: CommunicatorService) {
        guard isActive else { return }
        guard unsupportedServices.insert(service).inserted else { return }
        onSupportChanged?(unsupportedServices)
    }

    private func didConnect(_ writer: ServiceWriter, service: CommunicatorService) {
        if isActive {
            writers[service] = writer
        } else {
            // The session was stopped while the registration was pending.
            writer.close()
        }
    }

    private func serviceClosed(_ service: CommunicatorService) {
        guard isActive else { return }
        isActive = false
        writers.removeValue(forKey: service)
        for writer in writers.values {
            writer.close()
        }
        writers.removeAll()
        onEnded?()
    }

    private func updateHeartRate(_ sample: RealtimeHeartRateSample) {
        guard isActive else { return }
        snapshot.heartRate = sample
        publish()
    }

    private func updateSteps(_ sample: RealtimeStepsSample) {
        guard isActive else { return }
        snapshot.steps = sample
        publish()
    }

    private func updateCalories(_ sample: RealtimeCaloriesSample) {
        guard isActive else { return }
        snapshot.calories = sample
        publish()
    }

    private func updateFloors(_ sample: RealtimeFloorsSample) {
        guard isActive else { return }
        snapshot.floors = sample
        publish()
    }

    private func updateBodyBattery(_ sample: RealtimeBodyBatterySample) {
        guard isActive else { return }
        snapshot.bodyBattery = sample
        publish()
    }

    private func publish() {
        onSnapshot?(snapshot)
    }
}
