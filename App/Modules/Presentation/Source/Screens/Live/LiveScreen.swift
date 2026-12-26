import SwiftUI

@MainActor
struct LiveScreen: View {
    @ObservedObject var viewModel: LiveScreenViewModel

    var body: some View {
        metricsContent
            .cardPageBackground()
            .transparentNavigationBar()
            .navigationTitle(String(localized: "Live Metrics"))
            .task {
                viewModel.start()
            }
            .onDisappear {
                viewModel.stop()
            }
    }

    /// Bare metric rows with hairline dividers on the page surface — the
    /// list pattern with no card surfaces. Each row keeps the accent tint
    /// of its metric.
    private var metricsContent: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(Array(viewModel.metricRows.enumerated()), id: \.element.title) { index, row in
                    liveRow(row: row, showsDivider: index + 1 < viewModel.metricRows.count)
                }
            }
            .padding(VitalLayout.screenInset)
        }
    }

    /// One live metric row: icon, title, right-aligned value, and a
    /// hairline divider below when requested.
    private func liveRow(row: LiveMetricRow, showsDivider: Bool) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: row.systemImage)
                    .foregroundStyle(row.tint)
                Text(row.title)
                    .font(VitalType.bodyText)
                    .foregroundStyle(VitalPalette.ink)
                Spacer(minLength: 8)
                Text(row.value)
                    .font(VitalType.tileValue.monospacedDigit())
                    .foregroundStyle(VitalPalette.ink)
            }
            .frame(minHeight: 56)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
            .accessibilityLabel(String(localized: "\(row.title), \(row.value)"))
            if showsDivider {
                Rectangle()
                    .fill(VitalPalette.hairline)
                    .frame(height: 1)
            }
        }
    }
}
