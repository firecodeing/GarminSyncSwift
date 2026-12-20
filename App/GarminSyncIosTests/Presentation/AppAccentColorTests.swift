import SwiftUI
import Testing
@testable import GarminSyncIos

struct AppAccentColorTests {
    @Test
    func rawValueRoundTripsForEveryCase() {
        for accent in AppAccentColor.allCases {
            #expect(AppAccentColor(rawValue: accent.rawValue) == accent)
        }
    }

    @Test
    func systemBlueIsTheDefaultCase() {
        #expect(AppAccentColor(rawValue: "systemBlue") == .systemBlue)
        #expect(AppAccentColor.allCases.first == .systemBlue)
    }

    @Test
    func colorMappingPerCase() {
        #expect(AppAccentColor.systemBlue.color == Color(uiColor: .systemBlue))
        #expect(
            AppAccentColor.garminBlue.color == Color(red: 0, green: 124.0 / 255.0, blue: 195.0 / 255.0)
        )
        #expect(AppAccentColor.purple.color == .purple)
        #expect(AppAccentColor.pink.color == .pink)
        #expect(AppAccentColor.orange.color == .orange)
        #expect(AppAccentColor.green.color == .green)
    }

    @Test
    func everyCaseMapsToADistinctColor() {
        let colors = AppAccentColor.allCases.map(\.color)
        #expect(Set(colors).count == AppAccentColor.allCases.count)
    }
}
