import Foundation
import Testing
@testable import Domain

/// Locks the watch-reported resting heart rate use case: per calendar
/// day, the nightly resting value of the day's latest entry carrying
/// one, else the live current-day value of the day's latest entry
/// carrying one; days without a watch-reported entry yield no point —
/// never a locally derived value. Also locks the 30-day average over
/// the reported values only and the delta vs the previous calendar day.
struct RestingHeartRateStatsTests {
    private let now = Date(timeIntervalSince1970: 1_772_000_000)

    private var calendar: Calendar { Calendar.current }

    private var today: Date { calendar.startOfDay(for: now) }

    private func makeUseCase(
        entries: [MyDayStatsSnapshot.RestingHeartRateEntry]
    ) -> (RestingHeartRateStats, MyDayStatsRepositoryMock) {
        let myDayStats = MyDayStatsRepositoryMock()
        myDayStats
            .restingHeartRateEntriesDeviceIdStringSinceDateMyDayStatsSnapshotRestingHeartRateEntryReturnValue = entries
        return (RestingHeartRateStats(myDayStatsRepository: myDayStats), myDayStats)
    }

    private func entry(
        _ date: Date,
        restingHeartRate: Int? = nil,
        currentDayRestingHeartRate: Int? = nil
    ) -> MyDayStatsSnapshot.RestingHeartRateEntry {
        MyDayStatsSnapshot.RestingHeartRateEntry(
            date: date,
            restingHeartRate: restingHeartRate,
            currentDayRestingHeartRate: currentDayRestingHeartRate
        )
    }

