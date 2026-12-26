/*  Copyright (C) 2024-2026 Daniele Gobbetti, José Rebelo, Thomas Kuehne
 Swift port for garmin_sync_ios.

 This file is part of Gadgetbridge, ported under the terms of the
 GNU Affero General Public License as published by the Free Software
 Foundation, either version 3 of the License, or (at your option) any
 later version.

 This program is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU Affero General Public License for more details.

 You should have received a copy of the GNU Affero General Public License
 along with this program.  If not, see <https://www.gnu.org/licenses/>. */

import Foundation
import GarminEntities

/// Every constant of the estimator. The defaults were fitted on three nights
/// of one wearer's Venu SQ; a test can tighten or loosen them. Port of
/// Gadgetbridge's `SleepEstimatorConfig`.
struct FitSleepEstimatorConfig {
    /// Activity assigned to a minute the watch itself called awake.
    var awakeActivity: Float = 10
    /// Weighted activity at or above which a raw minute counts as awake.
    var sleepThreshold: Float = 8
    /// A run of not sleeping this long splits candidate blocks and ends a night.
    var maxBreakMinutes = 45
    /// Sleep onset is the first sleep run this long; the end is the last one.
    var onsetRunMinutes = 10
    var endRunMinutes = 10
    var minWindowMinutes = 180
    var minSleepMinutes = 150
    var heartRateSmoothHalf = 2
    var baselineHalf = 45
    var deviationHalf = 3
    var movementHalf = 2
    /// A wake run this long resets the post-wake light-sleep rule.
    var wakeRunMinutes = 3
    var remLatencyMinutes = 60
    var postWakeLightMinutes = 10
    var deviationScale: Float = 2
    var variabilityWeight: Float = 0.5
    var deepMovementPenalty: Float = 0.6
    var remMovementPenalty: Float = 0.4
    var deepPriorStart: Float = 0.5
    var deepPriorSlope: Float = -1.0
    var remPriorStart: Float = -0.6
    var remPriorSlope: Float = 1.2
    var deepThreshold: Float = 0.6
    var remThreshold: Float = 0.6
    var minSegmentMinutes = 5
    var bridgeMinutes = 2
    var deepShareMin: Float = 0.10
    var deepShareMax: Float = 0.25
    var remShareMin: Float = 0.15
    var remShareMax: Float = 0.30
    var adaptStep: Float = 0.1
    var adaptMaxIterations = 8
}

/// The input on a one-minute grid: sorted, duplicates resolved (last wins),
/// missing minutes filled as not worn so a partial file behaves like a gap.
/// Port of Gadgetbridge's `MinuteGrid`.
private struct FitSleepMinuteGrid {
    private let startMinute: Int64
    let kinds: [FitRawSleepKind]
    let movement: [Float]
    /// Beats per minute, or NaN when the minute carried none.
    let heartRate: [Float]

    var size: Int { kinds.count }

    func timeAt(_ index: Int) -> Date {
        Date(timeIntervalSince1970: Double((startMinute + Int64(index)) * 60))
    }

    /// Movement for scoring: the watch's own awake verdict counts as strong movement.
    func activity(_ config: FitSleepEstimatorConfig) -> [Float] {
        (0..<size).map { index in
            switch kinds[index] {
            case .raw: movement[index]
            case .awake: config.awakeActivity
            case .unmeasurable: 0
            }
        }
    }

