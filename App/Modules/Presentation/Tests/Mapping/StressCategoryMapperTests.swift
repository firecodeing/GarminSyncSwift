import SwiftUI
import Testing
@testable import Presentation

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
}
