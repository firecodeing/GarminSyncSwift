import SwiftUI

@MainActor
struct LiveScreen: View {
    @ObservedObject var viewModel: LiveScreenViewModel

    var body: some View {
        ZStack(alignment: .top) {
            // Applied here (outermost) so the gradient extends under the
            // status bar and the transparent navigation bar.
            FieldMeshGradient()
                .ignoresSafeArea()
            metricsContent
        }
        .fieldPageBackground()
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
    /// Field Instrument list pattern with no card surfaces. Each row keeps
    /// the accent tint of its metric.
    private var metricsContent: some View {
        ScrollView {
            VStack(spacing: 0) {
                ForEach(Array(viewModel.metricRows.enumerated()), id: \.element.title) { index, row in
                    MetricRow(
                        title: row.title,
                        value: row.value,
                        systemImage: row.systemImage,
                        tint: row.tint,
                        showsDivider: index + 1 < viewModel.metricRows.count
                    )
                }
            }
            .padding(FieldLayout.screenInset)
        }
    }
}
