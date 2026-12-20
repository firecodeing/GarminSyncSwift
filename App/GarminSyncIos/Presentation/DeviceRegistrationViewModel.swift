import Combine
import Foundation

@MainActor
final class DeviceRegistrationViewModel: ObservableObject {
    @Published var isDeviceRegistered = false

    private let forgetDeviceUseCase: ForgetDeviceUseCaseProtocol
    private var cancellables: Set<AnyCancellable> = []

    init(
        useCase: DeviceRegistrationUseCaseProtocol,
        forgetDeviceUseCase: ForgetDeviceUseCaseProtocol
    ) {
        self.forgetDeviceUseCase = forgetDeviceUseCase
        let snapshot = useCase.execute()
        snapshot.isDeviceRegistered
            .sink { [weak self] value in
                self?.isDeviceRegistered = value
            }
            .store(in: &cancellables)
    }

    func forgetDevice() {
        forgetDeviceUseCase.execute()
    }
}