    static func of(_ minutes: [FitRawSleepMinute]) -> FitSleepMinuteGrid? {
        guard !minutes.isEmpty else { return nil }
        // A stable sort by time keeps the file order for equal minutes, so
        // the last minute of a duplicated slot wins exactly as in Gadgetbridge.
        let sorted = minutes.enumerated().sorted { lhs, rhs in
            if lhs.element.time == rhs.element.time { return lhs.offset < rhs.offset }
            return lhs.element.time < rhs.element.time
        }.map(\.element)
        var byMinute: [Int64: FitRawSleepMinute] = [:]
        var order: [Int64] = []
        for minute in sorted {
            let slot = Int64(minute.time.timeIntervalSince1970 / 60)
            if byMinute[slot] == nil { order.append(slot) }
            byMinute[slot] = minute
        }
        guard let first = order.min(), let last = order.max() else { return nil }
        let size = Int(last - first + 1)
        var kinds = [FitRawSleepKind](repeating: .unmeasurable, count: size)
        var movement = [Float](repeating: 0, count: size)
        var heartRate = [Float](repeating: .nan, count: size)
        for (slot, minute) in byMinute {
            let index = Int(slot - first)
            kinds[index] = minute.kind
            if minute.kind == .raw {
                let moved = max(minute.movement, 0)
                movement[index] = moved.isFinite ? moved : 0
                if let bpm = minute.heartRate, bpm.isFinite, bpm > 0 {
                    heartRate[index] = bpm
                }
            }
        }
        return FitSleepMinuteGrid(startMinute: first, kinds: kinds, movement: movement, heartRate: heartRate)
    }
}

/// The per-minute sleep/wake labels the estimator works on, and runs over them.
/// Port of Gadgetbridge's `SleepLabels`.
private enum FitSleepLabels {
    static let sleep: Character = "S"
    static let wake: Character = "W"
    static let gap: Character = "G"

    struct LabelRun {
        let label: Character
        let start: Int
        let length: Int
    }

    static func runsOf(_ labels: [Character], from: Int = 0, to: Int? = nil) -> [LabelRun] {
        let to = to ?? labels.count
        if from >= to { return [] }
        var runs: [LabelRun] = []
        var start = from
        for index in (from + 1)...to {
            if index == to || labels[index] != labels[start] {
                runs.append(LabelRun(label: labels[start], start: start, length: index - start))
                start = index
            }
        }
        return runs
    }
}

/// Webster's rescoring rules (Webster 1982, as used with Cole-Kripke): the
/// first sleep minutes after a wake run are still wake, and a short sleep
/// run between long wake runs is wake. Passes repeat until stable: a wake
/// run that grew carries over again. Port of Gadgetbridge's
/// `WebsterRescoring`.
private enum FitWebsterRescoring {
    /// The estimator's constants were fitted with three passes, so it is not a single pass.
    static let defaultPasses = 3

    static func apply(_ labels: inout [Character], passes: Int = defaultPasses) {
        for _ in 0..<passes {
            let carried = carryOver(&labels)
            let bridged = bridge(&labels)
            if !carried && !bridged { return }
        }
    }

    /// Rule 1: the first sleep minutes after a wake run are still wake.
    /// Returns whether anything changed.
    @discardableResult
    static func carryOver(_ labels: inout [Character]) -> Bool {
        var changed = false
        let runs = FitSleepLabels.runsOf(labels)
        for (position, run) in runs.enumerated() {
            if run.label != FitSleepLabels.wake { continue }
            guard position + 1 < runs.count else { continue }
            let next = runs[position + 1]
            if next.label != FitSleepLabels.sleep { continue }
            let toWake: Int
            if run.length >= 15 { toWake = 4 }
            else if run.length >= 10 { toWake = 3 }
            else if run.length >= 4 { toWake = 1 }
            else { toWake = 0 }
            for index in next.start..<(next.start + min(toWake, next.length)) {
                labels[index] = FitSleepLabels.wake
                changed = true
            }
        }
        return changed
    }

    /// Rules 2 and 3: a short sleep run between long wake runs is wake.
    /// Returns whether anything changed.
    @discardableResult
    static func bridge(_ labels: inout [Character]) -> Bool {
        var changed = false
        let runs = FitSleepLabels.runsOf(labels)
        for (position, run) in runs.enumerated() {
            if run.label != FitSleepLabels.sleep { continue }
            guard position > 0, position + 1 < runs.count else { continue }
            let before = runs[position - 1]
            let after = runs[position + 1]
            if before.label != FitSleepLabels.wake || after.label != FitSleepLabels.wake { continue }
            let bounded = min(before.length, after.length)
            if (run.length <= 6 && bounded >= 10) || (run.length <= 10 && bounded >= 20) {
                for index in run.start..<(run.start + run.length) {
                    labels[index] = FitSleepLabels.wake
                }
                changed = true
            }
        }
        return changed
    }
}

