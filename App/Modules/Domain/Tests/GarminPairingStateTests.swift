import Foundation
import Testing
@testable import Domain

/// Pure tests of the stepped pairing state model: the step/phase coverage
/// and the repository helper transitions, without any BLE involved.
struct GarminPairingStateTests {
    @Test
    func defaultStateIsIdleWithoutSteps() {
        let state = GarminPairingState()
        #expect(state.phase == .idle)
        #expect(state.steps.isEmpty)
    }

    @Test
    func modelRepresentsAllGarminStepsAndStatuses() {
        // R1: the Garmin-only steps bond/connect/initialize (no associate)
        // and all five statuses must be representable.
        let steps: Set<GarminPairingStep> = [.bond, .connect, .initialize]
        #expect(steps.count == 3)
        let statuses: Set<GarminPairingStepStatus> = [.pending, .active, .done, .skipped, .failed]
        #expect(statuses.count == 5)
    }

    @Test
    func modelRepresentsAllSixPhases() {
        // R1: idle/askBond/connecting/initializing/initialized/failed.
        let phases: Set<GarminPairingPhase> = [
            .idle, .askBond, .connecting, .initializing, .initialized, .failed(message: nil),
        ]
        #expect(phases.count == 6)
    }

    @Test
    func withStepUpdatesOnlyTheNamedStep() {
        let state = GarminPairingState()
            .withStep(.bond, status: .active)
            .withStep(.connect, status: .pending)
            .withStep(.connect, status: .active)

        #expect(state.steps[.bond] == .active)
        #expect(state.steps[.connect] == .active)
        #expect(state.steps[.initialize] == nil)
    }

    @Test
    func failActiveStepsFailsOnlyActiveSteps() {
        // The GFDI-ready wait failure: Initialize and Bond (while active)
        // fail; a done Connect step and a skipped Bond step are untouched.
        let explicit = GarminPairingState()
            .withStep(.bond, status: .active)
            .withStep(.connect, status: .done)
            .withStep(.initialize, status: .active)
        let failed = explicit.failActiveSteps()
        #expect(failed.steps[.bond] == .failed)
        #expect(failed.steps[.connect] == .done)
        #expect(failed.steps[.initialize] == .failed)

        let direct = GarminPairingState()
            .withStep(.bond, status: .skipped)
            .withStep(.connect, status: .done)
            .withStep(.initialize, status: .active)
        let directFailed = direct.failActiveSteps()
        #expect(directFailed.steps[.bond] == .skipped)
        #expect(directFailed.steps[.initialize] == .failed)
    }

    @Test
    func showsPairingUIActiveOnlyDuringAskBondConnectingInitializing() {
        #expect(GarminPairingPhase.askBond.showsPairingUI)
        #expect(GarminPairingPhase.connecting.showsPairingUI)
        #expect(GarminPairingPhase.initializing.showsPairingUI)
        #expect(!GarminPairingPhase.idle.showsPairingUI)
        #expect(!GarminPairingPhase.initialized.showsPairingUI)
        #expect(!GarminPairingPhase.failed(message: nil).showsPairingUI)
    }

    @Test
    func allowsNewFlowOnlyFromIdleOrRetainedFailure() {
        #expect(GarminPairingPhase.idle.allowsNewFlow)
        #expect(GarminPairingPhase.failed(message: nil).allowsNewFlow)
        #expect(!GarminPairingPhase.askBond.allowsNewFlow)
        #expect(!GarminPairingPhase.connecting.allowsNewFlow)
        #expect(!GarminPairingPhase.initializing.allowsNewFlow)
        #expect(!GarminPairingPhase.initialized.allowsNewFlow)
    }
}
