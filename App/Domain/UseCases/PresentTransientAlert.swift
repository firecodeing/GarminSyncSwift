// sourcery: AutoMockable
public protocol PresentTransientAlertUseCaseProtocol: Sendable {
    func execute(_ alert: TransientAlert)
}

// sourcery: AutoMockable
public struct PresentTransientAlertUseCase: PresentTransientAlertUseCaseProtocol {
    private let repository: any TransientAlertRepository

    public init(repository: any TransientAlertRepository) {
        self.repository = repository
    }

    public func execute(_ alert: TransientAlert) {
        repository.present(alert)
    }
}
