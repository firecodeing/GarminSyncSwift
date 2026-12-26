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

public struct FitSleepData: Equatable, Sendable {
    public let session: FitSleepSession?
    public let assessments: [FitSleepAssessment]
    public let naps: [FitNap]
    public let disruptions: [FitSleepDisruption]
    /// The raw minute stream of a watch that does not stage sleep (#4048).
    public let rawMinutes: [FitRawSleepMinute]
    /// Nights estimated from the raw minute stream; never watch-reported
    /// `FitSleepSession` values.
    public let estimatedSessions: [FitEstimatedSleepSession]
    public let restlessMoments: [FitSleepRestlessMomentsSample]

    public init(
        session: FitSleepSession?,
        assessments: [FitSleepAssessment],
        naps: [FitNap],
        disruptions: [FitSleepDisruption],
        rawMinutes: [FitRawSleepMinute] = [],
        estimatedSessions: [FitEstimatedSleepSession] = [],
        restlessMoments: [FitSleepRestlessMomentsSample] = []
    ) {
        self.session = session
        self.assessments = assessments
        self.naps = naps
        self.disruptions = disruptions
        self.rawMinutes = rawMinutes
        self.estimatedSessions = estimatedSessions
        self.restlessMoments = restlessMoments
    }
}
