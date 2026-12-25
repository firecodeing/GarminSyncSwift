import SwiftUI
import WidgetKit

/// The widget extension's entry point: every widget kind the app ships.
/// The readiness widget (score in the small family, double goal gauge in
/// the medium family) and the activity-gauge widget (the double goal gauge
/// in its own small square) share one timeline provider and entry — the
/// recompute serves both kinds.
@main
struct GarminSyncWidgetBundle: WidgetBundle {
    var body: some Widget {
        ReadinessWidget()
        ActivityGaugeWidget()
    }
}
