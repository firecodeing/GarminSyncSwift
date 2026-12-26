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

public struct FitMonitoringData: Equatable, Sendable {
    public let samples: [FitMonitoringSample]
    public let restingHeartRates: [FitRestingHeartRateSample]
    public let restingMetabolicRates: [FitRestingMetabolicRateSample]
    public let stresses: [FitStressSample]
    public let bodyBatterySamples: [FitBodyBatterySample]
    public let spo2Samples: [FitSpo2Sample]
    public let respirationRateSamples: [FitRespirationRateSample]
    public let hrvSamples: [FitHrvSample]
    public let batterySamples: [FitBatterySample]
    public let vo2MaxSamples: [FitVo2MaxSample]
    public let hillScores: [FitHillScoreSample]
    public let trainingReadinessSamples: [FitTrainingReadinessSample]
    public let recoveryTimeSamples: [FitRecoveryTimeSample]
    public let enduranceScoreSamples: [FitEnduranceScoreSample]
    public let functionalMetricsSamples: [FitFunctionalMetricsSample]
    public let trainingStatusSamples: [FitTrainingStatusSample]
    public let diveReadinessSamples: [FitDiveReadinessSample]
    public let heartRateSamples: [FitHeartRateSample]

    public init(
        samples: [FitMonitoringSample],
        restingHeartRates: [FitRestingHeartRateSample],
        restingMetabolicRates: [FitRestingMetabolicRateSample],
        stresses: [FitStressSample],
        bodyBatterySamples: [FitBodyBatterySample],
        spo2Samples: [FitSpo2Sample],
        respirationRateSamples: [FitRespirationRateSample],
        hrvSamples: [FitHrvSample],
        batterySamples: [FitBatterySample],
        vo2MaxSamples: [FitVo2MaxSample] = [],
        hillScores: [FitHillScoreSample] = [],
        trainingReadinessSamples: [FitTrainingReadinessSample] = [],
        recoveryTimeSamples: [FitRecoveryTimeSample] = [],
        enduranceScoreSamples: [FitEnduranceScoreSample] = [],
        functionalMetricsSamples: [FitFunctionalMetricsSample] = [],
        trainingStatusSamples: [FitTrainingStatusSample] = [],
        diveReadinessSamples: [FitDiveReadinessSample] = [],
        heartRateSamples: [FitHeartRateSample] = []
    ) {
        self.samples = samples
        self.restingHeartRates = restingHeartRates
        self.restingMetabolicRates = restingMetabolicRates
        self.stresses = stresses
        self.bodyBatterySamples = bodyBatterySamples
        self.spo2Samples = spo2Samples
        self.respirationRateSamples = respirationRateSamples
        self.hrvSamples = hrvSamples
        self.batterySamples = batterySamples
        self.vo2MaxSamples = vo2MaxSamples
        self.hillScores = hillScores
        self.trainingReadinessSamples = trainingReadinessSamples
        self.recoveryTimeSamples = recoveryTimeSamples
        self.enduranceScoreSamples = enduranceScoreSamples
        self.functionalMetricsSamples = functionalMetricsSamples
        self.trainingStatusSamples = trainingStatusSamples
        self.diveReadinessSamples = diveReadinessSamples
        self.heartRateSamples = heartRateSamples
    }
}
