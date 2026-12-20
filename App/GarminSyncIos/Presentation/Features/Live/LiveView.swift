import SwiftUI

@MainActor
struct LiveView: View {
    @ObservedObject var viewModel: LiveViewModel

    var body: some View {
        List {
            ForEach(viewModel.metricRows, id: \.title) { row in
                HStack {
                    Label(row.title, systemImage: row.systemImage)
                    Spacer()
                    Text(row.value)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Live Metrics")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if viewModel.isActive {
                    Button("Stop", role: .destructive) {
                        viewModel.stop()
                    }
                } else {
                    Button("Start") {
                        viewModel.start()
                    }
                }
            }
        }
    }
}
