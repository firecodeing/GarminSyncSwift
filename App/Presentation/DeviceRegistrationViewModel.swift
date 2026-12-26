import Domain
import Foundation

@MainActor
public final class DeviceRegistrationViewModel: ObservableObject {
    /// Starts from the store's current value, so a launch with a
    /// registered watch renders the main tab view on its first frame —
    /// the async stream only carries later changes (pairing, forget).
    @Published var isDeviceRegistered: Bool

    private let forgetDeviceUseCase: ForgetDeviceUseCaseProtocol
    /// Structured subscription to the registration stream; cancelled with
    /// the view model. The loop body writes `@Published` state, so the
    /// task keeps the inherited Main-actor entry.
    private var stateTask: Task<Void, Never>?

    public init(
        useCase: DeviceRegistrationUseCaseProtocol,
        forgetDeviceUseCase: ForgetDeviceUseCaseProtocol
    ) {
        self.forgetDeviceUseCase = forgetDeviceUseCase
        let snapshot = useCase.execute()
        isDeviceRegistered = snapshot.isDeviceRegisteredNow
        stateTask = Task { [weak self] in
            for await value in snapshot.isDeviceRegistered {
                self?.isDeviceRegistered = value
            }
        }
    }

    func forgetDevice() {
        let useCase = forgetDeviceUseCase
        Task { @concurrent in
            await useCase.execute()
        }
    }
}