/// A candidate night: window indices into the grid and how many minutes scored as sleep.
private struct FitSleepBlock {
    let onset: Int
    let end: Int
    let sleepCount: Int
}

/// Grid indices `[start, end)`.
private struct FitLabelSpan {
    let start: Int
    let end: Int
}

private struct FitStagedWindow {
    let stages: [FitEstimatedSleepStage]
    let deepThreshold: Float
    let remThreshold: Float
}

/// Per-minute stage features over one window. Indices are window-local.
/// Port of Gadgetbridge's `StageFeatures`.
private struct FitStageFeatures {
    let deviation: [Float]
    let variability: [Float]
    let variabilityMedian: Float
    let movement: [Float]
    let sinceWake: [Int]

    private static let minVariabilitySamples = 4

    static func of(
        grid: FitSleepMinuteGrid,
        labels: [Character],
        onset: Int,
        end: Int,
        config: FitSleepEstimatorConfig
    ) -> FitStageFeatures {
        let length = end - onset
        let heartRate = (0..<length).map { grid.heartRate[onset + $0] }
        let sleeping = (0..<length).map { labels[onset + $0] == FitSleepLabels.sleep }

        let smoothed = (0..<length).map { index in
            medianOf(heartRate, from: index - config.heartRateSmoothHalf, to: index + config.heartRateSmoothHalf)
        }
        // The baseline follows the night: heart rate keeps falling for an hour after onset.
        let deviation = (0..<length).map { index -> Float in
            let base = medianOf(
                smoothed,
                from: index - config.baselineHalf,
                to: index + config.baselineHalf,
                mask: sleeping
            )
            if smoothed[index].isNaN || base.isNaN { return 0 }
            return smoothed[index] - base
        }

        let rawVariability = (0..<length).map { index in
            standardDeviationOf(heartRate, from: index - config.deviationHalf, to: index + config.deviationHalf)
        }
        var sleepingVariability: [Float] = []
        for index in 0..<length where sleeping[index] && !rawVariability[index].isNaN {
            sleepingVariability.append(rawVariability[index])
        }
        let variabilityMedian = sleepingVariability.isEmpty
            ? 1
            : medianOf(sleepingVariability, from: 0, to: sleepingVariability.count - 1)
        let variability = (0..<length).map { index in
            rawVariability[index].isNaN ? variabilityMedian : rawVariability[index]
        }

        let activity = grid.activity(config)
        let movement = (0..<length).map { index -> Float in
            var sum: Float = 0
            for at in (index - config.movementHalf)...(index + config.movementHalf) where (0..<length).contains(at) {
                sum += activity[onset + at]
            }
            return sum
        }

        // Minutes since the last wake or gap run of at least wakeRunMinutes ended.
        var sinceWake = [Int](repeating: Int.max, count: length)
        var runLength = 0
        var lastWakeEnd = -1
        for index in 0..<length {
            if sleeping[index] {
                if runLength >= config.wakeRunMinutes { lastWakeEnd = index }
                runLength = 0
                if lastWakeEnd >= 0 { sinceWake[index] = index - lastWakeEnd }
            } else {
                runLength += 1
            }
        }

        return FitStageFeatures(
            deviation: deviation,
            variability: variability,
            variabilityMedian: variabilityMedian,
            movement: movement,
            sinceWake: sinceWake
        )
    }

    /// Median of the finite values in `[from, to]`, optionally only where the mask is true.
    /// NaN if none.
    private static func medianOf(_ values: [Float], from: Int, to: Int, mask: [Bool]? = nil) -> Float {
        let low = max(from, 0)
        let high = min(to, values.count - 1)
        if high < low { return .nan }
        var picked: [Float] = []
        for index in low...high {
            if values[index].isNaN { continue }
            if let mask, !mask[index] { continue }
            picked.append(values[index])
        }
        if picked.isEmpty { return .nan }
        picked.sort()
        if picked.count % 2 == 1 { return picked[picked.count / 2] }
        return (picked[picked.count / 2 - 1] + picked[picked.count / 2]) / 2
    }

