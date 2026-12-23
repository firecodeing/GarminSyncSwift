import SwiftUI

/// IBM Plex type scale for the Field Instrument redesign (Phase 0).
///
/// All font references live here. The app bundles IBM Plex Sans (Regular,
/// Medium, SemiBold) and IBM Plex Mono (Medium) from `Resources/Fonts` via
/// `UIAppFonts`; every style below references them by PostScript name.
///
/// Note: IBM Plex ships legacy PostScript names — the Regular is just
/// "IBMPlexSans", Medium is "IBMPlexSans-Medm" / "IBMPlexMono-Medm", and
/// SemiBold is "IBMPlexSans-SmBld". The conventional names silently fall
/// back to a system font. `FieldTypeTests` verifies each name resolves to
/// the bundled font.
public enum FieldType {
    /// PostScript name of the bundled IBM Plex Sans Regular (IBMPlexSans-Regular.ttf).
    public static let plexSansRegular = "IBMPlexSans"

    /// PostScript name of the bundled IBM Plex Sans Medium (IBMPlexSans-Medium.ttf).
    public static let plexSansMedium = "IBMPlexSans-Medm"

    /// PostScript name of the bundled IBM Plex Sans SemiBold (IBMPlexSans-SemiBold.ttf).
    public static let plexSansSemiBold = "IBMPlexSans-SmBld"

    /// PostScript name of the bundled IBM Plex Mono Medium (IBMPlexMono-Medium.ttf).
    public static let plexMonoMedium = "IBMPlexMono-Medm"

    /// Letter spacing applied to the `label` style.
    public static let labelTracking: CGFloat = 0.2

    /// Hero metrics: Plex Mono Medium 60, scales with Dynamic Type relative
    /// to `.largeTitle`. Call sites apply `.minimumScaleFactor()` so large
    /// numbers never clip.
    public static var hero: Font {
        Font.custom(plexMonoMedium, size: 60, relativeTo: .largeTitle)
    }

    /// Screen titles: Plex Sans SemiBold 34, scales with Dynamic Type
    /// relative to `.largeTitle`.
    public static var display: Font {
        Font.custom(plexSansSemiBold, size: 34, relativeTo: .largeTitle)
    }

    /// Section headers: Plex Sans SemiBold 22, scales with Dynamic Type
    /// relative to `.title2`.
    public static var title: Font {
        Font.custom(plexSansSemiBold, size: 22, relativeTo: .title2)
    }

    /// Body text: Plex Sans Regular 17, scales with Dynamic Type.
    public static var body: Font {
        Font.custom(plexSansRegular, size: 17, relativeTo: .body)
    }

    /// Quiet labels: Plex Sans Medium 13, scales with Dynamic Type. Call sites
    /// apply `.tracking(FieldType.labelTracking)`.
    public static var label: Font {
        Font.custom(plexSansMedium, size: 13, relativeTo: .footnote)
    }

    /// Secondary text: Plex Sans Regular 12, scales with Dynamic Type.
    public static var caption: Font {
        Font.custom(plexSansRegular, size: 12, relativeTo: .caption)
    }

    /// Row and grid values: Plex Mono Medium 20, scales with Dynamic Type
    /// relative to `.headline`.
    public static var numeric: Font {
        Font.custom(plexMonoMedium, size: 20, relativeTo: .headline)
    }
}
