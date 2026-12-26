import Domain
import Foundation
import WidgetKit

/// Produces readiness entries by recomputing the Training Readiness Score
/// from the shared App Group store through the Domain insights pipeline
/// (D1). Any store failure or absent readiness yields a placeholder entry
/// (A11); the timeline refreshes periodically (the next hour) and is reloaded
/// by the app when a sync completes (A8).
struct ReadinessTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> ReadinessEntry {
        ReadinessEntry(date: Date(), readiness: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (ReadinessEntry) -> Void) {
        Task {
            completion(await Self.loadEntry())
        }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<ReadinessEntry>) -> Void) {
        Task {
            let entry = await Self.loadEntry()
            // Periodic refresh: the next hour, so the widget updates without
            // the app running (A8); app-initiated reloads come from
            // WidgetReloadObserver.
            let nextRefresh = Calendar.current.date(byAdding: .hour, value: 1, to: entry.date)
                ?? entry.date
            completion(Timeline(entries: [entry], policy: .after(nextRefresh)))
        }
    }

    /// Maps a recomputed readiness to an entry: a populated store yields the
    /// score, an absent readiness yields the placeholder entry (R1.2).
    /// `activity` carries today's `DailyActivityTotal` for the medium
    /// family's gauge.
    static func entry(
        from readiness: ReadinessScore?,
        placeholder: ReadinessPlaceholder = .collecting,
        now: Date,
        activity: DailyActivityTotal? = nil,
        goals: MyDayStatsSnapshot.Goals? = nil
    ) -> ReadinessEntry {
        ReadinessEntry(
            date: now,
            readiness: readiness,
            activity: activity,
            goals: goals,
            placeholder: placeholder
        )
    }

    /// Selects today's total from a day-keyed list: only the total whose day
    /// is the current calendar day, never a previous day's — no fallback and
    /// no fabricated values when today has no total.
    static func todaysActivity(
        in totals: [DailyActivityTotal],
        now: Date,
        calendar: Calendar = .current
    ) -> DailyActivityTotal? {
        let today = calendar.startOfDay(for: now)
        return totals.first { $0.date == today }
    }

    /// Recomputes the readiness entry from the shared store, or the
    /// placeholder entry on any failure (A11). A missing device row means no
    /// watch is set up and no data has been saved, so the entry directs the
    /// user to set up in the app.
    private static func loadEntry() async -> ReadinessEntry {
        let now = Date()
        guard let queue = SharedStore.openQueue() else {
            return entry(from: nil, now: now)
        }
        let repository = SharedStoreHealthStatsRepository(queue: queue)
        guard let deviceId = await repository.latestDeviceId() else {
            return entry(from: nil, placeholder: .setupRequired, now: now)
        }
        let snapshot = await HealthInsights(repository: repository).execute(deviceId: deviceId, now: now)
        // Today's totals only: the fetch starts at the current calendar day
        // so the gauge never renders a previous day's progress.
        let today = Calendar.current.startOfDay(for: now)
        let totals = await repository.dailyActivityTotals(deviceId: deviceId, since: today)
        let goals = await repository.latestGoals(deviceId: deviceId)
        return entry(
            from: snapshot.readiness,
            now: now,
            activity: todaysActivity(in: totals, now: now),
            goals: goals
        )
    }
}
