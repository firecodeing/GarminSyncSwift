import Testing
@testable import GarminSyncIos

struct AppTabTests {
    @Test
    func visibleTabsWhenNotRegisteredIncludesScan() {
        #expect(AppTab.visibleTabs(isDeviceRegistered: false) == [.dashboard, .scan, .settings])
    }

    @Test
    func visibleTabsWhenRegisteredExcludesScan() {
        #expect(AppTab.visibleTabs(isDeviceRegistered: true) == [.dashboard, .settings])
    }
}
