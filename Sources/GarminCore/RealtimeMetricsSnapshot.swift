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

/// The latest value received per realtime metric. Every field is optional:
/// a metric only appears once its service has delivered a sample.
public struct RealtimeMetricsSnapshot: Equatable, Sendable {
    public var heartRate: RealtimeHeartRateSample?
    public var steps: RealtimeStepsSample?
    public var calories: RealtimeCaloriesSample?
    public var floors: RealtimeFloorsSample?
    public var bodyBattery: RealtimeBodyBatterySample?

    public init(
        heartRate: RealtimeHeartRateSample? = nil,
        steps: RealtimeStepsSample? = nil,
        calories: RealtimeCaloriesSample? = nil,
        floors: RealtimeFloorsSample? = nil,
        bodyBattery: RealtimeBodyBatterySample? = nil
    ) {
        self.heartRate = heartRate
        self.steps = steps
        self.calories = calories
        self.floors = floors
        self.bodyBattery = bodyBattery
    }
}
