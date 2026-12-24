import Foundation

/// The transient-alert stream of a ``TransientAlertRepository``, exposed
/// as a single snapshot so a consumer subscribes once.
public struct TransientAlertsSnapshot {
    public let alerts: AsyncStream<TransientAlert>
}

// sourcery: AutoMockable
public protocol TransientAlertsUseCaseProtocol: Sendable {
    func execute() -> TransientAlertsSnapshot
}

// sourcery: AutoMockable
public struct TransientAlertsUseCase: TransientAlertsUseCaseProtocol {
    private let repository: any TransientAlertRepository

    public init(repository: any TransientAlertRepository) {
        self.repository = repository
    }

    public func execute() -> TransientAlertsSnapshot {
        TransientAlertsSnapshot(alerts: repository.alerts)
    }
}
