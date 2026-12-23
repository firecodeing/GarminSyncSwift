import SwiftUI

/// Metric row for Field Instrument lists: an optional icon, a title, a
/// right-aligned value, and a chevron when a destination is provided, with
/// an optional hairline divider below. When `destination` is set the whole
/// row is wrapped in a `NavigationLink` so it is tappable end to end. The
/// destination stays generic — no type erasure — so static rows use
/// `MetricRow(title:value:)` and linked rows pass a concrete destination
/// view. The icon uses `tint`, which defaults to the brand blue.
struct MetricRow<Destination: View>: View {
    let title: String
    let value: String
    let systemImage: String?
    let tint: Color
    let destination: Destination?
    let showsDivider: Bool

    /// Row with a navigation destination: the row becomes a
    /// `NavigationLink` and shows a chevron.
    init(
        title: String,
        value: String,
        systemImage: String? = nil,
        tint: Color = FieldPalette.garminBlue,
        destination: Destination,
        showsDivider: Bool = false
    ) {
        self.title = title
        self.value = value
        self.systemImage = systemImage
        self.tint = tint
        self.destination = destination
        self.showsDivider = showsDivider
    }

    var body: some View {
        Group {
            if let destination {
                NavigationLink { destination } label: { rowContent }
                    .accessibilityLabel(accessibilityLabel)
            } else {
                rowContent
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(accessibilityLabel)
            }
        }
        .overlay(alignment: .bottom) {
            if showsDivider {
                hairlineDivider
            }
        }
    }

    /// Combined VoiceOver label, e.g. "Heart Rate, 72 bpm".
    private var accessibilityLabel: String {
        String(localized: "\(title), \(value)")
    }

    private var rowContent: some View {
        HStack(spacing: FieldLayout.spacing12) {
            if let systemImage {
                Image(systemName: systemImage)
                    .foregroundStyle(tint)
            }
            Text(title)
                .font(FieldType.body)
                .foregroundStyle(FieldPalette.labelPrimary)
            Spacer(minLength: FieldLayout.spacing8)
            Text(value)
                .font(FieldType.numeric)
                .foregroundStyle(FieldPalette.labelPrimary)
            if destination != nil {
                Image(systemName: "chevron.right")
                    .font(FieldType.caption)
                    .foregroundStyle(FieldPalette.labelSecondary)
            }
        }
        .frame(minHeight: FieldLayout.rowMinHeight)
        .contentShape(Rectangle())
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(FieldPalette.labelSecondary.opacity(0.2))
            .frame(height: 1)
    }
}

extension MetricRow where Destination == EmptyView {
    /// Static row without navigation: not tappable, no chevron. Constraining
    /// the destination to `EmptyView` lets `MetricRow(title:value:)` infer
    /// the generic parameter without any type erasure.
    init(
        title: String,
        value: String,
        systemImage: String? = nil,
        tint: Color = FieldPalette.garminBlue,
        showsDivider: Bool = false
    ) {
        self.title = title
        self.value = value
        self.systemImage = systemImage
        self.tint = tint
        destination = nil
        self.showsDivider = showsDivider
    }
}
