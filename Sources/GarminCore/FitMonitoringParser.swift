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

public final class FitMonitoringParser {
    public private(set) var samples: [FitMonitoringSample] = []
    public private(set) var restingHeartRates: [FitRestingHeartRateSample] = []
    public private(set) var restingMetabolicRates: [FitRestingMetabolicRateSample] = []

    private var lastMonitoringTimestamp: Date?

    public init() {}

    public func parse(_ data: [UInt8]) throws {
        let decoder = Decoder(stream: InputStream(data: Data(data)))
        let broadcaster = MesgBroadcaster()
        decoder.addMesgListener(broadcaster)
        broadcaster.addListener(self as MonitoringMesgListener)
        broadcaster.addListener(self as MonitoringHrDataMesgListener)
        broadcaster.addListener(self as MonitoringInfoMesgListener)
        try decoder.read()
    }

    private func resolvedDate(mesg: MonitoringMesg) -> Date? {
        if let timestamp = mesg.getTimestamp() {
            let date = timestamp.date
            lastMonitoringTimestamp = date
            return date
        }

        if let timestamp16 = mesg.getTimestamp16(), let last = lastMonitoringTimestamp {
            let reference = GarminTimeUtils.dateToGarminTimestamp(last)
            var timeDiff = Int(timestamp16) - Int(reference & 0xFFFF)
            if timeDiff < -32_768 {
                timeDiff += 65_536
            } else if timeDiff > 32_768 {
                timeDiff -= 65_536
            }
            let date = last.addingTimeInterval(TimeInterval(timeDiff))
            lastMonitoringTimestamp = date
            return date
        }

        if let last = lastMonitoringTimestamp {
            return last
        }
        return nil
    }

    private func handleMonitoring(_ mesg: MonitoringMesg) {
        let steps = (try? mesg.getSteps()) ?? nil
        samples.append(FitMonitoringSample(
            date: resolvedDate(mesg: mesg),
            heartRate: mesg.getHeartRate(),
            calories: mesg.getCalories(),
            steps: steps,
            distance: mesg.getDistance(),
            cycles: mesg.getCycles(),
            activeTime: mesg.getActiveTime(),
            ascent: mesg.getAscent(),
            descent: mesg.getDescent(),
            moderateActivityMinutes: mesg.getModerateActivityMinutes(),
            vigorousActivityMinutes: mesg.getVigorousActivityMinutes()
        ))
    }

    private func handleRestingHeartRate(_ mesg: MonitoringHrDataMesg) {
        let restingHeartRate = mesg.getRestingHeartRate()
        let currentDayRestingHeartRate = mesg.getCurrentDayRestingHeartRate()
        guard restingHeartRate != nil || currentDayRestingHeartRate != nil else {
            return
        }
        restingHeartRates.append(FitRestingHeartRateSample(
            date: mesg.getTimestamp()?.date,
            restingHeartRate: restingHeartRate,
            currentDayRestingHeartRate: currentDayRestingHeartRate
        ))
    }

    private func handleMonitoringInfo(_ mesg: MonitoringInfoMesg) {
        guard let restingMetabolicRate = mesg.getRestingMetabolicRate() else {
            return
        }
        restingMetabolicRates.append(FitRestingMetabolicRateSample(
            date: mesg.getTimestamp()?.date,
            restingMetabolicRate: restingMetabolicRate
        ))
    }
}

extension FitMonitoringParser: MonitoringMesgListener {
    public func onMesg(_ mesg: MonitoringMesg) {
        handleMonitoring(mesg)
    }
}

extension FitMonitoringParser: MonitoringHrDataMesgListener {
    public func onMesg(_ mesg: MonitoringHrDataMesg) {
        handleRestingHeartRate(mesg)
    }
}

extension FitMonitoringParser: MonitoringInfoMesgListener {
    public func onMesg(_ mesg: MonitoringInfoMesg) {
        handleMonitoringInfo(mesg)
    }
}
