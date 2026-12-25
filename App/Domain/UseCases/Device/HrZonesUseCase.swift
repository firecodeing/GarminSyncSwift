import Foundation

// sourcery: AutoMockable
/// Read access to the watch's persisted heart-rate zone configuration, for
/// screens that shade charts by the user's real zones.
public protocol HrZonesUseCaseProtocol: Sendable {
    func execute(deviceId: String) async -> HeartRateZones?
}

// sourcery: AutoMockable
/// Thin use case over the HR zone query: the presentation layer never
/// references a repository protocol directly.
public struct HrZonesUseCase: HrZonesUseCaseProtocol {
    private let repository: any HrZoneRepository

    public init(repository: any HrZoneRepository) {
        self.repository = repository
    }

    public func execute(deviceId: String) async -> HeartRateZones? {
        await repository.latestHrZones(deviceId: deviceId)
    }
}
