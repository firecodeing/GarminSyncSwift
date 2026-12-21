import SwiftUI
import Testing
@testable import GarminSyncIos

struct ActivityRingsViewTests {
    @Test
    func progressIsZeroWhenValueIsNil() {
        let ring = ActivityRingsView.Ring(
            label: "Move",
            value: nil,
            goal: 350,
            unit: "KCAL",
            color: .red
        )
        #expect(ring.progress == 0)
    }

    @Test
    func progressIsZeroWhenGoalIsZero() {
        let ring = ActivityRingsView.Ring(
            label: "Move",
            value: 100,
            goal: 0,
            unit: "KCAL",
            color: .red
        )
        #expect(ring.progress == 0)
    }

    @Test
    func progressIsZeroWhenGoalIsNegative() {
        let ring = ActivityRingsView.Ring(
            label: "Move",
            value: 100,
            goal: -50,
            unit: "KCAL",
            color: .red
        )
        #expect(ring.progress == 0)
    }

    @Test
    func progressIsZeroWhenValueIsNegative() {
        let ring = ActivityRingsView.Ring(
            label: "Move",
            value: -10,
            goal: 350,
            unit: "KCAL",
            color: .red
        )
        #expect(ring.progress == 0)
    }

    @Test
    func progressIsZeroWhenValueIsZero() {
        let ring = ActivityRingsView.Ring(
            label: "Move",
            value: 0,
            goal: 350,
            unit: "KCAL",
            color: .red
        )
        #expect(ring.progress == 0)
    }

    @Test
    func progressIsOneWhenValueEqualsGoal() {
        let ring = ActivityRingsView.Ring(
            label: "Move",
            value: 350,
            goal: 350,
            unit: "KCAL",
            color: .red
        )
        #expect(ring.progress == 1)
    }

    @Test
    func progressIsClampedToOneWhenValueExceedsGoal() {
        let ring = ActivityRingsView.Ring(
            label: "Move",
            value: 500,
            goal: 350,
            unit: "KCAL",
            color: .red
        )
        #expect(ring.progress == 1)
    }

    @Test
    func progressIsValueDividedByGoalForNormalCase() {
        let ring = ActivityRingsView.Ring(
            label: "Move",
            value: 175,
            goal: 350,
            unit: "KCAL",
            color: .red
        )
        #expect(ring.progress == 0.5)
    }

    @Test
    func progressHandlesFractionalValues() {
        let ring = ActivityRingsView.Ring(
            label: "Exercise",
            value: 15.5,
            goal: 30,
            unit: "MIN",
            color: .green
        )
        #expect(abs(ring.progress - 15.5 / 30) < 0.0001)
    }
}
