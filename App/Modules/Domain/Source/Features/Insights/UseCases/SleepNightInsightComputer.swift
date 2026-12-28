import Foundation

/// Pure sleep-night insight computations over a night's stage events
/// (plan section 6). Domain returns values only — Presentation maps
/// them to localized strings.
public enum SleepNightInsightComputer {
    /// Whether the night shows the deep-early / REM-late pattern: deep
    /// sleep concentrated in the first half of the night span and REM
    /// in the second half — the pattern behind well-rated mornings.
    /// Unknown stage strings are skipped; the pattern must hold
    /// strictly in both halves.
    public static func hasDeepEarlyRemLatePattern(events: [MyDayStatsSnapshot.SleepStageEvent]) -> Bool {
        let events = events.sorted { $0.startDate < $1.startDate }
        guard let first = events.first, let last = events.last, last.endDate > first.startDate else {
            return false
        }
        let midpoint = first.startDate.addingTimeInterval(last.endDate.timeIntervalSince(first.startDate) / 2)
        var deepFirstHalf = 0.0
        var deepSecondHalf = 0.0
        var remFirstHalf = 0.0
        var remSecondHalf = 0.0
        for event in events {
            let duration = max(0, event.endDate.timeIntervalSince(event.startDate))
            let inFirstHalf = event.startDate < midpoint
            switch event.stage.lowercased() {
            case "deep":
                if inFirstHalf {
                    deepFirstHalf += duration
                } else {
                    deepSecondHalf += duration
                }
            case "rem":
                if inFirstHalf {
                    remFirstHalf += duration
                } else {
                    remSecondHalf += duration
                }
            default:
                break
            }
        }
        return deepFirstHalf > 0 && remSecondHalf > 0
            && deepFirstHalf > deepSecondHalf && remSecondHalf > remFirstHalf
    }
}
