import Foundation
import Testing
@testable import Domain

/// Locks the HRV balance zone classification promoted onto the domain:
/// below the balanced range reads below, within it balanced, above it
/// above — the shared rule of the dashboard cards and the HRV detail
/// screen.
struct HrvBalanceZoneTests {
    private let baseline = (lower: 45.0, upper: 51.0)

    @Test
    func valuesBelowTheRangeLandBelow() {
        #expect(HrvBalanceZone.containing(38, baseline: baseline) == .below)
        #expect(HrvBalanceZone.containing(44.9, baseline: baseline) == .below)
    }

    @Test
    func valuesInsideTheRangeLandBalanced() {
        #expect(HrvBalanceZone.containing(45, baseline: baseline) == .balanced)
        #expect(HrvBalanceZone.containing(48, baseline: baseline) == .balanced)
        #expect(HrvBalanceZone.containing(51, baseline: baseline) == .balanced)
    }

    @Test
    func valuesAboveTheRangeLandAbove() {
        #expect(HrvBalanceZone.containing(51.1, baseline: baseline) == .above)
        #expect(HrvBalanceZone.containing(60, baseline: baseline) == .above)
    }
}
