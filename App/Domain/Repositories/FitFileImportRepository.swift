import Foundation

// sourcery: AutoMockable
/// FIT file import contract (PR #83 boundary).
///
/// The surface uses only Domain types — file bytes, the Domain
/// ``GarminSyncFileType`` enum, ``DeviceInfo``, ``PickedFitFile``,
/// ``ImportDeviceResolution``, and the pure Domain ``FitImportError`` —
/// so neither `FitParseResult` nor GarminCore's `GarminFileType` ever
/// crosses into Presentation. Parsing, persisting and the HealthKit export
/// stay inside the Data conformance behind the coarse
/// ``importFile(data:fileType:to:healthKitEnabled:)`` operation.
///
/// All user-facing failure texts are produced in Presentation from
/// ``FitImportError``; the enum carries no strings.
public protocol FitFileImportRepository: AnyObject, Sendable {
    /// Reads the picked file inside a security-scoped access, enforces the
    /// size limit before any parsing, and detects the FIT file type from
    /// the file content. The security-scoped resource is released on every
    /// exit path (success and all error paths).
    func loadPickedFile(url: URL) async -> Result<PickedFitFile, FitImportError>

    /// Resolves the target device for the imported rows: the connected
    /// device first, then the registered device, otherwise the user must
    /// choose via the device picker.
    func resolveDevice() async -> ImportDeviceResolution

    /// Every device row stored in SwiftData, for the device picker.
    func knownDevices() async -> [DeviceInfo]

    /// Coarse import operation: parses the bytes with the resolved Domain
    /// file type, persists the rows (linked to `device`, or standalone
    /// when `device` is nil — the explicit "No device" choice), then runs
    /// the best-effort HealthKit export. `FitParseResult` never leaves the
    /// Data layer; an export failure never fails the import because
    /// persistence already succeeded.
    func importFile(
        data: [UInt8],
        fileType: GarminSyncFileType,
        to device: DeviceInfo?,
        healthKitEnabled: Bool
    ) async -> Result<Void, FitImportError>
}
