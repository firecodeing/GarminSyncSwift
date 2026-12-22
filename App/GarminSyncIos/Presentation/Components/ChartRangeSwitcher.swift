import SwiftUI

/// Shared day/week/month/year range switcher for the graph surfaces. One
/// switcher per detail screen applies to every chart on that screen; the
/// selection drives the per-range loading in each view.
struct ChartRangeSwitcher: View {
    @Binding var selection: GraphRange

    var body: some View {
        Picker("Chart range", selection: $selection) {
            ForEach(GraphRange.allCases, id: \.self) { range in
                Text(range.shortLabel)
                    .tag(range)
            }
        }
        .pickerStyle(.segmented)
        .accessibilityLabel("Chart range: day, week, month, or year")
    }
}
