// sourcery: AutoMockable
@MainActor
protocol PresentTransientAlertUseCaseProtocol {
    func execute(title: String, message: String)
}

// sourcery: AutoMockable
@MainActor
struct PresentTransientAlertUseCase: PresentTransientAlertUseCaseProtocol {
    private let repository: TransientAlertRepository

    init(repository: TransientAlertRepository) {
        self.repository = repository
    }

    func execute(title: String, message: String) {
        repository.present(TransientAlert(title: title, message: message))
    }
}
