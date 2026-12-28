import Foundation

// sourcery: AutoMockable
/// The shared source of the watch-reported HRV night average: the dashboard
/// summary and the HRV detail screen both read the same persisted summary
/// entries through this use case, so the two screens never show different
/// numbers for the same night.
public protocol HrvNightSummaryUseCaseProtocol: Sendable {
    /// The most recent watch-reported HRV summary, or nil when none is
    /// persisted.
    func latest(deviceId: String) async -> MyDayStatsSnapshot.HrvSummary?
    /// The watch-reported HRV summary dated within the calendar day
    /// containing `day`, or nil when the watch reported no summary for
    /// that night.
    func forDay(deviceId: String, day: Date) async -> MyDayStatsSnapshot.HrvSummary?
}

/// Delegates to the repository. Not Main-actor-isolated: presentation
/// invokes it from a `Task { @concurrent }` scope.
public struct HrvNightSummary: HrvNightSummaryUseCaseProtocol {
    private let repository: any MyDayStatsRepository

    public init(repository: any MyDayStatsRepository) {
        self.repository = repository
    }

    public func latest(deviceId: String) async -> MyDayStatsSnapshot.HrvSummary? {
        await repository.latestHrvSummary(deviceId: deviceId)
    }

    public func forDay(deviceId: String, day: Date) async -> MyDayStatsSnapshot.HrvSummary? {
        await repository.hrvSummary(deviceId: deviceId, forDay: day)
    }
}
