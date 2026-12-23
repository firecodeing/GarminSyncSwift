import Foundation
import Testing
@testable import GarminSyncIos

struct NumberFormattersTests {
    @Test
    func decimal1KeepsAtMostOneFractionDigit() {
        // NumberFormatter follows the current locale, so derive the decimal
        // separator to keep the assertion locale-independent.
        let separator = NumberFormatter().decimalSeparator ?? "."
        #expect(NumberFormatters.decimal1(12.34) == "12\(separator)3")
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
        let separator = NumberFormatter().decimalSeparator ?? "."
        #expect(NumberFormatters.distance(1_500) == "1\(separator)5 km")
    }
}
