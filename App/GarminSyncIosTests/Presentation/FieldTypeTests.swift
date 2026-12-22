import Testing
import UIKit
@testable import GarminSyncIos

/// Verifies the IBM Plex fonts referenced by `FieldType` are bundled in the
/// app via `UIAppFonts` and resolve under their PostScript names.
///
/// IBM Plex ships legacy PostScript names ("IBMPlexSans", "IBMPlexSans-Medm",
/// "IBMPlexSans-SmBld", "IBMPlexMono-Medm"); the conventional names silently
/// fall back to a system font. Each lookup is checked against the resolved
/// font's own PostScript name so a wrong name or a missing bundle entry
/// fails here.
struct FieldTypeTests {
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
