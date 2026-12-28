import SwiftUI

/// The single card grammar of the Vital redesign: a card surface
/// (opaque `card` background, hairline border, 22 pt radius, subtle
/// light-mode shadow) carrying a head (metric label, big value with
/// unit or value parts, optional status badge), a chart slot, one
/// plain-language takeaway line, an optional stat row rendered inside
/// the card surface (the HTML `.stat-row` grammar of the hero cards),
/// and an optional "More" affordance. The whole card is tappable as a
/// `NavigationLink` when a destination is provided.
/// One part of a composite value line: a big tabular number with a
/// small unit span (the HTML `.value`'s `<span class="unit">` grammar,
/// e.g. "7h 42m"). Top-level so the view models can build parts without
/// spelling out `MetricCard`'s generic arguments.
struct MetricCardValuePart: Equatable {
    let value: String
    var unit: String? = nil

    init(value: String, unit: String? = nil) {
        self.value = value
        self.unit = unit
    }

    /// A duration split into hour/minute value parts, e.g.
    /// [("7", "h"), ("42", "m")]; sub-hour durations render a single
    /// minutes part. Shared by the dashboard sleep card and the sleep
    /// detail hero.
    static func durationParts(_ interval: TimeInterval) -> [MetricCardValuePart] {
        let totalMinutes = Int((interval / 60).rounded())
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return [
                MetricCardValuePart(value: "\(hours)", unit: String(localized: "h")),
                MetricCardValuePart(value: String(format: "%02d", minutes), unit: String(localized: "m")),
            ]
        }
        return [MetricCardValuePart(value: "\(minutes)", unit: String(localized: "m"))]
    }
}

struct MetricCard<Chart: View, Destination: View>: View {
    let label: String
    /// The headline value; nil renders a title-only head (the
    /// minute-by-minute card shows its title only, per the HTML).
    var value: String?
    var unit: String?
    /// The headline value as parts with small unit spans (the HTML
    /// `7<span class="unit">h</span> 42<span class="unit">m</span>`
    /// grammar); when present it replaces the plain value line.
    var valueParts: [MetricCardValuePart]?
    /// A full-size plain word after the value parts, e.g. "asleep" —
    /// the HTML renders it inside the same `.value` line at full size.
    var valueSuffix: String?
    /// A compact secondary line beneath the value (e.g. the deep-sleep
    /// total of the sleep card), 13 pt semibold in `ink2` with tabular
    /// numerals; nil hides the line.
    var secondaryLine: String?
    var badge: StatusBadge?
    @ViewBuilder var chart: () -> Chart
    var takeaway: String?
    /// An optional stat row rendered inside the card surface, below the
    /// head/chart/takeaway (the hero cards of the Sleep and Heart Rate
    /// detail screens move their `StatRow` inside the card through this
    /// slot).
    var statRow: StatRow?
    /// Leading inset of the card's text content (head, takeaway, stat
    /// row) so it lines up with the chart's plot area when the chart
    /// reserves a leading column for y-axis labels — 0 for every
    /// axis-hidden chart, where the plot starts at the text edge.
    var contentLeadingInset: CGFloat
    var showsMore: Bool
    var destination: Destination?

    /// A non-tappable card: label, value, unit, badge, chart and
    /// takeaway, with no destination.
    init(
        label: String,
        value: String? = nil,
        unit: String? = nil,
        valueParts: [MetricCardValuePart]? = nil,
        valueSuffix: String? = nil,
        secondaryLine: String? = nil,
        badge: StatusBadge? = nil,
        @ViewBuilder chart: @escaping () -> Chart,
        takeaway: String? = nil,
        showsMore: Bool = false,
        statRow: StatRow? = nil,
        contentLeadingInset: CGFloat = 0
    ) where Destination == EmptyView {
        self.label = label
        self.value = value
        self.unit = unit
        self.valueParts = valueParts
        self.valueSuffix = valueSuffix
        self.secondaryLine = secondaryLine
        self.badge = badge
        self.chart = chart
        self.takeaway = takeaway
        self.showsMore = showsMore
        self.statRow = statRow
        self.contentLeadingInset = contentLeadingInset
        destination = nil
    }

