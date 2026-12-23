import Testing
@testable import Domain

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

        useCase.execute(.persistFailed(fileType: .monitor))

        // FLAG-9 / AC-17: the persist-section failure surfaces as a
        // transient, non-latching alert.
        #expect(await waitUntil { collector.count == 1 })
        #expect(collector.values == [.persistFailed(fileType: .monitor)])
        #expect(repository.presentAlertTransientAlertVoidCallsCount == 1)
    }
}
