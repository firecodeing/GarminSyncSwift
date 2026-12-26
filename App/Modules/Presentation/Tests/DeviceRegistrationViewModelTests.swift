import Testing
@testable import Domain
@testable import Presentation

@MainActor
struct DeviceRegistrationViewModelTests {
    @Test
    func publishedFlagStartsFromTheSnapshotValue() async {
        let useCase = DeviceRegistrationUseCaseProtocolMock()
        let isDeviceRegistered = TestStreamSource<Bool>()
        useCase.executeDeviceRegistrationSnapshotReturnValue = DeviceRegistrationSnapshot(
            isDeviceRegisteredNow: true,
            isDeviceRegistered: isDeviceRegistered.stream
        )
        let forgetUseCase = ForgetDeviceUseCaseProtocolMock()

        let sut = DeviceRegistrationViewModel(useCase: useCase, forgetDeviceUseCase: forgetUseCase)

        // The first frame already carries the persisted registration: a
        // launch with a registered watch never flashes the pairing flow.
        #expect(sut.isDeviceRegistered == true)
    }

    @Test
    func publishedFlagFollowsUseCaseStream() async {
        let useCase = DeviceRegistrationUseCaseProtocolMock()
        let isDeviceRegistered = TestStreamSource<Bool>(replay: true)
        isDeviceRegistered.yield(false)
        useCase.executeDeviceRegistrationSnapshotReturnValue = DeviceRegistrationSnapshot(
            isDeviceRegisteredNow: true,
            isDeviceRegistered: isDeviceRegistered.stream
        )
        let forgetUseCase = ForgetDeviceUseCaseProtocolMock()
        let sut = DeviceRegistrationViewModel(useCase: useCase, forgetDeviceUseCase: forgetUseCase)

        isDeviceRegistered.yield(false)
        #expect(await waitUntil { sut.isDeviceRegistered == false })

        isDeviceRegistered.yield(true)
        #expect(await waitUntil { sut.isDeviceRegistered == true })

        isDeviceRegistered.yield(false)
        #expect(await waitUntil { sut.isDeviceRegistered == false })
    }

    @Test
    func publishedFlagReflectsPersistedRegistration() async {
        let store = DeviceRegistrationRepositoryMock()
        let isDeviceRegistered = TestStreamSource<Bool>(replay: true)
        isDeviceRegistered.yield(true)
        store.underlyingIsDeviceRegisteredStream = isDeviceRegistered.stream
        store.underlyingIsDeviceRegistered = true
        let useCase = DeviceRegistrationUseCase(store: store)
        let forgetUseCase = ForgetDeviceUseCase(store: store)

        let sut = DeviceRegistrationViewModel(useCase: useCase, forgetDeviceUseCase: forgetUseCase)

        // The synchronous store value is in the snapshot's start value.
        #expect(sut.isDeviceRegistered == true)
        #expect(await waitUntil { sut.isDeviceRegistered == true })
    }

    @Test
    func forgetDeviceCallsUseCase() async {
        let useCase = DeviceRegistrationUseCaseProtocolMock()
        let isDeviceRegistered = TestStreamSource<Bool>(replay: true)
        isDeviceRegistered.yield(false)
        useCase.executeDeviceRegistrationSnapshotReturnValue = DeviceRegistrationSnapshot(
            isDeviceRegisteredNow: false,
            isDeviceRegistered: isDeviceRegistered.stream
        )
        let forgetUseCase = ForgetDeviceUseCaseProtocolMock()
        let sut = DeviceRegistrationViewModel(useCase: useCase, forgetDeviceUseCase: forgetUseCase)
        #expect(await waitUntil { sut.isDeviceRegistered == false })

        sut.forgetDevice()

        #expect(await waitUntil { forgetUseCase.executeVoidCallsCount == 1 })
    }
}