    /// Population standard deviation over `[from, to]`, or NaN with fewer than
    /// four samples.
    private static func standardDeviationOf(_ values: [Float], from: Int, to: Int) -> Float {
        let low = max(from, 0)
        let high = min(to, values.count - 1)
        var count = 0
        var sum = 0.0
        for index in low...high where !values[index].isNaN {
            count += 1
            sum += Double(values[index])
        }
        if count < minVariabilitySamples { return .nan }
        let mean = sum / Double(count)
        var squares = 0.0
        for index in low...high where !values[index].isNaN {
            let delta = Double(values[index]) - mean
            squares += delta * delta
        }
        return Float(sqrt(squares / Double(count)))
    }
}

/// Estimates sleep from per-minute movement and heart rate, for watches that
/// leave staging to the vendor's servers (#4048). Sleep/wake follows
/// actigraphy practice (Cole-Kripke weights, Webster rescoring); stages follow
/// heart rate against its own slow baseline, its variability, and
/// time-of-night priors. Pure and deterministic: the same minutes always give
/// the same sessions. Port of Gadgetbridge's `SleepStageEstimator`, scoped to
/// per-file estimation (cross-file settling stays out of scope).
enum FitSleepStageEstimator {
    /// Cole-Kripke one-minute weights for t-4..t+2, scaled so the centre is 1.
    private static let coleKripkeWeights: [Float] = [0.29, 0.42, 0.23, 0.31, 1.00, 0.36, 0.25]
    private static let coleKripkeCenter = 4

    /// The session in `minutes` with the most sleep, the earliest on a tie, or
    /// nil when none qualifies.
    static func estimate(
        _ minutes: [FitRawSleepMinute],
        config: FitSleepEstimatorConfig = FitSleepEstimatorConfig()
    ) -> FitEstimatedSleepSession? {
        // `max` keeps the first maximum on a tie, and the sessions are in time
        // order, so the earliest night wins — as in Gadgetbridge's maxByOrNull.
        estimateAll(minutes, config: config).max { $0.sleepMinutes < $1.sleepMinutes }
    }

    /// Every session in `minutes`, in time order: each stretch between long
    /// breaks that holds real sleep.
    static func estimateAll(
        _ minutes: [FitRawSleepMinute],
        config: FitSleepEstimatorConfig = FitSleepEstimatorConfig()
    ) -> [FitEstimatedSleepSession] {
        guard let grid = FitSleepMinuteGrid.of(minutes) else { return [] }
        let labels = scoreSleepWake(grid: grid, config: config)
        return findBlocks(labels: labels, config: config).map { block in
            sessionOf(grid: grid, labels: labels, block: block, config: config)
        }
    }

    private static func sessionOf(
        grid: FitSleepMinuteGrid,
        labels: [Character],
        block: FitSleepBlock,
        config: FitSleepEstimatorConfig
    ) -> FitEstimatedSleepSession {
        let staged = classifyStages(grid: grid, labels: labels, onset: block.onset, end: block.end, config: config)
        let stages = staged.stages
        var spans: [FitEstimatedSleepStageSpan] = []
        var runStart = 0
        for index in 1...stages.count {
            if index == stages.count || stages[index] != stages[runStart] {
                spans.append(
                    FitEstimatedSleepStageSpan(
                        start: grid.timeAt(block.onset + runStart),
                        end: grid.timeAt(block.onset + index),
                        stage: stages[runStart]
                    )
                )
                runStart = index
            }
        }
        return FitEstimatedSleepSession(
            onset: grid.timeAt(block.onset),
            end: grid.timeAt(block.end),
            inProgress: grid.size - block.end < config.maxBreakMinutes,
            stages: spans,
            sleepMinutes: stages.filter { [.light, .deep, .rem].contains($0) }.count,
            awakeMinutes: stages.filter { $0 == .awake }.count,
            unknownMinutes: stages.filter { $0 == .unknown }.count,
            deepThreshold: staged.deepThreshold,
            remThreshold: staged.remThreshold
        )
    }