    @Test
    func nightlyValueIsUsedPerDay() async throws {
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let entries = [
            entry(yesterday.addingTimeInterval(9 * 3_600), restingHeartRate: 52),
            entry(today.addingTimeInterval(9 * 3_600), restingHeartRate: 55),
        ]
        let (useCase, _) = makeUseCase(entries: entries)

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        #expect(snapshot.latest?.bpm == 55)
        let yesterdayPoint = try #require(
            snapshot.days.first { calendar.isDate($0.date, inSameDayAs: yesterday) }
        )
        #expect(yesterdayPoint.value == 52)
        let todayPoint = try #require(snapshot.days.first { calendar.isDate($0.date, inSameDayAs: today) })
        #expect(todayPoint.value == 55)
    }

    @Test
    func fetchStartsAtTheOldestDayOfTheWindow() async {
        let (useCase, mock) = makeUseCase(entries: [])

        _ = await useCase.execute(deviceId: "device-1", now: now)

        let expectedStart = calendar.date(byAdding: .day, value: -29, to: today) ?? today
        #expect(
            mock
                .restingHeartRateEntriesDeviceIdStringSinceDateMyDayStatsSnapshotRestingHeartRateEntryReceivedInvocations
                .map(\.since) == [expectedStart]
        )
    }

    @Test
    func liveCurrentDayValueIsUsedAsFallback() async throws {
        // The entry carries no nightly value: the live current-day
        // value of the day's latest entry carrying one is the point.
        let entries = [
            entry(today.addingTimeInterval(9 * 3_600), currentDayRestingHeartRate: 53),
        ]
        let (useCase, _) = makeUseCase(entries: entries)

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        #expect(snapshot.latest?.bpm == 53)
        let todayPoint = try #require(snapshot.days.first { calendar.isDate($0.date, inSameDayAs: today) })
        #expect(todayPoint.value == 53)
    }

    @Test
    func latestNightlyEntryWinsWithinADay() async throws {
        // Two entries on the same day, both carrying a nightly value:
        // the later one wins.
        let entries = [
            entry(today.addingTimeInterval(9 * 3_600), restingHeartRate: 52),
            entry(today.addingTimeInterval(13 * 3_600), restingHeartRate: 55),
        ]
        let (useCase, _) = makeUseCase(entries: entries)

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        #expect(snapshot.latest?.bpm == 55)

        // A later entry carrying only the live value does not override
        // the nightly value of an earlier entry.
        let mixed = [
            entry(today.addingTimeInterval(9 * 3_600), restingHeartRate: 52),
            entry(today.addingTimeInterval(13 * 3_600), currentDayRestingHeartRate: 54),
        ]
        let (mixedUseCase, _) = makeUseCase(entries: mixed)

        let mixedSnapshot = await mixedUseCase.execute(deviceId: "device-1", now: now)

        #expect(mixedSnapshot.latest?.bpm == 52)
    }

    @Test
    func dayWithoutEntriesProducesNoPoint() async throws {
        // Entries exist for today only; yesterday yields no point —
        // never a fabricated value.
        let entries = [
            entry(today.addingTimeInterval(9 * 3_600), restingHeartRate: 60),
        ]
        let (useCase, _) = makeUseCase(entries: entries)

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        #expect(snapshot.days.count == 1)
        let yesterday = calendar.date(byAdding: .day, value: -1, to: today)
        #expect(
            !snapshot.days.contains { calendar.isDate($0.date, inSameDayAs: yesterday ?? today) }
        )
    }

    @Test
    func entryWithoutAnyValueProducesNoPoint() async {
        // An entry carrying neither field yields no point for its day.
        let entries = [
            entry(today.addingTimeInterval(9 * 3_600)),
        ]
        let (useCase, _) = makeUseCase(entries: entries)

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        #expect(snapshot.days.isEmpty)
        #expect(snapshot.latest == nil)
        #expect(snapshot.thirtyDayAverage == nil)
    }

    @Test
    func thirtyDayAverageCoversReportedValuesOnly() async throws {
        let day3 = calendar.date(byAdding: .day, value: -2, to: today) ?? today
        let day2 = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let entries = [
            entry(day3.addingTimeInterval(9 * 3_600), restingHeartRate: 50),
            entry(day2.addingTimeInterval(9 * 3_600), restingHeartRate: 53),
            entry(today.addingTimeInterval(9 * 3_600), restingHeartRate: 60),
        ]
        let (useCase, _) = makeUseCase(entries: entries)

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        #expect(snapshot.days.count == 3)
        // Mean of the reported values (50 + 53 + 60) / 3 = 54.33,
        // rounded to 54; the 27 days without entries do not count.
        #expect(snapshot.thirtyDayAverage == 54)
        #expect(snapshot.latest?.bpm == 60)
        #expect(snapshot.deltaFromPreviousDay == 7)
    }

    @Test
    func deltaIsNilWhenPreviousDayHasNoPoint() async {
        let entries = [
            entry(today.addingTimeInterval(9 * 3_600), restingHeartRate: 60),
        ]
        let (useCase, _) = makeUseCase(entries: entries)

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        #expect(snapshot.deltaFromPreviousDay == nil)
        #expect(snapshot.thirtyDayAverage == 60)
    }

    @Test
    func pagedNowAnchorShiftsTheWindow() async throws {
        // Paging re-anchors the window: with `now` ten days back, the
        // series covers that anchor's 30 days and the fetch starts at
        // the start of its oldest day.
        let anchor = calendar.date(byAdding: .day, value: -10, to: now) ?? now
        let anchorToday = calendar.startOfDay(for: anchor)
        let anchorYesterday = calendar.date(byAdding: .day, value: -1, to: anchorToday) ?? anchorToday
        let entries = [
            entry(anchorYesterday.addingTimeInterval(9 * 3_600), restingHeartRate: 58),
            entry(anchorToday.addingTimeInterval(9 * 3_600), restingHeartRate: 61),
        ]
        let (useCase, mock) = makeUseCase(entries: entries)

        let snapshot = await useCase.execute(deviceId: "device-1", now: anchor)

        #expect(snapshot.latest?.bpm == 61)
        #expect(snapshot.days.count == 2)
        let expectedStart = calendar.date(byAdding: .day, value: -29, to: anchorToday) ?? anchorToday
        #expect(
            mock
                .restingHeartRateEntriesDeviceIdStringSinceDateMyDayStatsSnapshotRestingHeartRateEntryReceivedInvocations
                .map(\.since) == [expectedStart]
        )
        // A point of the real today is outside the paged window.
        #expect(
            !snapshot.days.contains { calendar.isDate($0.date, inSameDayAs: today) }
        )
    }

    @Test
    func emptyHistoryYieldsEmptySnapshot() async {
        let (useCase, _) = makeUseCase(entries: [])

        let snapshot = await useCase.execute(deviceId: "device-1", now: now)

        #expect(snapshot.latest == nil)
        #expect(snapshot.thirtyDayAverage == nil)
        #expect(snapshot.days.isEmpty)
        #expect(snapshot.deltaFromPreviousDay == nil)
    }
}
