import Domain
import SwiftUI

// MARK: - Sample data

private let sampleDate = Date(timeIntervalSince1970: 1_700_000_000)

private let sampleChartPoints: [ChartPoint] = (0..<24).map { index in
    ChartPoint(
        date: sampleDate.addingTimeInterval(Double(index) * 3_600),
        value: Double(45 + index * 3)
    )
}

private let sampleStressPoints: [ChartPoint] = (0..<31).map { index in
    ChartPoint(
        date: sampleDate.addingTimeInterval(Double(index) * 1_800),
        value: Double((index * 7) % 100)
    )
}

private let sampleHeartRatePoints: [ChartPoint] = (0..<24).map { index in
    ChartPoint(
        date: sampleDate.addingTimeInterval(Double(index) * 3_600),
        value: Double(60 + (index * 5) % 70)
    )
}

private let sampleSleepSessions: [MyDayStatsSnapshot.SleepSession] = (0..<7).map { index in
    MyDayStatsSnapshot.SleepSession(
        startDate: sampleDate.addingTimeInterval(Double(index) * 86_400),
        endDate: sampleDate.addingTimeInterval(Double(index) * 86_400 + 28_800),
        deepDuration: 4_200 + Double(index) * 300,
        lightDuration: 7_800,
        remDuration: 3_600,
        awakeDuration: 600,
        overallScore: 84
    )
}

private let sampleSleepStageEvents: [MyDayStatsSnapshot.SleepStageEvent] = [
    MyDayStatsSnapshot.SleepStageEvent(
        startDate: sampleDate,
        endDate: sampleDate.addingTimeInterval(1_800),
        stage: "awake"
    ),
    MyDayStatsSnapshot.SleepStageEvent(
        startDate: sampleDate.addingTimeInterval(1_800),
        endDate: sampleDate.addingTimeInterval(10_800),
        stage: "light"
    ),
    MyDayStatsSnapshot.SleepStageEvent(
        startDate: sampleDate.addingTimeInterval(10_800),
        endDate: sampleDate.addingTimeInterval(15_000),
        stage: "rem"
    ),
    MyDayStatsSnapshot.SleepStageEvent(
        startDate: sampleDate.addingTimeInterval(15_000),
        endDate: sampleDate.addingTimeInterval(27_000),
        stage: "deep"
    ),
]

// MARK: - Component previews

#Preview("Goal gauge") {
    GoalGaugeView(
        activeEnergy: 612,
        activeEnergyGoal: 700,
        steps: 8_432,
        stepsGoal: 10_000
    )
    .padding()
    .background(VitalPalette.card)
}

#Preview("Metric card") {
    MetricCard(
        label: "Stress",
        value: "27",
        unit: "avg",
        badge: StatusBadge(text: "Low", tint: .good),
        chart: {
            StressLevelBarChart(
                title: "Stress",
                points: sampleStressPoints,
                isCompact: true
            )
        },
        takeaway: "Your day stayed in the low band"
    )
}

#Preview("Readiness banner") {
    ReadinessBanner(
        score: 72,
        bandWord: "Ready",
        takeaway: "Your sleep and activity trends are steady"
    )
    .padding()
}

#Preview("Sleep stage strip") {
    SleepStageStripView(
        segments: SleepStageStripView.segments(from: sampleSleepStageEvents),
        segmentHeight: 44
    )
    .padding()
    .background(VitalPalette.card)
}

#Preview("Stress chart") {
    StressLevelBarChart(
        title: "Stress",
        points: sampleStressPoints,
        isCompact: true
    )
    .padding()
    .background(VitalPalette.card)
}

#Preview("Smooth area chart") {
    SmoothAreaChart(
        title: "Body Battery",
        unit: "%",
        accent: VitalPalette.energy,
        points: sampleChartPoints,
        yDomain: 0...100,
        isCompact: true
    )
    .padding()
    .background(VitalPalette.card)
}

#Preview("Heart rate curve") {
    HrDayCurveChart(
        title: "Heart Rate",
        points: sampleHeartRatePoints
    )
    .padding()
    .background(VitalPalette.card)
}

#Preview("Week sleep bars") {
    StackedStageBars(
        title: "This week",
        sessions: sampleSleepSessions
    )
    .padding()
    .background(VitalPalette.card)
}

private let sampleWorkloadPoints: [ChartPoint] = (0..<28).map { index in
    ChartPoint(
        date: sampleDate.addingTimeInterval(Double(index) * 86_400),
        value: Double(40 + (index * 13) % 55)
    )
}

#Preview("Metric bars") {
    MetricBarChart(
        title: "Daily workload",
        unit: "min",
        accent: VitalPalette.hrv,
        points: sampleWorkloadPoints
    )
    .padding()
    .background(VitalPalette.card)
}
