import Foundation

// sourcery: AutoMockable
/// Transient alert contract: presents transient, non-latching user-visible
/// alerts (the Android `GB.toast` equivalent for persist-section failures).
/// Alerts are multicast through an async stream with thread-safe yield; the
/// UI consumes the stream on the Main actor.
public protocol TransientAlertRepository: AnyObject, Sendable {
    var alerts: AsyncStream<TransientAlert> { get }

    func present(_ alert: TransientAlert)
}
