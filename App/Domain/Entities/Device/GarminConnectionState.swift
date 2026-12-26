public enum GarminConnectionState: Equatable, Sendable {
    case disconnected
    case connecting
    /// The BLE link is up and the communicator has been started, but the
    /// GFDI handle is not yet registered: waiting for the pair confirmation
    /// on both devices and for GFDI ready.
    case pairing
    case connected
    case reconnecting
}
