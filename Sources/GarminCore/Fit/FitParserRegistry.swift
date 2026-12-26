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

public enum FitParserRegistry {
    /// Parses a downloaded FIT file with the typed parser registered for its
    /// file type. Returns nil when the file type has no typed parser; the
    /// caller then marks the item synced and discards the bytes. The bytes
    /// are first run through ``FitCompressedTimestampExpander``, so files
    /// with compressed-timestamp records decode instead of aborting.
    public static func parse(_ data: [UInt8], fileType: GarminFileType) throws -> FitParseResult? {
        let expanded = FitCompressedTimestampExpander.expand(data)
        switch fileType {
        case .activity:
            let parser = FitActivityParser()
            try parser.parse(expanded)
            return .activity(parser.data)
        case .monitor, .monitorA, .monitorDaily, .metrics, .device58, .summary, .totals:
            let parser = FitMonitoringParser()
            try parser.parse(expanded)
            return .monitoring(parser.data)
        case .sleep, .slpDisr:
            let parser = FitSleepParser()
            try parser.parse(expanded)
            return .sleep(parser.data)
        case .hrvStatus:
            let parser = FitHrvParser()
            try parser.parse(expanded)
            return .hrv(parser.data)
        case .weight, .bloodPressure:
            let parser = FitVitalsParser()
            try parser.parse(expanded)
            return .vitals(parser.data)
        case .goals:
            let parser = FitGoalsParser()
            try parser.parse(expanded)
            return .goals(parser.data)
        case .settings:
            let parser = FitSettingsParser()
            try parser.parse(expanded)
            return .settings(parser.data)
        default:
            return nil
        }
    }
}
