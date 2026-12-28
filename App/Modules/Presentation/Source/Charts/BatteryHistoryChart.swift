import Charts
import Domain
import SwiftUI

/// Watch battery history over the trailing week: the persisted battery
/// samples from the monitoring files as a Swift Charts line with a soft
/// gradient fill beneath. The x axis always spans the full 7 days (the
/// week-window convention, `ChartWindows.weekDomain`); the y axis is
/// pinned to the 0...100 % battery domain. The line interpolates
/// linearly between samples — the battery drains between the points the
/// monitoring files carry.
struct BatteryHistoryChart: View {
    let samples: [WatchBatterySample]
    /// Fixed x domain: defaults to the full trailing week.
    var domain: ClosedRange<Date> = ChartWindows.weekDomain()

    /// The line stroke width, matching `SmoothAreaChart.lineWidth`.
    private static let lineWidth: CGFloat = 2.4
    /// The gradient fill's top opacity at the line, matching
    /// `SmoothAreaChart.fillTopOpacity`.
    private static let fillTopOpacity = 0.22

    var body: some View {
        Chart(samples, id: \.timestamp) { sample in
            AreaMark(
                x: .value("Day", sample.timestamp),
                y: .value("Battery", sample.level)
            )
            .interpolationMethod(.linear)
            .foregroundStyle(
                LinearGradient(
                    colors: [
                        VitalPalette.battery.opacity(Self.fillTopOpacity),
                        VitalPalette.battery.opacity(0),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )

            LineMark(
                x: .value("Day", sample.timestamp),
                y: .value("Battery", sample.level)
            )
            .interpolationMethod(.linear)
            .foregroundStyle(VitalPalette.battery)
            .lineStyle(StrokeStyle(lineWidth: Self.lineWidth, lineCap: .round))
        }
        .frame(maxWidth: .infinity)
        .chartXScale(domain: domain)
        .chartYScale(domain: 0...100)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                    .font(VitalType.chartTick)
                    .foregroundStyle(VitalPalette.ink3)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading, values: [0, 50, 100]) { value in
                AxisValueLabel {
                    if let level = value.as(Int.self) {
                        Text("\(level)%")
                            .font(VitalType.chartTick)
                            .monospacedDigit()
                            .foregroundStyle(VitalPalette.ink3)
                    }
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "Battery History"))
        .accessibilityValue(accessibilityValueText)
    }

    /// The collapsed VoiceOver summary: first and last level of the window.
    private var accessibilityValueText: String {
        guard let first = samples.first, let last = samples.last else {
            return String(localized: "Not available")
        }
        return "\(first.level)% → \(last.level)%"
    }
}
