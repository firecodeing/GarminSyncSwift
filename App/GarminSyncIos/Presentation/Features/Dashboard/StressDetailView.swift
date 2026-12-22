import SwiftUI

/// Garmin Connect-style stress detail (D8): date navigation, a circular
/// gauge with the day's overall score and category label, a restful-
/// moments summary, a 2x2 breakdown grid (Rest / Low / Medium / High with
/// the Garmin ranges) and a 24 h Daily Timeline color-coded by range with
/// activity markers. Everything is derived from the persisted stress
/// samples in the snapshot slice — no new persistence.
struct StressDetailView: View {
    let stats: MyDayStatsSnapshot.StressStats

    @State private var selectedDate = Date()

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                dateNavigation
                dayContent
            }
            .padding()
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle("Stress")
    }

    /// Date navigation header: ‹ Saturday, March 16 ›.
    private var dateNavigation: some View {
        HStack {
            Button {
                shiftDay(by: -1)
            } label: {
                Image(systemName: "chevron.left")
            }
            Spacer()
            Text(dateTitle)
                .font(.headline)
            Spacer()
            Button {
                shiftDay(by: 1)
            } label: {
                Image(systemName: "chevron.right")
            }
        }
    }

    private func shiftDay(by days: Int) {
        selectedDate = Calendar.current.date(byAdding: .day, value: days, to: selectedDate) ?? selectedDate
    }

    private var dateTitle: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMMM d"
        return formatter.string(from: selectedDate)
    }

    @ViewBuilder
    private var dayContent: some View {
        let daySamples = samples(for: selectedDate)
        if daySamples.isEmpty {
            placeholderCard
        } else {
            let dayStats = deriveDayStats(samples: daySamples, markers: markers(for: selectedDate))
            VStack(alignment: .leading, spacing: 16) {
                gaugeCard(dayStats: dayStats)
                Text(summarySentence(restDuration: dayStats.restDuration))
                    .font(.callout)
                    .foregroundStyle(.secondary)
                breakdownCard(dayStats: dayStats)
                timelineCard(dayStats: dayStats)
            }
        }
    }

    // MARK: - Derivation (Garmin ranges: Rest 0-25, Low 26-50, Medium 51-75, High 76-100)

    /// Derives everything for one day from its samples: each sample covers
    /// the time until the next sample (the last sample covers 5 minutes);
    /// coverage longer than 15 minutes is unmeasurable time.
    private func deriveDayStats(
        samples: [MyDayStatsSnapshot.StressPoint],
        markers: [MyDayStatsSnapshot.ActivityMarker]
    ) -> DayStats {
        let calendar = Calendar.current
        var restDuration = 0.0
        var lowDuration = 0.0
        var mediumDuration = 0.0
        var highDuration = 0.0
        var unmeasurableDuration = 0.0
        for (index, sample) in samples.enumerated() {
            let coverage: TimeInterval
            if index + 1 < samples.count {
                coverage = samples[index + 1].timestamp.timeIntervalSince(sample.timestamp)
            } else {
                coverage = 5 * 60
            }
            if coverage > 15 * 60 {
                unmeasurableDuration += coverage
                continue
            }
            switch sample.value {
            case ...25:
                restDuration += coverage
            case 26...50:
                lowDuration += coverage
            case 51...75:
                mediumDuration += coverage
            default:
                highDuration += coverage
            }
        }
        let averageScore = samples.isEmpty
            ? nil
            : Int((Double(samples.reduce(0) { $0 + $1.value }) / Double(samples.count)).rounded())
        var hours: [HourBar] = []
        for hour in 0..<24 {
            let hourSamples = samples.filter { calendar.component(.hour, from: $0.timestamp) == hour }
            let isActive = markers.contains { calendar.component(.hour, from: $0.date) == hour }
            let average = hourSamples.isEmpty
                ? nil
                : hourSamples.reduce(0.0) { $0 + Double($1.value) } / Double(hourSamples.count)
            hours.append(HourBar(hour: hour, value: average, isActive: isActive))
        }
        return DayStats(
            averageScore: averageScore,
            restDuration: restDuration,
            lowDuration: lowDuration,
            mediumDuration: mediumDuration,
            highDuration: highDuration,
            unmeasurableDuration: unmeasurableDuration,
            hours: hours
        )
    }

    private func samples(for date: Date) -> [MyDayStatsSnapshot.StressPoint] {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: date)
        let nextDay = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        return stats.samples.filter { $0.timestamp >= day && $0.timestamp < nextDay }
    }

    private func markers(for date: Date) -> [MyDayStatsSnapshot.ActivityMarker] {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: date)
        let nextDay = calendar.date(byAdding: .day, value: 1, to: day) ?? day
        return stats.markers.filter { $0.date >= day && $0.date < nextDay }
    }

    // MARK: - Cards

    private func gaugeCard(dayStats: DayStats) -> some View {
        CardSurface {
            VStack(spacing: 8) {
                ZStack {
                    Circle()
                        .stroke(Color.primary.opacity(0.12), lineWidth: 10)
                    if let score = dayStats.averageScore {
                        Circle()
                            .trim(from: 0, to: CGFloat(score) / 100)
                            .stroke(
                                categoryColor(for: score),
                                style: StrokeStyle(lineWidth: 10, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                        Text("\(score)")
                            .font(.title.bold())
                    } else {
                        Text("—")
                            .font(.title.bold())
                    }
                }
                .frame(width: 120, height: 120)
                if let score = dayStats.averageScore {
                    Text("Overall · \(categoryLabel(for: score))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func breakdownCard(dayStats: DayStats) -> some View {
        CardSurface {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                breakdownItem(
                    dotColor: Color(.systemGreen),
                    title: "Rest",
                    range: "0-25",
                    duration: dayStats.restDuration
                )
                breakdownItem(
                    dotColor: Color(.systemYellow),
                    title: "Low",
                    range: "26-50",
                    duration: dayStats.lowDuration
                )
                breakdownItem(
                    dotColor: Color(.systemOrange),
                    title: "Medium",
                    range: "51-75",
                    duration: dayStats.mediumDuration
                )
                breakdownItem(
                    dotColor: Color(.systemRed),
                    title: "High",
                    range: "76-100",
                    duration: dayStats.highDuration
                )
            }
        }
    }

    private func breakdownItem(dotColor: Color, title: String, range: String, duration: TimeInterval) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(dotColor)
                .frame(width: 8, height: 8)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(title) \(range)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text(formatDuration(duration))
                    .font(.caption.bold())
            }
        }
    }

    private func timelineCard(dayStats: DayStats) -> some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                Text("Daily Timeline")
                    .font(.headline)
                GeometryReader { geometry in
                    HStack(alignment: .bottom, spacing: 2) {
                        ForEach(dayStats.hours) { hour in
                            hourBar(hour, maxHeight: geometry.size.height)
                        }
                    }
                }
                .frame(height: 80)
                legendRow
                if dayStats.unmeasurableDuration > 0 {
                    Text("Unmeasurable \(formatDuration(dayStats.unmeasurableDuration))")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    /// One 24 h bar per hour: height is the hour's average stress, the
    /// color is the range category, and a dot marks activity events.
    private func hourBar(_ hour: HourBar, maxHeight: CGFloat) -> some View {
        VStack(spacing: 2) {
            Rectangle()
                .fill(barColor(for: hour))
                .frame(
                    width: 6,
                    height: max(hour.value.map { CGFloat($0) / 100 * maxHeight } ?? 2, 2)
                )
            Circle()
                .fill(hour.isActive ? Color.accentColor : Color.clear)
                .frame(width: 4, height: 4)
        }
    }

    private func barColor(for hour: HourBar) -> Color {
        if hour.isActive { return Color.accentColor }
        guard let value = hour.value else { return Color.secondary.opacity(0.25) }
        if value <= 25 { return Color(.systemGreen) }
        return Color(.systemOrange)
    }

    private var legendRow: some View {
        HStack(spacing: 12) {
            legendItem(color: Color(.systemGreen), title: "Rest")
            legendItem(color: Color(.systemOrange), title: "Stress")
            legendItem(color: Color.accentColor, title: "Active")
            legendItem(color: Color.secondary.opacity(0.25), title: "Unmeasurable")
        }
        .font(.caption2)
    }

    private func legendItem(color: Color, title: String) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(title)
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Shared

    /// Garmin stress ranges: Rest 0-25, Low 26-50, Medium 51-75, High 76-100.
    private func categoryLabel(for score: Int) -> String {
        switch score {
        case ...25:
            return String(localized: "rest")
        case 26...50:
            return String(localized: "low")
        case 51...75:
            return String(localized: "medium")
        default:
            return String(localized: "high")
        }
    }

    private func categoryColor(for score: Int) -> Color {
        switch score {
        case ...25:
            return Color(.systemGreen)
        case 26...50:
            return Color(.systemYellow)
        case 51...75:
            return Color(.systemOrange)
        default:
            return Color(.systemRed)
        }
    }

    private func summarySentence(restDuration: TimeInterval) -> String {
        let minutes = restDuration / 60
        if minutes < 30 {
            return String(localized: "You had almost no restful moments on this day…")
        }
        if minutes < 120 {
            return String(localized: "You had some restful moments on this day.")
        }
        return String(localized: "You had plenty of restful moments on this day.")
    }

    /// "1h 05m" style duration.
    private func formatDuration(_ interval: TimeInterval) -> String {
        let totalMinutes = Int((interval / 60).rounded())
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if hours > 0 {
            return String(format: "%dh %02dm", hours, minutes)
        }
        return "\(minutes)m"
    }

    private var placeholderCard: some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                Text("Stress")
                    .font(.headline)
                Text("No synced data for this day")
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - Nested types

    private struct DayStats {
        let averageScore: Int?
        let restDuration: TimeInterval
        let lowDuration: TimeInterval
        let mediumDuration: TimeInterval
        let highDuration: TimeInterval
        let unmeasurableDuration: TimeInterval
        let hours: [HourBar]
    }

    private struct HourBar: Identifiable {
        let hour: Int
        /// Average stress of the hour, nil when unmeasurable.
        let value: Double?
        /// Whether an activity record falls in this hour.
        let isActive: Bool

        var id: Int { hour }
    }
}
