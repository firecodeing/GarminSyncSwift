import Foundation
import Testing
@testable import GarminSyncIos

struct DurationFormattersTests {
    @Test
    func longFormatsHoursAndMinutes() {
        #expect(DurationFormatters.long(7 * 3_600 + 33 * 60) == "7 hr 33 min")
    }

    @Test
    func longFormatsMinutesOnlyBelowOneHour() {
        #expect(DurationFormatters.long(33 * 60) == "33 min")
    }

    @Test
    func detailedFormatsHoursAndZeroPaddedMinutes() {
        #expect(DurationFormatters.detailed(3_900) == "1h 05m")
    }

    @Test
    func detailedFormatsMinutesOnlyBelowOneHour() {
        #expect(DurationFormatters.detailed(300) == "5m")
    }

    @Test
    func compactFormatsHoursAndZeroPaddedMinutes() {
        #expect(DurationFormatters.compact(4_320) == "1h12m")
    }

    @Test
    func compactFormatsMinutesOnlyBelowOneHour() {
        #expect(DurationFormatters.compact(1_440) == "24m")
    }
}
