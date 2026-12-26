import Foundation
import Testing
@testable import Domain

struct DeviceRegistrationUseCaseTests {
    @Test
    func executeReturnsSnapshotWithStream() async {
        let store = DeviceRegistrationRepositoryMock()
        store.underlyingIsDeviceRegistered = false
        let source = TestStreamSource<Bool>(replay: true)
        source.yield(false)
        store.underlyingIsDeviceRegisteredStream = source.stream
        let sut = DeviceRegistrationUseCase(store: store)

        let snapshot = sut.execute()

        let collector = StreamCollector<Bool>()
        _ = startCollecting(snapshot.isDeviceRegistered, into: collector)
        #expect(await waitUntil { collector.count == 1 })
        #expect(collector.values == [false])
    }

    @Test
    func snapshotStreamReflectsStoreState() async {
        let store = DeviceRegistrationRepositoryMock()
        store.underlyingIsDeviceRegistered = false
        let source = TestStreamSource<Bool>(replay: true)
        source.yield(false)
        store.underlyingIsDeviceRegisteredStream = source.stream
        store.markDeviceRegisteredVoidClosure = { source.yield(true) }
        store.forgetDeviceVoidClosure = { source.yield(false) }
        let sut = DeviceRegistrationUseCase(store: store)
        let snapshot = sut.execute()

        let collector = StreamCollector<Bool>()
        _ = startCollecting(snapshot.isDeviceRegistered, into: collector)
        #expect(await waitUntil { collector.count == 1 })

        await store.markDeviceRegistered()
        await store.forgetDevice()

        #expect(await waitUntil { collector.count == 3 })
        #expect(collector.values == [false, true, false])
    }
}
