import Domain
import Foundation

/// Presents transient, non-latching user-visible alerts (the Android
/// `GB.toast` equivalent for persist-section failures).
///
/// Not Main-actor-isolated: alerts are multicast through an async stream
/// with thread-safe yield; the UI consumes the stream on the Main actor.
public final class TransientAlertPresenter: TransientAlertRepository {
    private let alertsStorage = EventStream<TransientAlert>()

    public init() {}

    public var alerts: AsyncStream<TransientAlert> {
        alertsStorage.stream
    }

    public func present(_ alert: TransientAlert) {
        alertsStorage.yield(alert)
    }
}
