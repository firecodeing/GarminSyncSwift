import SwiftUI

/// A minimal quiet dashboard entry row (user decision D-ENTRIES): the
/// label in the `metric` type with a trailing chevron in `ink3`, at
/// least a 44 pt target, no chart, no value, no card surface — wrapped
/// in a `NavigationLink`. Used exactly twice on the dashboard so the
/// Heart Rate detail and Live Metrics stay reachable.
struct DashboardEntryRow<Destination: View>: View {
    let label: String
    let destination: Destination

    init(label: String, destination: Destination) {
        self.label = label
        self.destination = destination
    }

    var body: some View {
        NavigationLink {
            destination
        } label: {
            HStack {
                Text(label)
                    .font(VitalType.metric)
                    .foregroundStyle(VitalPalette.ink)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(VitalType.unit)
                    .foregroundStyle(VitalPalette.ink3)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
