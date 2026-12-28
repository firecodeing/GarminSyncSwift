import Foundation
import Testing
@testable import Domain

/// Locks the heart-rate zone classification promoted onto the domain:
/// the design boundaries, the watch-zone derivation, and the zone
/// containing a bpm value.
struct HeartRateZoneTests {
    @Test
    func designBoundariesClassifyTheHtmlConstants() {
        #expect(HeartRateZone.Zone.containing(79) == .low)
        #expect(HeartRateZone.Zone.containing(80) == .moderate)
        #expect(HeartRateZone.Zone.containing(99) == .moderate)
        #expect(HeartRateZone.Zone.containing(100) == .elevated)
        #expect(HeartRateZone.Zone.containing(129) == .elevated)
        #expect(HeartRateZone.Zone.containing(130) == .high)
        #expect(HeartRateZone.Zone.containing(150) == .high)
    }

    @Test
    func containingUsesTheGivenBoundaries() {
        let boundaries = HeartRateZone.Boundaries(
            lowUpper: 100,
            moderateUpper: 120,
            elevatedUpper: 140,
            domainTop: 160
        )
        #expect(HeartRateZone.Zone.containing(99, boundaries: boundaries) == .low)
        #expect(HeartRateZone.Zone.containing(100, boundaries: boundaries) == .moderate)
        #expect(HeartRateZone.Zone.containing(140, boundaries: boundaries) == .high)
    }

    @Test
    func fromZonesMergesTheFiveWatchZonesIntoFourBands() throws {
        let zones = HeartRateZones(
            maxHeartRate: 190,
            thresholdHeartRate: nil,
            zoneBoundaries: [100, 120, 140, 160, 190]
        )
        let boundaries = try #require(HeartRateZone.Boundaries.fromZones(zones))
        #expect(boundaries.lowUpper == 120)
        #expect(boundaries.moderateUpper == 140)
        #expect(boundaries.elevatedUpper == 160)
        #expect(boundaries.domainTop == 190)
    }

    @Test
    func fromZonesUsesTheGarminPercentagesWithoutZoneBoundaries() throws {
        let zones = HeartRateZones(maxHeartRate: 200, thresholdHeartRate: nil, zoneBoundaries: [])
        let boundaries = try #require(HeartRateZone.Boundaries.fromZones(zones))
        #expect(boundaries.lowUpper == 120)
        #expect(boundaries.moderateUpper == 140)
        #expect(boundaries.elevatedUpper == 160)
        #expect(boundaries.domainTop == 200)
    }

    @Test
    func fromZonesIsNilWithoutAnyZoneConfiguration() {
        #expect(HeartRateZone.Boundaries.fromZones(nil) == nil)
        let empty = HeartRateZones(maxHeartRate: nil, thresholdHeartRate: nil, zoneBoundaries: [])
        #expect(HeartRateZone.Boundaries.fromZones(empty) == nil)
    }
}
