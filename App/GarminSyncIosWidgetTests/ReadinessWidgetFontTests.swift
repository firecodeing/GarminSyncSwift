import Presentation
import Testing
import UIKit

/// R2.2: the IBM Plex PostScript names referenced by `FieldType` resolve
/// inside the widget test process (the widget bundle declares the same
/// `UIAppFonts` entries as the app). Mirrors `FieldTypeTests`.
struct ReadinessWidgetFontTests {
    @Test
    func plexSansRegularResolvesToBundledFont() throws {
        let font = try #require(UIFont(name: FieldType.plexSansRegular, size: 17))
        #expect(font.fontName == "IBMPlexSans")
    }

    @Test
    func plexSansMediumResolvesToBundledFont() throws {
        let font = try #require(UIFont(name: FieldType.plexSansMedium, size: 13))
        #expect(font.fontName == "IBMPlexSans-Medm")
    }

    @Test
    func plexSansSemiBoldResolvesToBundledFont() throws {
        let font = try #require(UIFont(name: FieldType.plexSansSemiBold, size: 22))
        #expect(font.fontName == "IBMPlexSans-SmBld")
    }

    @Test
    func plexMonoMediumResolvesToBundledFont() throws {
        let font = try #require(UIFont(name: FieldType.plexMonoMedium, size: 60))
        #expect(font.fontName == "IBMPlexMono-Medm")
    }
}
