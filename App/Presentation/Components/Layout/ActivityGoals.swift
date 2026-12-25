import Foundation

/// The activity goal design constants (A8): no goal data exists anywhere
/// in the domain, so the dashboard's goal gauge renders against these
/// named design constants — honestly labeled "of 10,000 goal" /
/// "of 700 goal" so they read as reference targets, NOT as fabricated
/// device data. They are future roadmap candidates for user-configurable
/// goals; these constants are the single seam to change when that lands.
public enum ActivityGoals {
    /// The daily step goal.
    public static let steps = 10_000

    /// The daily active-energy goal, in kilocalories.
    public static let activeEnergyCalories = 700
}
