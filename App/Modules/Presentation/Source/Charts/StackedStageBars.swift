import Charts
import Domain
import SwiftUI

/// Weekly sleep as stacked stage bars — awake, REM, light and deep
/// segments per night with 2 pt rounded corners, a dashed average rule
/// across the nights, and month-day date labels under the bars. Built over the
/// persisted `SleepSession` stage durations; sessions with no sleep
/// produce no bar (values are never fabricated).
struct StackedStageBars: View {
    let title: String
    let sessions: [MyDayStatsSnapshot.SleepSession]
    /// Fixed x domain: the "This week" card always spans the full 7
    /// days (`ChartWindows.weekDomain`), nights without data showing as
    /// empty day cells; nil auto-fits the axis to the plotted nights.
    var domain: ClosedRange<Date>? = nil
    /// Night-change callback of a super-threshold horizontal drag.
    var onNavigate: ((ChartNavigationDirection) -> Void)? = nil

    /// The stacked bar width (the HTML `#week-sleep` `colW = 26`).
    static let barWidth: CGFloat = 26

    /// The bar plot height and the date-label zone beneath it
    /// (the HTML `#week-sleep` mounts `120 + 18` px).
    static let plotHeight: CGFloat = 120
    static let labelZoneHeight: CGFloat = 18

    /// The dashed average rule's dash pattern and opacity (the HTML
    /// `#week-sleep` rule: `stroke-dasharray: 3 4`, `opacity: 0.6`).
    static let averageRuleDash: [CGFloat] = [3, 4]
    static let averageRuleOpacity = 0.6

    /// The fixed y domain of the week bars (the HTML `#week-sleep`
    /// `yMax = 9` hours in minutes) — never auto-fit to the data.
    static let yDomain: ClosedRange<Double> = 0...540

    var body: some View {
        if sessions.isEmpty {
            emptyPlaceholder
        } else {
            chart
                .frame(
                    maxWidth: .infinity,
                    minHeight: Self.plotHeight + Self.labelZoneHeight,
                    maxHeight: Self.plotHeight + Self.labelZoneHeight
                )
                .chartInspection(
                    points: sortedInspectionPoints,
                    label: { point in
                        "\(DateFormatters.weekdayLabel(point.date)): \(DurationFormatters.compact(point.value * 60))"
                    },
                    onNavigate: onNavigate
                )
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(title)
                .accessibilityValue(ChartAccessibility.stageBarsValue(sessions: sessions))
        }
    }

    @ViewBuilder
    private var chart: some View {
        if let domain {
            configuredChart.chartXScale(domain: domain)
        } else {
            configuredChart
        }
    }

    private var configuredChart: some View {
        Chart {
            // The dashed average rule is declared first so it draws
            // beneath the bars (the HTML appends the rule before the
            // rects).
            RuleMark(y: .value("Average", averageTotalMinutes))
                .foregroundStyle(VitalPalette.ink3.opacity(Self.averageRuleOpacity))
                .lineStyle(StrokeStyle(lineWidth: 1, dash: Self.averageRuleDash))
            // Segments stack bottom-up in declaration order: awake at
            // the bottom, then REM, light and deep (the HTML rect order).
            ForEach(sessions, id: \.startDate) { session in
                BarMark(
                    x: .value("Night", session.startDate),
                    y: .value("Awake", session.awakeDuration / 60),
                    width: .fixed(Self.barWidth)
                )
                .cornerRadius(2)
                .foregroundStyle(VitalPalette.awake)
                BarMark(
                    x: .value("Night", session.startDate),
                    y: .value("REM", session.remDuration / 60),
                    width: .fixed(Self.barWidth)
                )
                .cornerRadius(2)
                .foregroundStyle(VitalPalette.sleepRem)
                BarMark(
                    x: .value("Night", session.startDate),
                    y: .value("Light", session.lightDuration / 60),
                    width: .fixed(Self.barWidth)
                )
                .cornerRadius(2)
                .foregroundStyle(VitalPalette.sleepLight)
                BarMark(
                    x: .value("Night", session.startDate),
                    y: .value("Deep", session.deepDuration / 60),
                    width: .fixed(Self.barWidth)
                )
                .cornerRadius(2)
                .foregroundStyle(VitalPalette.sleepDeep)
            }
        }
        .chartYScale(domain: Self.yDomain)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                    .font(VitalType.chartTick)
                    .foregroundStyle(VitalPalette.ink3)
            }
        }
    }

    /// The plotted nights in drawn (ascending start date) order, for
    /// the inspection mapping.
    private var sortedInspectionPoints: [ChartPoint] {
        sessions
            .sorted { $0.startDate < $1.startDate }
            .map { ChartPoint(date: $0.startDate, value: Self.totalMinutes(of: $0)) }
    }

    /// The total sleep of one night, in minutes.
    static func totalMinutes(of session: MyDayStatsSnapshot.SleepSession) -> Double {
        (session.deepDuration + session.lightDuration + session.remDuration) / 60
    }

    /// The average total sleep of the plotted nights, in minutes, for
    /// the dashed reference rule — already in minutes, on the same
    /// scale as the bars (`totalMinutes`), never divided a second time.
    static func averageTotalMinutes(ofSessions sessions: [MyDayStatsSnapshot.SleepSession]) -> Double {
        guard !sessions.isEmpty else {
            return 0
        }
        return sessions.map { totalMinutes(of: $0) }.reduce(0, +) / Double(sessions.count)
    }

    /// The rule height of the plotted nights.
    private var averageTotalMinutes: Double {
        Self.averageTotalMinutes(ofSessions: sessions)
    }

    private var emptyPlaceholder: some View {
        Text("No synced data for this period")
            .font(VitalType.bodyText)
            .foregroundStyle(VitalPalette.ink2)
            .frame(maxWidth: .infinity, minHeight: 60)
    }
}
