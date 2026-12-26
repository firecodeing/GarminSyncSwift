import SwiftUI

/// The screen-area color sets of the Vital mesh layer: which Vital
/// palette accents wash the top of each screen. Every set carries 3–5
/// token-derived accents (multi-color per the Q7 refinement).
enum VitalMeshArea: String, CaseIterable {
    case dashboard
    case sleep
    case heartRate
    case stress
    case bodyBattery
    case hrv
    case activity
    case insights
}

/// The atmospheric page layer of the Vital redesign (user amendment Q7:
/// "add a mesh gradient on top", refined: "and multi color", "you can
/// make it more visbale"). A static `MeshGradient` drawn ON TOP of the
/// porcelain page background and beneath all content: a 3x3 point grid
/// whose top row is tinted with the screen area's accents at low
/// intensity, fading to clear by mid-page so card surfaces and text
/// contrast are unaffected. Every color comes from `VitalPalette` per
/// color scheme — never hardcoded hexes. The layer is fully static (no
/// animation APIs) and `.accessibilityHidden(true)`, so it never
/// inserts elements into the accessibility tree.
struct VitalMeshGradient: View {
    let area: VitalMeshArea

    /// The maximum accent opacity in light mode (per the Q7 visibility
    /// refinement).
    static let lightIntensityCap = 0.22

    /// The maximum accent opacity in dark mode.
    static let darkIntensityCap = 0.28

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        MeshGradient(
            width: 3,
            height: 3,
            points: Self.points,
            colors: Self.meshColors(for: area, scheme: colorScheme)
        )
        .mask {
            LinearGradient(
                stops: [
                    .init(color: .white, location: 0.0),
                    .init(color: .white, location: 0.35),
                    .init(color: .white.opacity(0.5), location: 0.65),
                    .init(color: .clear, location: 1.0),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .accessibilityHidden(true)
    }

    /// The nine mesh colors with opacities applied for the area and
    /// scheme: the top row tinted at the area's intensity, the middle
    /// row at half of it with the set's secondary accents, the bottom
    /// row clear.
    static func meshColors(for area: VitalMeshArea, scheme: ColorScheme) -> [Color] {
        let tokens = accentTokens(for: area)
        let intensity = intensity(for: area, scheme: scheme)
        let secondary1 = tokens.count > 3 ? tokens[3] : tokens[1]
        let secondary2 = tokens.count > 4 ? tokens[4] : tokens[2]
        return [
            tokens[0].opacity(intensity),
            tokens[1].opacity(intensity),
            tokens[2].opacity(intensity),
            secondary1.opacity(intensity / 2),
            tokens[0].opacity(intensity / 2),
            secondary2.opacity(intensity / 2),
            .clear,
            .clear,
            .clear,
        ]
    }

    /// The full-opacity accent columns of an area, all from
    /// `VitalPalette` per color scheme (never hardcoded hexes). Three
    /// to five entries: left, middle and right columns of the mesh top
    /// plus the set's secondary accents for the middle row.
    static func accentTokens(for area: VitalMeshArea) -> [Color] {
        switch area {
        case .dashboard:
            // Bright teal, indigo, and touches of heart red, battery gold
            // and green-teal — the dashboard hosts every metric family.
            return [
                VitalPalette.ready,
                VitalPalette.sleepDeep,
                VitalPalette.hrv,
                VitalPalette.heart,
                VitalPalette.battery,
            ]
        case .sleep:
            return [
                VitalPalette.sleepDeep,
                VitalPalette.sleepRem,
                VitalPalette.ready,
            ]
        case .heartRate:
            return [
                VitalPalette.heart,
                VitalPalette.ready,
                VitalPalette.stressBand1,
                VitalPalette.battery,
            ]
        case .stress:
            // Stress orange plus band-color touches.
            return [
                VitalPalette.stress,
                VitalPalette.stressBand1,
                VitalPalette.stressBand4,
            ]
        case .bodyBattery:
            return [
                VitalPalette.battery,
                VitalPalette.energy,
                VitalPalette.hrv,
            ]
        case .hrv:
            return [
                VitalPalette.hrv,
                VitalPalette.ready,
                VitalPalette.energy,
            ]
        case .activity:
            return [
                VitalPalette.energy,
                VitalPalette.heart,
                VitalPalette.ready,
            ]
        case .insights:
            return [
                VitalPalette.ready,
                VitalPalette.sleepDeep,
                VitalPalette.hrv,
            ]
        }
    }

    /// The peak accent opacity of an area in a scheme — within the
    /// intensity caps (<= 0.22 light, <= 0.28 dark), and measured so
    /// `ink` and `ink2` still reach 4.5:1 against the worst-case
    /// composited gradient-over-porcelain background (locked by
    /// `VitalPaletteContrastTests` and `VitalMeshGradientTests`).
    static func intensity(for area: VitalMeshArea, scheme: ColorScheme) -> Double {
        scheme == .dark ? darkIntensity : lightIntensity
    }

    /// The applied light-mode intensity: at the cap; the darkest accent
    /// composite still keeps `ink2` at 4.55:1 on porcelain.
    static let lightIntensity = 0.22

    /// The applied dark-mode intensity: below the 0.28 cap because the
    /// bright dark accents (vivid yellow, teal, gold) would otherwise
    /// drop `ink2` below 4.5:1 on the composited page; the weakest case
    /// (band-3 yellow) still passes at 4.60:1.
    static let darkIntensity = 0.18

    /// The fixed 3x3 grid points of the mesh.
    static let points: [SIMD2<Float>] = [
        .init(0.0, 0.0), .init(0.5, 0.0), .init(1.0, 0.0),
        .init(0.0, 0.5), .init(0.5, 0.5), .init(1.0, 0.5),
        .init(0.0, 1.0), .init(0.5, 1.0), .init(1.0, 1.0),
    ]
}
