import Foundation
import Testing
@testable import GarminCore

@Suite("Garmin file type monitoring family")
struct GarminFileTypeMonitoringTests {
    @Test
    func monitoringFamilyMembership() {
        #expect(GarminFileType.monitor.isMonitoringFile)
        #expect(GarminFileType.monitorA.isMonitoringFile)
        #expect(GarminFileType.monitorDaily.isMonitoringFile)
        #expect(GarminFileType.metrics.isMonitoringFile)
        #expect(GarminFileType.device58.isMonitoringFile)
        #expect(GarminFileType.summary.isMonitoringFile)
        #expect(GarminFileType.totals.isMonitoringFile)
        #expect(!GarminFileType.activity.isMonitoringFile)
        #expect(!GarminFileType.sleep.isMonitoringFile)
        #expect(!GarminFileType.hrvStatus.isMonitoringFile)
    }

    @Test
    func recentlyModifiedMonitoringFileIsActive() {
        let now = Date()
        // FIT-epoch seconds of five hours ago: inside the 24-hour window.
        let recent = UInt32(now.timeIntervalSince1970 - 631_065_600 - 5 * 3_600)
        #expect(GarminFileType.isActiveMonitoringFile(.monitor, modifiedTime: recent, now: now))
    }

    @Test
    func closedMonitoringFileIsNotActive() {
        let now = Date()
        // Modified 25 hours ago: the daily file is closed, it can be
        // flagged synced and never re-downloads.
        let old = UInt32(now.timeIntervalSince1970 - 631_065_600 - 25 * 3_600)
        #expect(!GarminFileType.isActiveMonitoringFile(.monitor, modifiedTime: old, now: now))
    }

    @Test
    func nonMonitoringAndMissingInputsAreNeverActive() {
        let now = Date()
        let recent = UInt32(now.timeIntervalSince1970 - 631_065_600)
        // A recent ACTIVITY file flags synced as usual: activity files are
        // final once written.
        #expect(!GarminFileType.isActiveMonitoringFile(.activity, modifiedTime: recent, now: now))
        // Without a resolved type or a modification time, keep the old
        // behavior of flagging everything.
        #expect(!GarminFileType.isActiveMonitoringFile(nil, modifiedTime: recent, now: now))
        #expect(!GarminFileType.isActiveMonitoringFile(.monitor, modifiedTime: nil, now: now))
    }
}
