import Domain
import SwiftUI

/// Shared day/week/month/year range switcher for the graph surfaces, styled
/// with the Field Instrument tokens: Garmin-blue tint and the quiet label
/// typography. One switcher per detail screen applies to every chart on
/// that screen; the selection drives the per-range loading in each view.
struct ChartRangeSwitcher: View {
    @Binding var selection: GraphRange

    var body: some View {
        Picker("Chart range", selection: $selection) {
            ForEach(GraphRange.allCases, id: \.self) { range in
                Text(range.shortLabel)
                    .font(FieldType.label)
                    .tracking(FieldType.labelTracking)
                    .tag(range)
            }
        }
        .pickerStyle(.segmented)
        .tint(FieldPalette.garminBlue)
        .accessibilityLabel(String(localized: "Chart range: day, week, month, or year"))
    }
}
