import Foundation
import Testing
@testable import GarminSyncIos

struct NumberFormattersTests {
    @Test
    func decimal1KeepsAtMostOneFractionDigit() {
        #expect(NumberFormatters.decimal1(12.34) == "12.3")
        #expect(NumberFormatters.decimal1(50) == "50")
    }

    @Test
    func integerFormatsWholeNumbers() {
        #expect(NumberFormatters.integer(42) == "42")
    }

    @Test
    func decimal0RoundsToWholeNumbers() {
        #expect(NumberFormatters.decimal0(42.6) == "43")
    }

    @Test
    func distanceFormatsMetersBelowOneKilometer() {
        #expect(NumberFormatters.distance(800) == "800 m")
    }

    @Test
    func distanceFormatsKilometersAtOneKilometerAndAbove() {
        #expect(NumberFormatters.distance(1_500) == "1.5 km")
    }
}
