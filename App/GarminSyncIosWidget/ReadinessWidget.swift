import SwiftUI
import WidgetKit

/// Home-screen widget showing the Training Readiness Score as a stat
/// (R1), in the Field Instrument design system (R2), recomputed from the
/// app's shared SQLite store (R3). Supports exactly the small and medium
/// families (D3, R1.1). Registered in `GarminSyncWidgetBundle` alongside
/// the activity-gauge widget.
struct ReadinessWidget: Widget {
    let kind = "ReadinessWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ReadinessTimelineProvider()) { entry in
            ReadinessWidgetView(entry: entry)
        }
        .configurationDisplayName(String(localized: "Readiness"))
        .description(String(localized: "Training readiness score"))
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
