import Testing
@testable import GarminSyncIos

struct SyncSettingsViewTests {
    @Test
    func stopDisabledOnlyWhileSyncIsNotBusy() {
        #expect(SyncControlAvailability.stopDisabled(isSyncBusy: false))
        #expect(!SyncControlAvailability.stopDisabled(isSyncBusy: true))
    }

    @Test
    func syncDisabledWhenDisconnectedOrBusy() {
        #expect(SyncControlAvailability.syncDisabled(connectionState: .disconnected, isSyncBusy: false))
        #expect(SyncControlAvailability.syncDisabled(connectionState: .connecting, isSyncBusy: false))
        #expect(SyncControlAvailability.syncDisabled(connectionState: .reconnecting, isSyncBusy: false))
        #expect(SyncControlAvailability.syncDisabled(connectionState: .connected, isSyncBusy: true))
        #expect(!SyncControlAvailability.syncDisabled(connectionState: .connected, isSyncBusy: false))
    }
}
