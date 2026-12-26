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

/// A stage the sleep estimator assigns to a minute. `unknown` is a
/// not-worn gap inside the night. Port of Gadgetbridge's `EstimatedStage`.
public enum FitEstimatedSleepStage: Sendable {
    case awake
    case light
    case deep
    case rem
    case unknown
}

/// `[start, end)` spent at a stage. Port of Gadgetbridge's
/// `EstimatedStageSpan`.
public struct FitEstimatedSleepStageSpan: Equatable, Sendable {
    public let start: Date
    public let end: Date
    public let stage: FitEstimatedSleepStage

    public init(start: Date, end: Date, stage: FitEstimatedSleepStage) {
        self.start = start
        self.end = end
        self.stage = stage
    }
}

/// One estimated night of a watch that does not stage sleep (#4048).
/// `onset` is sleep onset, not bed time. Port of Gadgetbridge's
/// `EstimatedSleepSession`; estimated nights are never represented as a
/// watch-reported `FitSleepSession`.
public struct FitEstimatedSleepSession: Equatable, Sendable {
    public let onset: Date
    public let end: Date
    /// True until 45 minutes of not sleeping have been seen after `end`.
    public let inProgress: Bool
    public let stages: [FitEstimatedSleepStageSpan]
    public let sleepMinutes: Int
    public let awakeMinutes: Int
    public let unknownMinutes: Int
    /// The deep and REM score thresholds after the sanity loop; 0.6 when
    /// it never fired.
    public let deepThreshold: Float
    public let remThreshold: Float

    public init(
        onset: Date,
        end: Date,
        inProgress: Bool,
        stages: [FitEstimatedSleepStageSpan],
        sleepMinutes: Int,
        awakeMinutes: Int,
        unknownMinutes: Int,
        deepThreshold: Float,
        remThreshold: Float
    ) {
        self.onset = onset
        self.end = end
        self.inProgress = inProgress
        self.stages = stages
        self.sleepMinutes = sleepMinutes
        self.awakeMinutes = awakeMinutes
        self.unknownMinutes = unknownMinutes
        self.deepThreshold = deepThreshold
        self.remThreshold = remThreshold
    }
}