    /// A card whose whole surface taps through to `destination`.
    init(
        label: String,
        value: String? = nil,
        unit: String? = nil,
        valueParts: [MetricCardValuePart]? = nil,
        valueSuffix: String? = nil,
        secondaryLine: String? = nil,
        badge: StatusBadge? = nil,
        @ViewBuilder chart: @escaping () -> Chart,
        takeaway: String? = nil,
        showsMore: Bool = false,
        statRow: StatRow? = nil,
        contentLeadingInset: CGFloat = 0,
        destination: Destination
    ) {
        self.label = label
        self.value = value
        self.unit = unit
        self.valueParts = valueParts
        self.valueSuffix = valueSuffix
        self.secondaryLine = secondaryLine
        self.badge = badge
        self.chart = chart
        self.takeaway = takeaway
        self.showsMore = showsMore
        self.statRow = statRow
        self.contentLeadingInset = contentLeadingInset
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
        // The HTML card grammar's explicit margins: chart 12 px below
        // the head, takeaway 10 px below the chart (8 px in the hero
        // cards, which have no chart), stat row 14 px below.
        VStack(alignment: .leading, spacing: 0) {
            head
                .padding(.leading, contentLeadingInset)
            if !chartIsEmpty {
                chart()
                    .padding(.top, 12)
            }
            if let takeaway {
                Text(takeaway)
                    .font(VitalType.takeaway)
                    .foregroundStyle(VitalPalette.ink2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, contentLeadingInset)
                    .padding(.top, chartIsEmpty ? 8 : 10)
            }
            if let statRow {
                statRow
                    .padding(.leading, contentLeadingInset)
                    .padding(.top, 14)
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
                .padding(.top, 10)
            }
        }
        .padding(VitalLayout.cardPadding)
        .background(VitalPalette.card)
        .clipShape(RoundedRectangle(cornerRadius: VitalLayout.cardRadius))
        .overlay(
            RoundedRectangle(cornerRadius: VitalLayout.cardRadius)
                .strokeBorder(VitalPalette.hairline)
        )
        .vitalCardShadow()
    }

    /// Whether the chart slot is `EmptyView` (a hero card), so the
    /// takeaway uses the HTML hero's 8 px margin instead of the 10 px
    /// chart-to-takeaway margin.
    private var chartIsEmpty: Bool {
        ObjectIdentifier(Chart.self) == ObjectIdentifier(EmptyView.self)
    }

    private var head: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 0) {
                Text(label)
                    .font(VitalType.metric)
                    .foregroundStyle(VitalPalette.ink)
                if let valueParts, !valueParts.isEmpty {
                    valuePartsLine(valueParts)
                        .padding(.top, 2)
                } else if let value {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(value)
                            .font(VitalType.cardValue.monospacedDigit())
                            .foregroundStyle(VitalPalette.ink)
                            .tracking(VitalType.displayTracking(forSize: 26))
                        if let unit {
                            Text(unit)
                                .font(VitalType.unit)
                                .foregroundStyle(VitalPalette.ink3)
                        }
                    }
                    .padding(.top, 2)
                }
                if let secondaryLine {
                    Text(secondaryLine)
                        .font(VitalType.unit.monospacedDigit())
                        .foregroundStyle(VitalPalette.ink2)
                        .padding(.top, 3)
                }
            }
            Spacer(minLength: 8)
            if let badge {
                badge
            }
        }
    }

    /// The composite value line (the HTML `7<span class="unit">h</span>
    /// 42<span class="unit">m</span> asleep` grammar): big tabular
    /// numbers with small 13 pt semibold `ink3` unit spans, then an
    /// optional full-size plain suffix word.
    private func valuePartsLine(_ parts: [MetricCardValuePart]) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            ForEach(Array(parts.enumerated()), id: \.offset) { _, part in
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(part.value)
                        .font(VitalType.cardValue.monospacedDigit())
                        .tracking(VitalType.displayTracking(forSize: 26))
                        .foregroundStyle(VitalPalette.ink)
                    if let unit = part.unit {
                        Text(unit)
                            .font(VitalType.unit.monospacedDigit())
                            .foregroundStyle(VitalPalette.ink3)
                    }
                }
            }
            if let valueSuffix {
                Text(valueSuffix)
                    .font(VitalType.cardValue)
                    .tracking(VitalType.displayTracking(forSize: 26))
                    .foregroundStyle(VitalPalette.ink)
            }
        }
    }
}
