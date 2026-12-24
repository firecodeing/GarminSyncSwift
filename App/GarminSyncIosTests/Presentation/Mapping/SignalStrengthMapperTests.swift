import Testing
@testable import Presentation

struct SignalStrengthMapperTests {
    @Test
    func pillTintMatchesSignalRanges() {
        #expect(SignalStrengthMapper.pillTint(for: -50) == .good)
        #expect(SignalStrengthMapper.pillTint(for: -60) == .good)
        #expect(SignalStrengthMapper.pillTint(for: -70) == .info)
        #expect(SignalStrengthMapper.pillTint(for: -75) == .info)
        #expect(SignalStrengthMapper.pillTint(for: -90) == .warn)
    }
}
