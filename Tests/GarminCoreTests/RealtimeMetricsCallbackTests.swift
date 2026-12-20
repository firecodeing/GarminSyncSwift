/*  Copyright (C) 2024-2026 José Rebelo, Thomas Kuehne
 Swift test port for garmin_sync_ios, vectors from Gadgetbridge (GNU
 Affero General Public License version 3). */

import Testing
@testable import GarminCore

@Suite("Realtime metrics callbacks")
struct RealtimeMetricsCallbackTests {
    @Test
    func heartRateParsesValidPayload() {
        let callback = RealtimeHeartRateCallback()
        var samples: [RealtimeHeartRateSample] = []
        callback.onSample = { samples.append($0) }

        callback.onMessage([0x00, 72, 60])

        #expect(samples == [RealtimeHeartRateSample(heartRate: 72, restingHeartRate: 60)])
    }

    @Test
    func heartRateZeroProducesNoSample() {
        let callback = RealtimeHeartRateCallback()
        var samples: [RealtimeHeartRateSample] = []
        callback.onSample = { samples.append($0) }

        callback.onMessage([0x00, 0, 60])

        #expect(samples.isEmpty)
    }

    @Test
    func heartRateTruncatedPayloadProducesNoSample() {
        let callback = RealtimeHeartRateCallback()
        var samples: [RealtimeHeartRateSample] = []
        callback.onSample = { samples.append($0) }

        callback.onMessage([0x00, 72])
        callback.onMessage([])

        #expect(samples.isEmpty)
    }

    @Test
    func stepsParsesValidPayload() {
        let callback = RealtimeStepsCallback()
        var samples: [RealtimeStepsSample] = []
        callback.onSample = { samples.append($0) }

        // steps = 1234 (0x000004D2), daily goal = 10000 (0x00002710)
        callback.onMessage([0xD2, 0x04, 0x00, 0x00, 0x10, 0x27, 0x00, 0x00])

        #expect(samples == [RealtimeStepsSample(steps: 1234, dailyGoal: 10000)])
    }

    @Test
    func stepsTruncatedPayloadProducesNoSample() {
        let callback = RealtimeStepsCallback()
        var samples: [RealtimeStepsSample] = []
        callback.onSample = { samples.append($0) }

        callback.onMessage([0xD2, 0x04, 0x00, 0x00])

        #expect(samples.isEmpty)
    }

    @Test
    func caloriesParsesValidPayload() {
        let callback = RealtimeCaloriesCallback()
        var samples: [RealtimeCaloriesSample] = []
        callback.onSample = { samples.append($0) }

        // total = 500 (0x000001F4), active = 250 (0x000000FA)
        callback.onMessage([0xF4, 0x01, 0x00, 0x00, 0xFA, 0x00, 0x00, 0x00])

        #expect(samples == [RealtimeCaloriesSample(totalCalories: 500, activeCalories: 250)])
    }

    @Test
    func caloriesTruncatedPayloadProducesNoSample() {
        let callback = RealtimeCaloriesCallback()
        var samples: [RealtimeCaloriesSample] = []
        callback.onSample = { samples.append($0) }

        callback.onMessage([0xF4, 0x01, 0x00])

        #expect(samples.isEmpty)
    }

    @Test
    func floorsParsesValidPayload() {
        let callback = RealtimeFloorsCallback()
        var samples: [RealtimeFloorsSample] = []
        callback.onSample = { samples.append($0) }

        // ascended = 12, descended = 3, ascend target = 20
        callback.onMessage([0x0C, 0x00, 0x03, 0x00, 0x14, 0x00])

        #expect(samples == [RealtimeFloorsSample(ascended: 12, descended: 3, ascendTarget: 20)])
    }

    @Test
    func floorsTruncatedPayloadProducesNoSample() {
        let callback = RealtimeFloorsCallback()
        var samples: [RealtimeFloorsSample] = []
        callback.onSample = { samples.append($0) }

        callback.onMessage([0x0C, 0x00, 0x03, 0x00])

        #expect(samples.isEmpty)
    }

    @Test
    func bodyBatteryParsesPercentage() {
        let callback = RealtimeBodyBatteryCallback()
        var samples: [RealtimeBodyBatterySample] = []
        callback.onSample = { samples.append($0) }

        callback.onMessage([85])

        #expect(samples == [RealtimeBodyBatterySample(level: 85)])
    }

    @Test
    func bodyBatteryUnknownMarkerMapsToNil() {
        let callback = RealtimeBodyBatteryCallback()
        var samples: [RealtimeBodyBatterySample] = []
        callback.onSample = { samples.append($0) }

        callback.onMessage([0x7F])

        #expect(samples == [RealtimeBodyBatterySample(level: nil)])
    }

    @Test
    func bodyBatteryEmptyPayloadProducesNoSample() {
        let callback = RealtimeBodyBatteryCallback()
        var samples: [RealtimeBodyBatterySample] = []
        callback.onSample = { samples.append($0) }

        callback.onMessage([])

        #expect(samples.isEmpty)
    }
}
