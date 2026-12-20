import Combine
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct DeviceRegistrationUseCaseTests {
    @Test
    func executeReturnsSnapshotWithPublisher() {
        let store = StubDeviceRegistrationRepository()
        let sut = DeviceRegistrationUseCase(store: store)

        let snapshot = sut.execute()

        #expect(snapshot.isDeviceRegistered != nil)
    }

    @Test
    func snapshotPublisherReflectsStoreState() {
        let store = StubDeviceRegistrationRepository()
        let sut = DeviceRegistrationUseCase(store: store)
        let snapshot = sut.execute()

        var values: [Bool] = []
        let cancellable = snapshot.isDeviceRegistered.sink { value in
            values.append(value)
        }
        defer { withExtendedLifetime(cancellable) {} }

        store.markDeviceRegistered()
        store.forgetDevice()

        #expect(values == [false, true, false])
    }
}
