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

public final class FitVitalsParser {
    public private(set) var weights: [FitWeightSample] = []
    public private(set) var bloodPressures: [FitBloodPressureSample] = []

    public var data: FitVitalsData {
        FitVitalsData(weights: weights, bloodPressures: bloodPressures)
    }

    public init() {}

    public func parse(_ data: [UInt8]) throws {
        let decoder = Decoder(stream: InputStream(data: Data(data)))
        let broadcaster = MesgBroadcaster()
        decoder.addMesgListener(broadcaster)
        broadcaster.addListener(self as WeightScaleMesgListener)
        broadcaster.addListener(self as BloodPressureMesgListener)
        try decoder.read()
    }

    private func handleWeight(_ mesg: WeightScaleMesg) {
        weights.append(FitWeightSample(
            date: mesg.getTimestamp()?.date,
            weight: mesg.getWeight(),
            percentFat: mesg.getPercentFat(),
            bmi: mesg.getBmi(),
            muscleMass: mesg.getMuscleMass(),
            boneMass: mesg.getBoneMass()
        ))
    }

    private func handleBloodPressure(_ mesg: BloodPressureMesg) {
        bloodPressures.append(FitBloodPressureSample(
            date: mesg.getTimestamp()?.date,
            systolic: mesg.getSystolicPressure(),
            diastolic: mesg.getDiastolicPressure(),
            meanArterialPressure: mesg.getMeanArterialPressure(),
            heartRate: mesg.getHeartRate()
        ))
    }
}

extension FitVitalsParser: WeightScaleMesgListener {
    public func onMesg(_ mesg: WeightScaleMesg) {
        handleWeight(mesg)
    }
}

extension FitVitalsParser: BloodPressureMesgListener {
    public func onMesg(_ mesg: BloodPressureMesg) {
        handleBloodPressure(mesg)
    }
}
