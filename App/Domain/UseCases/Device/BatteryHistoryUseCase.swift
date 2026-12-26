import Foundation

// sourcery: AutoMockable
/// Read access to the watch battery's persisted history, for screens that
/// render the battery over time.
public protocol BatteryHistoryUseCaseProtocol: Sendable {
    func execute(deviceId: String, since: Date) async -> [WatchBatterySample]
}

// sourcery: AutoMockable
/// Thin use case over the battery history query: the presentation layer
/// never references a repository protocol directly.
public struct BatteryHistoryUseCase: BatteryHistoryUseCaseProtocol {
    private let repository: any BatteryHistoryRepository

    public init(repository: any BatteryHistoryRepository) {
        self.repository = repository
    }

    public func execute(deviceId: String, since: Date) async -> [WatchBatterySample] {
        await repository.batterySamples(deviceId: deviceId, since: since)
    }
}