    /// Sleep (S), wake (W) or gap (G) per minute, after Webster rescoring.
    private static func scoreSleepWake(grid: FitSleepMinuteGrid, config: FitSleepEstimatorConfig) -> [Character] {
        let activity = grid.activity(config)
        var labels = [Character](repeating: FitSleepLabels.sleep, count: grid.size)
        for index in 0..<grid.size {
            switch grid.kinds[index] {
            case .unmeasurable:
                labels[index] = FitSleepLabels.gap
            case .awake:
                labels[index] = FitSleepLabels.wake
            case .raw:
                var weighted: Float = 0
                for offset in coleKripkeWeights.indices {
                    let at = index + offset - coleKripkeCenter
                    if (0..<grid.size).contains(at) {
                        weighted += coleKripkeWeights[offset] * activity[at]
                    }
                }
                labels[index] = weighted < config.sleepThreshold ? FitSleepLabels.sleep : FitSleepLabels.wake
            }
        }
        FitWebsterRescoring.apply(&labels)
        return labels
    }

    /// The breaks: runs of not sleeping (wake or gap mixed) at least maxBreak
    /// long, as `[start, end)`.
    private static func findBreaks(labels: [Character], config: FitSleepEstimatorConfig) -> [FitLabelSpan] {
        var breaks: [FitLabelSpan] = []
        var index = 0
        while index < labels.count {
            if labels[index] == FitSleepLabels.sleep {
                index += 1
                continue
            }
            let start = index
            while index < labels.count && labels[index] != FitSleepLabels.sleep { index += 1 }
            if index - start >= config.maxBreakMinutes {
                breaks.append(FitLabelSpan(start: start, end: index))
            }
        }
        return breaks
    }

    /// Candidate sleep blocks: spans between long breaks that hold a real night.
    private static func findBlocks(labels: [Character], config: FitSleepEstimatorConfig) -> [FitSleepBlock] {
        let breaks = findBreaks(labels: labels, config: config)
        var blocks: [FitSleepBlock] = []
        var spanStart = 0
        for breakSpan in breaks {
            if let block = blockOf(labels: labels, from: spanStart, to: breakSpan.start, config: config) {
                blocks.append(block)
            }
            spanStart = breakSpan.end
        }
        if let block = blockOf(labels: labels, from: spanStart, to: labels.count, config: config) {
            blocks.append(block)
        }
        return blocks
    }

    private static func blockOf(
        labels: [Character],
        from: Int,
        to: Int,
        config: FitSleepEstimatorConfig
    ) -> FitSleepBlock? {
        if to <= from { return nil }
        let runs = FitSleepLabels.runsOf(labels, from: from, to: to).filter { $0.label == FitSleepLabels.sleep }
        guard let onsetRun = runs.first(where: { $0.length >= config.onsetRunMinutes }) else { return nil }
        guard let endRun = runs.last(where: { $0.length >= config.endRunMinutes }) else { return nil }
        let onset = onsetRun.start
        let end = endRun.start + endRun.length
        if end - onset < config.minWindowMinutes { return nil }
        var sleepCount = 0
        for index in onset..<end where labels[index] == FitSleepLabels.sleep { sleepCount += 1 }
        if sleepCount < config.minSleepMinutes { return nil }
        return FitSleepBlock(onset: onset, end: end, sleepCount: sleepCount)
    }

