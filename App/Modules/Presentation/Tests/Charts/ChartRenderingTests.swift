import SwiftUI
import Testing
import UIKit
@testable import Domain
@testable import Presentation

/// Rendering tests for the four week charts of the date-labels item:
/// each chart is rendered inside a width-capped container and the
/// width it lays out at must equal the cap (the charts fill the
/// card's inner width), and each chart renders a non-empty image
/// from week-range data with month-day axis labels.
@MainActor
struct ChartRenderingTests {
    /// The width cap of the test container.
    private let cap: CGFloat = 320

    // MARK: Full width inside a width-capped container

    @Test
    func metricBarChartFillsTheWidthCappedContainer() {
        #expect(laidOutWidth(of: metricBarChart, cap: cap) == cap)
    }

    @Test
    func batteryHistoryChartFillsTheWidthCappedContainer() {
        #expect(laidOutWidth(of: batteryHistoryChart, cap: cap) == cap)
    }

    @Test
    func stackedStageBarsFillTheWidthCappedContainer() {
        #expect(laidOutWidth(of: stackedStageBars, cap: cap) == cap)
    }

    @Test
    func intensityChartsFillTheWidthCappedContainer() {
        #expect(laidOutWidth(of: intensityCharts, cap: cap) == cap)
    }

    // MARK: Smoke rendering with week-range data

    @Test
    func metricBarChartRendersWeekRangeData() {
        #expect(renders(metricBarChart))
    }

    @Test
    func batteryHistoryChartRendersWeekRangeData() {
        #expect(renders(batteryHistoryChart))
    }

    @Test
    func stackedStageBarsRenderWeekRangeData() {
        #expect(renders(stackedStageBars))
    }

    @Test
    func intensityChartsRenderWeekRangeData() {
        #expect(renders(intensityCharts))
    }

    // MARK: Helpers

    /// Lays out `chart` as the root of a host window capped at `cap`
    /// points wide and returns the width the chart view itself ended
    /// up at, read through `onGeometryChange` on the chart.
    private func laidOutWidth<Content: View>(of chart: Content, cap: CGFloat) -> CGFloat? {
        var width: CGFloat?
        let observed = chart.onGeometryChange(for: CGFloat.self, of: { $0.size.width }, action: { width = $0 })
        let host = UIHostingController(rootView: observed)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: cap, height: 400))
        window.rootViewController = host
        window.makeKeyAndVisible()
        host.view.layoutIfNeeded()
        window.isHidden = true
        return width
    }

    /// Renders `chart` at a fixed size and returns whether it produced
    /// a non-empty image.
    private func renders<Content: View>(_ chart: Content) -> Bool {
        guard let image = ImageRenderer(content: chart.frame(width: cap, height: 200)).uiImage else {
            return false
        }
        return image.size.width > 0 && image.size.height > 0
    }

    // MARK: Week-range fixtures

    private var weekDays: [Date] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        return (-6...0).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    }

    private var metricBarChart: MetricBarChart {
        MetricBarChart(
            title: "Training load",
            unit: "load",
            accent: .blue,
            points: weekDays.enumerated().map { ChartPoint(date: $0.element, value: Double(20 + $0.offset * 5)) },
            domain: ChartWindows.weekDomain()
        )
    }

    private var batteryHistoryChart: BatteryHistoryChart {
        BatteryHistoryChart(
            samples: weekDays.enumerated().map { WatchBatterySample(timestamp: $0.element, level: 95 - $0.offset * 3) }
        )
    }

    private var stackedStageBars: StackedStageBars {
        StackedStageBars(
            title: "This week",
            sessions: weekDays.enumerated().map { _, day in
                MyDayStatsSnapshot.SleepSession(
                    startDate: day,
                    endDate: nil,
                    deepDuration: 3_600,
                    lightDuration: 7_200,
                    remDuration: 5_400,
                    awakeDuration: 600,
                    overallScore: nil
                )
            },
            domain: ChartWindows.weekDomain()
        )
    }

    private var intensityCharts: IntensityCharts {
        IntensityCharts(
            days: weekDays.enumerated().map {
                DailyIntensity(
                    day: $0.element,
                    moderateMinutes: Double(10 + $0.offset * 2),
                    vigorousMinutes: Double(5 + $0.offset)
                )
            }
        )
    }
}
