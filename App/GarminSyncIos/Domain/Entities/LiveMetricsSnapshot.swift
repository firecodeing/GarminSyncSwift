import Foundation

/// Domain mapping of a realtime metrics snapshot. Every field is optional:
/// a metric only has a value once its stream has delivered a sample.
/// Live samples are display-only: they are never persisted or exported.
struct LiveMetricsSnapshot: Equatable, Sendable {
    let heartRate: Int?
    let steps: Int?
    let calories: Int?
    let activeCalories: Int?
    let floorsAscended: Int?
    let floorsDescended: Int?
    /// Body battery percentage, nil when the watch reports it as unknown.
    let bodyBattery: Int?

    init(
        heartRate: Int? = nil,
        steps: Int? = nil,
        calories: Int? = nil,
        activeCalories: Int? = nil,
        floorsAscended: Int? = nil,
        floorsDescended: Int? = nil,
        bodyBattery: Int? = nil
    ) {
        self.heartRate = heartRate
        self.steps = steps
        self.calories = calories
        self.activeCalories = activeCalories
        self.floorsAscended = floorsAscended
        self.floorsDescended = floorsDescended
        self.bodyBattery = bodyBattery
    }
}
