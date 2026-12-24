import Foundation

// sourcery: AutoMockable
/// FIT file import use case: the coarse operations the import flow needs,
/// forwarding to a ``FitFileImportRepository``. The surface uses only
/// Domain types, so neither `FitParseResult` nor GarminCore's
/// `GarminFileType` ever crosses into Presentation.
public protocol FitFileImportUseCaseProtocol: Sendable {
    /// Reads the picked file inside a security-scoped access, enforces the
    /// size limit before any parsing, and detects the FIT file type from
    /// the file content.
    func loadPickedFile(url: URL) async -> Result<PickedFitFile, FitImportError>

    /// Validates that the bytes parse with the resolved file type, without
    /// resolving a device, persisting, or exporting.
    func validateImport(data: [UInt8], fileType: GarminSyncFileType) async -> Result<Void, FitImportError>

    /// Resolves the target device for the imported rows: the connected
    /// device first, then the registered device, otherwise the user must
    /// choose via the device picker.
    func resolveDevice() async -> ImportDeviceResolution

    /// Every device row stored in the local database, for the device picker.
    func knownDevices() async -> [DeviceInfo]

    /// Coarse import operation: parses the bytes with the resolved Domain
    /// file type, persists the rows (linked to `device`, or standalone
    /// when `device` is nil), then runs the best-effort HealthKit export.
    func importFile(
        data: [UInt8],
        fileType: GarminSyncFileType,
        to device: DeviceInfo?,
        healthKitEnabled: Bool
    ) async -> Result<Void, FitImportError>
}

// sourcery: AutoMockable
public struct FitFileImportUseCase: FitFileImportUseCaseProtocol {
    private let repository: any FitFileImportRepository

    public init(repository: any FitFileImportRepository) {
        self.repository = repository
    }

    public func loadPickedFile(url: URL) async -> Result<PickedFitFile, FitImportError> {
        await repository.loadPickedFile(url: url)
    }

    public func validateImport(data: [UInt8], fileType: GarminSyncFileType) async -> Result<Void, FitImportError> {
        await repository.validateImport(data: data, fileType: fileType)
    }

    public func resolveDevice() async -> ImportDeviceResolution {
        await repository.resolveDevice()
    }

    public func knownDevices() async -> [DeviceInfo] {
        await repository.knownDevices()
    }

    public func importFile(
        data: [UInt8],
        fileType: GarminSyncFileType,
        to device: DeviceInfo?,
        healthKitEnabled: Bool
    ) async -> Result<Void, FitImportError> {
        await repository.importFile(data: data, fileType: fileType, to: device, healthKitEnabled: healthKitEnabled)
    }
}
