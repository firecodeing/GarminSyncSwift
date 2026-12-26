import Domain
import Foundation

@MainActor
public final class DeviceRegistrationViewModel: ObservableObject {
    /// The app root the registration state selects: the setup scan flow
    /// while no device is registered, the main tabs once one is.
    enum RootScreen: Equatable {
        case setupScan
        case mainTabs
    }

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

    /// The root screen derived from the registration state; the app root
    /// switches on this instead of reading `isDeviceRegistered`.
    var rootScreen: RootScreen {
        isDeviceRegistered ? .mainTabs : .setupScan
    }

    func forgetDevice() {
        let useCase = forgetDeviceUseCase
        Task { @concurrent in
            await useCase.execute()
        }
    }
}
