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

#if canImport(SwiftData)
import Foundation
import SwiftData

/// Namespace for the schema version 1 model definitions. The nested classes
/// mirror the models as they existed before the FIT parsing feature so that
/// stores created by earlier app versions can be matched and migrated.
/// SwiftData derives the entity name from the class name, so the nested
/// classes intentionally reuse the original model names.
@available(iOS 17, macOS 14, *)
enum PersistenceSchemaV1Models {
    @available(iOS 17, macOS 14, *)
    @Model
    final class Device {
        @Attribute(.unique)
        var deviceId: String
        var name: String
        var productName: String?
        var firmwareVersion: String?
        var lastSyncDate: Date?
        var batteryLevel: Int?

        init(
            deviceId: String,
            name: String,
            productName: String? = nil,
            firmwareVersion: String? = nil,
            lastSyncDate: Date? = nil,
            batteryLevel: Int? = nil
        ) {
            self.deviceId = deviceId
            self.name = name
            self.productName = productName
            self.firmwareVersion = firmwareVersion
            self.lastSyncDate = lastSyncDate
            self.batteryLevel = batteryLevel
        }
    }

    @available(iOS 17, macOS 14, *)
    @Model
    final class ActivitySample {
        var timestamp: Date
        var heartRate: Int?
        var calories: Double?
        var steps: Int?
        var distance: Double?
        var activeTime: Double?
        @Relationship
        var device: Device?

        init(
            timestamp: Date,
            heartRate: Int? = nil,
            calories: Double? = nil,
            steps: Int? = nil,
            distance: Double? = nil,
            activeTime: Double? = nil,
            device: Device? = nil
        ) {
            self.timestamp = timestamp
            self.heartRate = heartRate
            self.calories = calories
            self.steps = steps
            self.distance = distance
            self.activeTime = activeTime
            self.device = device
        }
    }

    @available(iOS 17, macOS 14, *)
    @Model
    final class Workout {
        var title: String
        var sport: String?
        var startDate: Date
        var endDate: Date?
        @Relationship
        var device: Device?

        init(
            title: String,
            startDate: Date,
            sport: String? = nil,
            endDate: Date? = nil,
            device: Device? = nil
        ) {
            self.title = title
            self.startDate = startDate
            self.sport = sport
            self.endDate = endDate
            self.device = device
        }
    }

    @available(iOS 17, macOS 14, *)
    @Model
    final class SleepSession {
        var startDate: Date
        var endDate: Date?
        var deepDuration: TimeInterval
        var lightDuration: TimeInterval
        var remDuration: TimeInterval
        var awakeDuration: TimeInterval
        @Relationship
        var device: Device?

        init(
            startDate: Date,
            endDate: Date? = nil,
            deepDuration: TimeInterval = 0,
            lightDuration: TimeInterval = 0,
            remDuration: TimeInterval = 0,
            awakeDuration: TimeInterval = 0,
            device: Device? = nil
        ) {
            self.startDate = startDate
            self.endDate = endDate
            self.deepDuration = deepDuration
            self.lightDuration = lightDuration
            self.remDuration = remDuration
            self.awakeDuration = awakeDuration
            self.device = device
        }
    }

    @available(iOS 17, macOS 14, *)
    @Model
    final class PaiScore {
        @Attribute(.unique)
        var date: Date
        var value: Double
        @Relationship
        var device: Device?

        init(date: Date, value: Double, device: Device? = nil) {
            self.date = date
            self.value = value
            self.device = device
        }
    }
}
#endif
