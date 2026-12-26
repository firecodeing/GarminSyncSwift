/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, fixture from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Foundation
import GarminEntities
import Testing
@testable import GarminCore

@Suite("FIT sleep stage estimator")
struct FitSleepStageEstimatorTests {
    private let base = Date(timeIntervalSince1970: 1_700_000_000)

    /// A stretch of raw minutes that all score as sleep (no movement, a steady
    /// heart rate), surrounded by stretches the watch called awake.
    private func qualifyingNight() -> [FitRawSleepMinute] {
        var minutes: [FitRawSleepMinute] = []
        for index in 0..<60 {
            minutes.append(FitRawSleepMinute(time: base.addingTimeInterval(TimeInterval(index * 60)), kind: .awake))
        }
        for index in 60..<360 {
            minutes.append(FitRawSleepMinute(
                time: base.addingTimeInterval(TimeInterval(index * 60)),
                kind: .raw,
                movement: 0,
                heartRate: 55
            ))
        }
        for index in 360..<420 {
            minutes.append(FitRawSleepMinute(time: base.addingTimeInterval(TimeInterval(index * 60)), kind: .awake))
        }
        return minutes
    }

    @Test
    func estimateAllIsDeterministic() {
        let minutes = qualifyingNight()
        let first = FitSleepStageEstimator.estimateAll(minutes)
        let second = FitSleepStageEstimator.estimateAll(minutes)
        #expect(first == second)
        #expect(!first.isEmpty)
    }

    @Test
    func findsNightOfAtLeast150SleepMinutesBetweenBreaks() throws {
        let sessions = FitSleepStageEstimator.estimateAll(qualifyingNight())

        #expect(sessions.count == 1)
        let session = try #require(sessions.first)
        #expect(session.sleepMinutes >= 150)
        #expect(session.onset > base)
        #expect(session.end < base.addingTimeInterval(420 * 60))
        #expect(!session.stages.isEmpty)
    }

    @Test
    func streamTooShortToSettleYieldsNoSessions() {
        var minutes: [FitRawSleepMinute] = []
        for index in 0..<100 {
            minutes.append(FitRawSleepMinute(
                time: base.addingTimeInterval(TimeInterval(index * 60)),
                kind: .raw,
                movement: 0,
                heartRate: 55
            ))
        }

        #expect(FitSleepStageEstimator.estimateAll(minutes).isEmpty)
    }

    @Test
    func estimatePicksTheSessionWithTheMostSleep() {
        var minutes = qualifyingNight()
        // A second, shorter night later in the stream.
        let later = base.addingTimeInterval(5_000 * 60)
        for index in 0..<200 {
            minutes.append(FitRawSleepMinute(
                time: later.addingTimeInterval(TimeInterval(index * 60)),
                kind: .raw,
                movement: 0,
                heartRate: 55
            ))
        }

        let session = FitSleepStageEstimator.estimate(minutes)
        #expect(session?.sleepMinutes == FitSleepStageEstimator.estimateAll(minutes).map(\.sleepMinutes).max())
    }
}
