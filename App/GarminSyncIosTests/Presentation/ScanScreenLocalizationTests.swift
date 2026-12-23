import Foundation
import Testing
@testable import GarminSyncIos

/// Verifies the plural rules behind the scan screen's device count text
/// resolve from the bundled `Plurals.stringsdict`: the singular form for one
/// device, the plural form otherwise. If the stringsdict is dropped from the
/// app target or the key or table name drifts, the lookup returns the raw
/// key and these expectations fail.
struct ScanScreenLocalizationTests {
    @Test
    func deviceCountIsSingularForOneDevice() {
        #expect(localizedDeviceCount(1) == "1 device found")
    }

    @Test
    func deviceCountIsPluralForMultipleDevices() {
        #expect(localizedDeviceCount(3) == "3 devices found")
    }

    @Test
    func deviceCountIsPluralForZeroDevices() {
        #expect(localizedDeviceCount(0) == "0 devices found")
    }
}
