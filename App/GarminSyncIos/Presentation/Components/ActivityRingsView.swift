import SwiftUI

/// Two concentric activity rings for one day: the outer ring shows Move
/// (the day's active calories against the daily goal) and the inner ring
/// shows Exercise (the day's intensive minutes against the daily goal).
/// Ring tints are fixed semantic colors, independent of the app accent.
/// When the day has no synced data both rings render at zero with a
/// caption instead of fabricated values.
struct ActivityRingsView: View {
    /// Daily ring goals (plan constants, assumption A2).
    private static let moveGoalCalories = 350.0
    private static let exerciseGoalMinutes = 30.0

    let activeCalories: Double?
    let moderateMinutes: Int?
    let vigorousMinutes: Int?

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                ring(progress: moveProgress, color: Color(.systemPink), lineWidth: 10)
                    .frame(width: 110, height: 110)
                ring(progress: exerciseProgress, color: Color(.systemGreen), lineWidth: 8)
                    .frame(width: 76, height: 76)
            }
            if !hasData {
                Text("No synced data yet")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Intensive minutes: moderate + vigorous samples of the day.
    private var intensiveMinutes: Int? {
        if moderateMinutes == nil && vigorousMinutes == nil { return nil }
        return (moderateMinutes ?? 0) + (vigorousMinutes ?? 0)
    }

    private var hasData: Bool {
        activeCalories != nil || intensiveMinutes != nil
    }

    private var moveProgress: Double {
        guard let activeCalories else { return 0 }
        return min(max(activeCalories / Self.moveGoalCalories, 0), 1)
    }

    private var exerciseProgress: Double {
        guard let intensiveMinutes else { return 0 }
        return min(max(Double(intensiveMinutes) / Self.exerciseGoalMinutes, 0), 1)
    }

    private func ring(progress: Double, color: Color, lineWidth: CGFloat) -> some View {
        ZStack {
            Circle()
                .stroke(color.opacity(0.25), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: progress)
                .stroke(color, lineWidth: lineWidth)
                .rotationEffect(.degrees(-90))
        }
    }
}
