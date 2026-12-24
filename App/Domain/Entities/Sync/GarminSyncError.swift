public enum GarminSyncError: Error, Equatable, Sendable {
    case connectionFailed(deviceName: String?)
    case encodingFailed
    /// The watch pair request was not confirmed and the GFDI service never
    /// became ready within the pairing timeout.
    case pairingTimedOut
}
