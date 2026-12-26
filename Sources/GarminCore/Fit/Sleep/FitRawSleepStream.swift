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

import FITSwiftSDK
import Foundation
import GarminEntities

/// The minute stream of a sleep file from a watch that does not stage sleep
/// (#4048). Port of Gadgetbridge's `RawSleepStream`.
///
/// After the sleep data info, every raw row and every awake or unmeasurable
/// sleep level row takes the next slot, one sample length apart. Raw rows
/// carry no timestamp of their own, so their order in the file is what
/// places them.
final class FitRawSleepStream {
    private static let defaultSampleSeconds: TimeInterval = 60
    private static let maxSampleSeconds = 3_600

    private var startDate: Date?
    private var stepSeconds: TimeInterval = 60
    private var slot = 0
    private var collectedMinutes: [FitRawSleepMinute] = []

    /// Raw rows seen, including any before the sleep data info.
    private(set) var rawCount = 0

    /// The stream start and step from a `sleep_data_info` message. A message
    /// without a resolvable timestamp is ignored; a second info message
    /// resets the stream again. The step is the sample length when it is
    /// within 1...3600 seconds, else the 60 s default.
    func onInfo(timestamp: Date?, sampleLength: Int?) {
        guard let timestamp else { return }
        startDate = timestamp
        if let sampleLength, (1...Self.maxSampleSeconds).contains(sampleLength) {
            stepSeconds = TimeInterval(sampleLength)
        } else {
            stepSeconds = Self.defaultSampleSeconds
        }
        slot = 0
    }

    /// One `sleep_data_raw` row. The row always counts toward the raw count;
    /// before any info message it produces no minute and no slot advance.
    func onRaw(heartRate: Float?, movement: Float?) {
        rawCount += 1
        guard let startDate else { return }
        collectedMinutes.append(
            FitRawSleepMinute(
                time: slotTime(start: startDate),
                kind: .raw,
                movement: movement ?? 0,
                heartRate: heartRate
            )
        )
        slot += 1
    }

    /// A malformed `sleep_data_raw` row (byte count != 20): counts toward the
    /// raw count but yields no minute and no slot advance.
    func onMalformedRaw() {
        rawCount += 1
    }

    /// One `sleep_level` message. After an info message every level message
    /// advances the slot; awake and unmeasurable levels additionally append
    /// a minute at their own timestamp (or the slot time when absent).
    func onLevel(timestamp: Date?, level: SleepLevel) {
        guard let startDate else { return }
        let kind: FitRawSleepKind?
        switch level {
        case .awake: kind = .awake
        case .unmeasurable: kind = .unmeasurable
        default: kind = nil
        }
        if let kind {
            let time = timestamp ?? slotTime(start: startDate)
            collectedMinutes.append(FitRawSleepMinute(time: time, kind: kind))
        }
        slot += 1
    }

    func minutes() -> [FitRawSleepMinute] {
        collectedMinutes
    }

    private func slotTime(start: Date) -> Date {
        start.addingTimeInterval(TimeInterval(slot) * stepSeconds)
    }
}
