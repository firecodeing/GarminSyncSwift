import Foundation

// sourcery: AutoMockable
/// Read access to the user's synced daily goals, for screens that render
/// against them. The use case returns only what the watch synced; the
/// presentation layer falls back to the `ActivityGoals` design constants
/// when a goal is nil.
public protocol UserGoalsUseCaseProtocol: Sendable {
    func stepGoal(deviceId: String) async -> Int?
    func activeEnergyGoal(deviceId: String) async -> Int?
}

// sourcery: AutoMockable
/// Thin use case over the goals query of the My Day repository: the
/// presentation layer never references a repository protocol directly.
public struct UserGoalsUseCase: UserGoalsUseCaseProtocol {
    private let repository: any MyDayStatsRepository

    public init(repository: any MyDayStatsRepository) {
        self.repository = repository
    }

    public func stepGoal(deviceId: String) async -> Int? {
        await repository.latestGoals(deviceId: deviceId)?.stepsGoal
    }

    public func activeEnergyGoal(deviceId: String) async -> Int? {
        await repository.latestGoals(deviceId: deviceId)?.activeEnergyGoal
    }
}
