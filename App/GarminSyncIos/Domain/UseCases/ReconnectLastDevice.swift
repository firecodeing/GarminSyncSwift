// sourcery: AutoMockable
@MainActor
protocol ReconnectLastDeviceUseCaseProtocol {
    func execute()
}

@MainActor
struct ReconnectLastDeviceUseCase: ReconnectLastDeviceUseCaseProtocol {
    private let repository: GarminDeviceRepository

    init(repository: GarminDeviceRepository) {
        self.repository = repository
    }

    func execute() {
        repository.reconnectToLastDevice()
    }
}
