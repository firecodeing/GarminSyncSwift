// sourcery: AutoMockable
protocol PresentTransientAlertUseCaseProtocol: Sendable {
    func execute(title: String, message: String)
}

// sourcery: AutoMockable
struct PresentTransientAlertUseCase: PresentTransientAlertUseCaseProtocol {
    private let repository: any TransientAlertRepository

    init(repository: any TransientAlertRepository) {
        self.repository = repository
    }

    func execute(title: String, message: String) {
        repository.present(TransientAlert(title: title, message: message))
    }
}
