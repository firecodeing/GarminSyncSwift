import Foundation

/// One-reconnect-per-device gate for the post-pairing reconnect.
///
/// iOS stores the bond on pairing acceptance but does NOT re-encrypt the
/// existing plaintext link: a disconnect + reconnect comes up encrypted. The
/// reconnect is therefore requested at most once per device for the lifetime
/// of the pairing flow — a later request (the reconnected connection's probe
/// hitting its own in-place wait bound, or a second link drop during its
/// bond wait) is denied, and the connection keeps waiting in place until the
/// 60s deadline instead of being cut off.
///
/// A value type confined to the BLE delegate queue by
/// ``GarminBLECentral``: every `consume` call runs on that queue, so no
/// synchronization is needed here.
public struct BondReconnectGate: Sendable {
    private var consumed = false

    public init() {}

    /// Consumes the gate: returns `true` the first time (the reconnect is
    /// allowed) and `false` on every later call (the reconnect is denied and
    /// the connection keeps waiting in place).
    public mutating func consume() -> Bool {
        guard !consumed else { return false }
        consumed = true
        return true
    }
}
