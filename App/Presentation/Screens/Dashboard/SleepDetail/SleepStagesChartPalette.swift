import SwiftUI

/// RGB color components, for interpolating between border gradient stops.
struct RGB: Equatable {
    let red: Double
    let green: Double
    let blue: Double

    init(_ hex: UInt32) {
        red = Double((hex >> 16) & 0xFF) / 255
        green = Double((hex >> 8) & 0xFF) / 255
        blue = Double(hex & 0xFF) / 255
    }

    init(red: Double, green: Double, blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    var color: Color { Color(red: red, green: green, blue: blue) }

    /// Linear mix towards `other` by `fraction` (0 → self, 1 → other).
    func mixed(with other: RGB, by fraction: Double) -> RGB {
        RGB(
            red: red + (other.red - red) * fraction,
            green: green + (other.green - green) * fraction,
            blue: blue + (other.blue - blue) * fraction
        )
    }
}

/// Chart-internal descriptor of one hypnogram stage, keyed by the codebase
/// stage strings ("deep", "light", "rem", "awake"). The original example's
/// `SleepStage` enum orders deep 0 … awake 3, matching the view model's
/// chart levels, so level comparisons replace rawValue comparisons.
struct SleepStageDescriptor: Identifiable, Equatable {
    /// Codebase stage string of the event.
    let stage: String
    /// Y-axis level: deep = 0 (bottom) through awake = 3 (top).
    let level: Double

    var id: String { stage }

    /// The four hypnogram stages, deep (level 0) to awake (level 3).
    static let deep = SleepStageDescriptor(stage: "deep", level: 0)
    static let light = SleepStageDescriptor(stage: "light", level: 1)
    static let rem = SleepStageDescriptor(stage: "rem", level: 2)
    static let awake = SleepStageDescriptor(stage: "awake", level: 3)
    static let all: [SleepStageDescriptor] = [.deep, .light, .rem, .awake]

    /// Descriptor of a known stage string, nil for unknown stages.
    static func descriptor(for stage: String) -> SleepStageDescriptor? {
        all.first { $0.stage == stage }
    }

    /// Display title of the stage ("Deep", "Core", "REM", "Awake").
    var title: String {
        switch stage {
        case "deep":
            return String(localized: "Deep")
        case "light":
            return String(localized: "Core")
        case "rem":
            return String(localized: "REM")
        case "awake":
            return String(localized: "Awake")
        default:
            return stage
        }
    }

    /// Horizontal gridline at the top of the stage's band.
    var row: Double { level + 1 }
    /// Bottom edge of the stage bar within its band.
    var barStart: Double { level + 0.127 }
    /// Top edge of the stage bar within its band.
    var barEnd: Double { level + 0.651 }
    /// Vertical center of the stage bar.
    var barCenter: Double { (barStart + barEnd) / 2 }
}

/// Maps a chart segment to its stage descriptor, keyed by the event's stage
/// string. The view model only produces segments with the four known
/// hypnogram stages; the fallback keeps rendering total for any other input.
extension StageSegment {
    var descriptor: SleepStageDescriptor {
        SleepStageDescriptor.descriptor(for: event.stage)
            ?? SleepStageDescriptor(stage: event.stage, level: level)
    }
}

/// Dual-appearance colors of the sleep stages chart.
///
/// `FieldPalette` tokens are locked by `FieldPaletteContrastTests` and are
/// not modified. Dark appearance uses the original Apple Health values
/// verbatim — data-viz graphics, where the deep fill is ≈2.2:1 against the
/// dark surface exactly as in the Health reference (a documented exception,
/// not a contrast fix). Light appearance uses the audited `FieldPalette`
/// stage tokens, so the currently approved light look carries no new
/// contrast debt. The fillet cutouts use `FieldPalette.surface`, which
/// matches the page background in both appearances.
enum SleepStagesChartPalette {
    /// Dark-appearance fill colors — the Health values, verbatim.
    private static let darkFills: [String: RGB] = [
        "deep": RGB(0x3634A2),
        "light": RGB(0x0A83FE),
        "rem": RGB(0x63D2FF),
        "awake": RGB(0xFF674F),
    ]

    /// Dark-appearance border stops per stage, from the top edge of the bar
    /// (location 0) to the bottom one (location 1) — the Health values.
    static let darkBorderStops: [String: [(location: Double, color: RGB)]] = [
        "deep": [(0, RGB(0x1B1C54)), (1, RGB(0x1B1B51))],
        "light": [
            (0, RGB(0x0F4B81)),
            (0.52, RGB(0x064280)),
            (0.79, RGB(0x0A3B77)),
            (1, RGB(0x0C336C)),
        ],
        "rem": [(0, RGB(0x31687E)), (1, RGB(0x205A80))],
        "awake": [(0, RGB(0x803427)), (1, RGB(0x803427))],
    ]

    /// Light-appearance border stops per stage: flat stops in the audited
    /// `FieldPalette` light token of each stage (indigo / garminBlue / teal
    /// / labelSecondary), mirroring the fill colors.
    static let lightBorderStops: [String: [(location: Double, color: RGB)]] = [
        "deep": [(0, RGB(0x5856D6)), (1, RGB(0x5856D6))],
        "light": [(0, RGB(0x007CC3)), (1, RGB(0x007CC3))],
        "rem": [(0, RGB(0x0E7490)), (1, RGB(0x0E7490))],
        "awake": [(0, RGB(0x6E6E73)), (1, RGB(0x6E6E73))],
    ]

    /// Fill color of a stage in the given appearance.
    static func fillColor(for stage: String, colorScheme: ColorScheme) -> Color {
        guard colorScheme == .dark, let fill = darkFills[stage] else {
            return SleepStageStyle.color(for: stage)
        }
        return fill.color
    }

    /// Border gradient stops of a stage in the given appearance.
    static func borderStops(
        for stage: String,
        colorScheme: ColorScheme
    ) -> [(location: Double, color: RGB)] {
        let table = colorScheme == .dark ? darkBorderStops : lightBorderStops
        return table[stage] ?? []
    }

    /// Row gridline color in the given appearance.
    static func gridColor(colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? RGB(0x8E8D93).color : FieldPalette.labelSecondary
    }

    /// Vertical (time axis) gridline color in the given appearance.
    static func verticalGridColor(colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? RGB(0x363838).color : FieldPalette.labelSecondary
    }

    /// Axis label color in the given appearance.
    static func axisLabelColor(colorScheme: ColorScheme) -> Color {
        colorScheme == .dark ? RGB(0x46454A).color : FieldPalette.labelSecondary
    }
}