    /// Stages for the window `[onset, end)`, with the thresholds the sanity
    /// loop settled on.
    private static func classifyStages(
        grid: FitSleepMinuteGrid,
        labels: [Character],
        onset: Int,
        end: Int,
        config: FitSleepEstimatorConfig
    ) -> FitStagedWindow {
        let length = end - onset
        let features = FitStageFeatures.of(grid: grid, labels: labels, onset: onset, end: end, config: config)
        var deepThreshold = config.deepThreshold
        var remThreshold = config.remThreshold
        var stages = decide(
            features: features,
            labels: labels,
            onset: onset,
            length: length,
            deepThreshold: deepThreshold,
            remThreshold: remThreshold,
            config: config
        )
        for _ in 0..<config.adaptMaxIterations {
            let sleeping = stages.filter { [.light, .deep, .rem].contains($0) }.count
            if sleeping == 0 { break }
            let deepShare = Float(stages.filter { $0 == .deep }.count) / Float(sleeping)
            let remShare = Float(stages.filter { $0 == .rem }.count) / Float(sleeping)
            var moved = false
            if deepShare < config.deepShareMin {
                deepThreshold -= config.adaptStep
                moved = true
            } else if deepShare > config.deepShareMax {
                deepThreshold += config.adaptStep
                moved = true
            }
            if remShare < config.remShareMin {
                remThreshold -= config.adaptStep
                moved = true
            } else if remShare > config.remShareMax {
                remThreshold += config.adaptStep
                moved = true
            }
            if !moved { break }
            stages = decide(
                features: features,
                labels: labels,
                onset: onset,
                length: length,
                deepThreshold: deepThreshold,
                remThreshold: remThreshold,
                config: config
            )
        }
        return FitStagedWindow(stages: stages, deepThreshold: deepThreshold, remThreshold: remThreshold)
    }

    private static func decide(
        features: FitStageFeatures,
        labels: [Character],
        onset: Int,
        length: Int,
        deepThreshold: Float,
        remThreshold: Float,
        config: FitSleepEstimatorConfig
    ) -> [FitEstimatedSleepStage] {
        var stages = [FitEstimatedSleepStage](repeating: .light, count: length)
        let variabilityScale = max(features.variabilityMedian, 1)
        for index in 0..<length {
            switch labels[onset + index] {
            case FitSleepLabels.gap:
                stages[index] = .unknown
                continue
            case FitSleepLabels.wake:
                stages[index] = .awake
                continue
            default:
                break
            }
            let position = Float(index) / Float(length)
            let deviation = features.deviation[index] / config.deviationScale
            let variability = (features.variability[index] - features.variabilityMedian) / variabilityScale
            let moving = features.movement[index] > 0
            var deep = -deviation - config.variabilityWeight * variability
                + (config.deepPriorStart + config.deepPriorSlope * position)
            if moving { deep -= config.deepMovementPenalty }
            var rem = deviation + config.variabilityWeight * variability
                + (config.remPriorStart + config.remPriorSlope * position)
            if moving { rem -= config.remMovementPenalty }
            if index < config.remLatencyMinutes { rem = -.infinity }
            if features.sinceWake[index] < config.postWakeLightMinutes { deep = -.infinity }
            if deep > deepThreshold && deep >= rem {
                stages[index] = .deep
            } else if rem > remThreshold {
                stages[index] = .rem
            } else {
                stages[index] = .light
            }
        }
        smooth(&stages, config: config)
        return stages
    }

    /// Short deep/REM runs become light; a light sliver between two runs of one
    /// stage joins them.
    private static func smooth(_ stages: inout [FitEstimatedSleepStage], config: FitSleepEstimatorConfig) {
        struct StageRun {
            let stage: FitEstimatedSleepStage
            let start: Int
            let length: Int
        }
        func stageRuns(_ stages: [FitEstimatedSleepStage]) -> [StageRun] {
            var runs: [StageRun] = []
            if stages.isEmpty { return runs }
            var start = 0
            for index in 1...stages.count {
                if index == stages.count || stages[index] != stages[start] {
                    runs.append(StageRun(stage: stages[start], start: start, length: index - start))
                    start = index
                }
            }
            return runs
        }
        for run in stageRuns(stages) {
            if (run.stage == .deep || run.stage == .rem) && run.length < config.minSegmentMinutes {
                for index in run.start..<(run.start + run.length) {
                    stages[index] = .light
                }
            }
        }
        let runs = stageRuns(stages)
        for (position, run) in runs.enumerated() {
            if run.stage != .light || run.length > config.bridgeMinutes { continue }
            guard position > 0, position + 1 < runs.count else { continue }
            let before = runs[position - 1]
            let after = runs[position + 1]
            if before.stage == after.stage && (before.stage == .deep || before.stage == .rem) {
                for index in run.start..<(run.start + run.length) {
                    stages[index] = before.stage
                }
            }
        }
    }
}
