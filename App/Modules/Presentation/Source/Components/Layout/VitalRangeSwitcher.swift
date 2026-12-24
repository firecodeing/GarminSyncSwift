import Domain
import SwiftUI

/// The Vital-styled D/W/M/Y range switcher shared by the detail screens
/// (plan section 5.2–5.7; replaces the Field ChartRangeSwitcher, which
/// is deleted with the design system in stage 7). The selected range is
/// a two-way binding on the owning view model's `selectedRange`.
struct VitalRangeSwitcher: View {
    @Binding var selection: GraphRange

    var body: some View {
        HStack(spacing: 8) {
            ForEach(GraphRange.allCases, id: \.self) { range in
                Button(range.shortLabel) {
                    selection = range
                }
                .font(VitalType.pill)
                .foregroundStyle(selection == range ? .white : VitalPalette.ink2)
                .frame(minWidth: 38, minHeight: VitalLayout.pillHeight)
                .background(
                    selection == range ? VitalPalette.ready : VitalPalette.tint,
                    in: Capsule()
                )
            }
        }
    }
}
