import Testing
@testable import GarminSyncIos

struct PresentTransientAlertUseCaseTests {
    @Test
    func executePresentsAlertThroughRepository() async {
        let repository = TransientAlertRepositoryMock()
        let source = TestStreamSource<TransientAlert>()
        repository.underlyingAlerts = source.stream
        repository.presentAlertTransientAlertVoidClosure = { source.yield($0) }
        let useCase = PresentTransientAlertUseCase(repository: repository)

        let collector = StreamCollector<TransientAlert>()
        _ = startCollecting(repository.alerts, into: collector)
        #expect(await source.waitForSubscription())

        useCase.execute(title: "Sync Error", message: "Could not save Monitor")

        // FLAG-9 / AC-17: the persist-section failure surfaces as a
        // transient, non-latching alert.
        #expect(await waitUntil { collector.count == 1 })
        #expect(
            collector.values
                == [TransientAlert(title: "Sync Error", message: "Could not save Monitor")]
        )
        #expect(repository.presentAlertTransientAlertVoidCallsCount == 1)
    }
}
