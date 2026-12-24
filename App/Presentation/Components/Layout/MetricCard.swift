import SwiftUI

/// The single card grammar of the Vital redesign: a card surface
/// (opaque `card` background, hairline border, 22 pt radius, subtle
/// light-mode shadow) carrying a head (metric label, big value with
/// unit, optional status badge), a chart slot, one plain-language
/// takeaway line, and an optional "More" affordance. The whole card is
/// tappable as a `NavigationLink` when a destination is provided.
struct MetricCard<Chart: View, Destination: View>: View {
    let label: String
    let value: String
    var unit: String?
    /// A compact secondary line beneath the value (e.g. the deep-sleep
    /// total of the sleep card), 13 pt semibold in `ink2` with tabular
    /// numerals; nil hides the line.
    var secondaryLine: String?
    var badge: StatusBadge?
    @ViewBuilder var chart: () -> Chart
    var takeaway: String?
    var showsMore: Bool
    var destination: Destination?

    @Environment(\.colorScheme) private var colorScheme

    /// A non-tappable card: label, value, unit, badge, chart and
    /// takeaway, with no destination.
    init(
        label: String,
        value: String,
        unit: String? = nil,
        secondaryLine: String? = nil,
        badge: StatusBadge? = nil,
        @ViewBuilder chart: @escaping () -> Chart,
        takeaway: String? = nil,
        showsMore: Bool = false
    ) where Destination == EmptyView {
        self.label = label
        self.value = value
        self.unit = unit
        self.secondaryLine = secondaryLine
        self.badge = badge
        self.chart = chart
        self.takeaway = takeaway
        self.showsMore = showsMore
        destination = nil
    }

    /// A card whose whole surface taps through to `destination`.
    init(
        label: String,
        value: String,
        unit: String? = nil,
        secondaryLine: String? = nil,
        badge: StatusBadge? = nil,
        @ViewBuilder chart: @escaping () -> Chart,
        takeaway: String? = nil,
        showsMore: Bool = false,
        destination: Destination
    ) {
        self.label = label
        self.value = value
        self.unit = unit
        self.secondaryLine = secondaryLine
        self.badge = badge
        self.chart = chart
        self.takeaway = takeaway
        self.showsMore = showsMore
        self.destination = destination
    }

    var body: some View {
        if let destination {
            NavigationLink {
                destination
            } label: {
                surface
            }
            .buttonStyle(.plain)
        } else {
            surface
        }
    }

    private var surface: some View {
        VStack(alignment: .leading, spacing: 12) {
            head
            chart()
            if let takeaway {
                Text(takeaway)
                    .font(VitalType.takeaway)
                    .foregroundStyle(VitalPalette.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if showsMore {
                HStack(spacing: 2) {
                    Spacer()
                    Text("More")
                        .font(VitalType.unit)
                        .foregroundStyle(VitalPalette.ink3)
                    Image(systemName: "chevron.right")
                        .font(VitalType.unit)
                        .foregroundStyle(VitalPalette.ink3)
                }
            }
        }
        .padding(VitalLayout.cardPadding)
        .background(VitalPalette.card)
        .clipShape(RoundedRectangle(cornerRadius: VitalLayout.cardRadius))
        .overlay(
            RoundedRectangle(cornerRadius: VitalLayout.cardRadius)
                .strokeBorder(VitalPalette.hairline)
        )
        .shadow(
            color: colorScheme == .dark ? .clear : VitalPalette.ink.opacity(0.05),
            radius: 2,
            x: 0,
            y: 1
        )
    }

    private var head: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(label)
                    .font(VitalType.metric)
                    .foregroundStyle(VitalPalette.ink)
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(value)
                        .font(VitalType.cardValue.monospacedDigit())
                        .foregroundStyle(VitalPalette.ink)
                    if let unit {
                        Text(unit)
                            .font(VitalType.unit)
                            .foregroundStyle(VitalPalette.ink3)
                    }
                }
                if let secondaryLine {
                    Text(secondaryLine)
                        .font(VitalType.unit.monospacedDigit())
                        .foregroundStyle(VitalPalette.ink2)
                }
            }
            Spacer(minLength: 8)
            if let badge {
                badge
            }
        }
    }
}
