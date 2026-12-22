import Combine
import Foundation

// sourcery: AutoMockable
@MainActor
protocol TransientAlertRepository: AnyObject {
    /// Presents transient, non-latching user-visible alerts (the Android
    /// GB.toast equivalent for persist-section failures).
    var alerts: AnyPublisher<TransientAlert, Never> { get }

    func present(_ alert: TransientAlert)
}
