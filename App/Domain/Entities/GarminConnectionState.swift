public enum GarminConnectionState: Equatable, Sendable {
    case disconnected
    case connecting
    case connected
    case reconnecting
}
