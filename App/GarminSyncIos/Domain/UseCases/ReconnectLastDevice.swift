@MainActor
protocol ReconnectLastDeviceUseCase {
    func execute()
}

@MainActor
struct ReconnectLastDevice: ReconnectLastDeviceUseCase {
    private let repository: GarminDeviceRepository

    init(repository: GarminDeviceRepository) {
        self.repository = repository
    }

    func execute() {
        repository.reconnectToLastDevice()
    }
}
