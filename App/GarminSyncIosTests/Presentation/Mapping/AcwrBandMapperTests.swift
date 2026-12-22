import Foundation
import Testing
@testable import GarminSyncIos

struct AcwrBandMapperTests {
    @Test
    func labelMatchesBand() {
        #expect(AcwrBandMapper.label(for: .high) == String(localized: "High"))
        #expect(AcwrBandMapper.label(for: .low) == String(localized: "Low"))
        #expect(AcwrBandMapper.label(for: .sustainable) == String(localized: "Sustainable"))
        #expect(AcwrBandMapper.label(for: .intermediate) == String(localized: "Intermediate"))
    }
}
