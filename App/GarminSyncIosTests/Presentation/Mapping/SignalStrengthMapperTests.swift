import SwiftUI
import Testing
@testable import GarminSyncIos

struct SignalStrengthMapperTests {
    @Test
    func tintMatchesSignalRanges() {
        #expect(SignalStrengthMapper.tint(for: -50) == .green)
        #expect(SignalStrengthMapper.tint(for: -60) == .green)
        #expect(SignalStrengthMapper.tint(for: -70) == .orange)
        #expect(SignalStrengthMapper.tint(for: -75) == .orange)
        #expect(SignalStrengthMapper.tint(for: -90) == .red)
    }
}
