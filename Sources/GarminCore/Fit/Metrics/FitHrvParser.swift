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

public final class FitHrvParser {
    public private(set) var summaries: [FitHrvSummary] = []
    public private(set) var hrvSamples: [FitHrvSample] = []

    public var data: FitHrvData {
        FitHrvData(summaries: summaries, hrvSamples: hrvSamples)
    }

    public init() {}

    public func parse(_ data: [UInt8]) throws {
        let decoder = Decoder(stream: InputStream(data: Data(data)))
        let broadcaster = MesgBroadcaster()
        decoder.addMesgListener(broadcaster)
        broadcaster.addListener(self as HrvStatusSummaryMesgListener)
        broadcaster.addListener(self as HrvValueMesgListener)
        broadcaster.addListener(self as BeatIntervalsMesgListener)
        try decoder.read()
    }

    private func handleSummary(_ mesg: HrvStatusSummaryMesg) {
        summaries.append(FitHrvSummary(
            date: mesg.getTimestamp()?.date,
            weeklyAverage: mesg.getWeeklyAverage(),
            lastNightAverage: mesg.getLastNightAverage(),
            baselineLowUpper: mesg.getBaselineLowUpper(),
            baselineBalancedLower: mesg.getBaselineBalancedLower(),
            baselineBalancedUpper: mesg.getBaselineBalancedUpper()
        ))
    }

    private func handleHrvValue(_ mesg: HrvValueMesg) {
        hrvSamples.append(FitHrvSample(timestamp: mesg.getTimestamp()?.date, value: mesg.getValue()))
    }

    private func handleBeatIntervals(_ mesg: BeatIntervalsMesg) {
        let timestamp = mesg.getTimestamp()?.date
        for index in 0..<Int(mesg.getNumTime()) {
            guard let interval = mesg.getTime(index: index) else { continue }
            hrvSamples.append(FitHrvSample(timestamp: timestamp, value: Double(interval)))
        }
    }
}

extension FitHrvParser: HrvStatusSummaryMesgListener {
    public func onMesg(_ mesg: HrvStatusSummaryMesg) {
        handleSummary(mesg)
    }
}

extension FitHrvParser: HrvValueMesgListener {
    public func onMesg(_ mesg: HrvValueMesg) {
        handleHrvValue(mesg)
    }
}

extension FitHrvParser: BeatIntervalsMesgListener {
    public func onMesg(_ mesg: BeatIntervalsMesg) {
        handleBeatIntervals(mesg)
    }
}
