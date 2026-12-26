public enum GarminSyncError: Error, Equatable, Sendable {
    case connectionFailed(deviceName: String?)
    case encodingFailed
    /// The watch pair request was not confirmed and the GFDI service never
    /// became ready within the pairing timeout.
    case pairingTimedOut
    /// The watch rejected the GFDI service registration during pairing.
    case pairingRegistrationRejected
    /// The initial setup write failed — typically the user declined the iOS
    /// system pair prompt — so no secure session could be established.
    case pairingConfirmationFailed
}
