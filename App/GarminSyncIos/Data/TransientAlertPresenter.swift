import Combine
import Foundation

@MainActor
final class TransientAlertPresenter: TransientAlertRepository {
    private let alertsSubject = PassthroughSubject<TransientAlert, Never>()

    var alerts: AnyPublisher<TransientAlert, Never> {
        alertsSubject.eraseToAnyPublisher()
    }

    func present(_ alert: TransientAlert) {
        alertsSubject.send(alert)
    }
}
