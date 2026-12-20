import Combine
import Foundation

@MainActor
final class DeviceRegistrationViewModel: ObservableObject {
    @Published var isDeviceRegistered = false

    private var cancellables: Set<AnyCancellable> = []

    init(useCase: DeviceRegistrationUseCaseProtocol) {
        useCase.isDeviceRegistered
            .sink { [weak self] value in
                self?.isDeviceRegistered = value
            }
            .store(in: &cancellables)
    }
}
