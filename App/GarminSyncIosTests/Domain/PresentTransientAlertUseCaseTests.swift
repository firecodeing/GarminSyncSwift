import Combine
import Foundation
import Testing
@testable import GarminSyncIos

@MainActor
struct PresentTransientAlertUseCaseTests {
    @Test
    func executePresentsAlertThroughRepository() {
        let presenter = TransientAlertPresenter()
        let useCase = PresentTransientAlertUseCase(repository: presenter)
        var received: [TransientAlert] = []
        let cancellable = presenter.alerts.sink { received.append($0) }

        useCase.execute(title: "Sync Error", message: "Could not save Monitor")

        // FLAG-9 / AC-17: the persist-section failure surfaces as a
        // transient, non-latching alert.
        #expect(received == [TransientAlert(title: "Sync Error", message: "Could not save Monitor")])
        cancellable.cancel()
    }
}
