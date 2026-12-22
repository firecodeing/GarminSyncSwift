import SwiftUI

@MainActor
struct LiveScreen: View {
    @ObservedObject var viewModel: LiveScreenViewModel

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(viewModel.metricRows, id: \.title) { row in
                    MetricCardView(
                        title: row.title,
                        value: row.value,
                        systemImage: row.systemImage,
                        tint: row.tint
                    )
                }
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Live Metrics")
        .task {
            viewModel.start()
        }
        .onDisappear {
            viewModel.stop()
        }
    }
}
