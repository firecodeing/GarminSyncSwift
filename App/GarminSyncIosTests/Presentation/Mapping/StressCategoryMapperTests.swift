import SwiftUI
import Testing
@testable import GarminSyncIos

struct StressCategoryMapperTests {
    @Test
    func labelMatchesGarminRanges() {
        #expect(StressCategoryMapper.label(for: 0) == String(localized: "rest"))
        #expect(StressCategoryMapper.label(for: 25) == String(localized: "rest"))
        #expect(StressCategoryMapper.label(for: 26) == String(localized: "low"))
        #expect(StressCategoryMapper.label(for: 50) == String(localized: "low"))
        #expect(StressCategoryMapper.label(for: 51) == String(localized: "medium"))
        #expect(StressCategoryMapper.label(for: 75) == String(localized: "medium"))
        #expect(StressCategoryMapper.label(for: 76) == String(localized: "high"))
        #expect(StressCategoryMapper.label(for: 100) == String(localized: "high"))
    }

    @Test
    func colorMatchesGarminRanges() {
        #expect(StressCategoryMapper.color(for: 10) == Color(.systemGreen))
        #expect(StressCategoryMapper.color(for: 40) == Color(.systemYellow))
        #expect(StressCategoryMapper.color(for: 60) == Color(.systemOrange))
        #expect(StressCategoryMapper.color(for: 90) == Color(.systemRed))
    }
}
