import Testing
@testable import GarminSyncIos

struct SignalStrengthMapperTests {
    @Test
    func pillTintMatchesSignalRanges() {
        #expect(SignalStrengthMapper.pillTint(for: -50) == .green)
        #expect(SignalStrengthMapper.pillTint(for: -60) == .green)
        #expect(SignalStrengthMapper.pillTint(for: -70) == .orange)
        #expect(SignalStrengthMapper.pillTint(for: -75) == .orange)
        #expect(SignalStrengthMapper.pillTint(for: -90) == .red)
    }
}
