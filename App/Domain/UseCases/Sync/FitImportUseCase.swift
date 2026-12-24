import Foundation

// sourcery: AutoMockable
public protocol FitImportUseCaseProtocol: Sendable {
    func loadPickedFile(url: URL) async -> Result<PickedFitFile, FitImportError>
    func resolveDevice() async -> ImportDeviceResolution
    func validateImport(data: [UInt8], fileType: GarminSyncFileType) async -> Result<Void, FitImportError>
    func knownDevices() async -> [DeviceInfo]
    func importFile(
        data: [UInt8],
        fileType: GarminSyncFileType,
        to device: DeviceInfo?,
        healthKitEnabled: Bool
    ) async -> Result<Void, FitImportError>
}

// sourcery: AutoMockable
/// Thin use case over the FIT file import repository: the presentation layer
/// never references a repository protocol directly. Parsing, persisting and
/// the HealthKit export stay behind the same coarse repository operations.
public struct FitImportUseCase: FitImportUseCaseProtocol {
    private let repository: any FitFileImportRepository

    public init(repository: any FitFileImportRepository) {
        self.repository = repository
    }

    public func loadPickedFile(url: URL) async -> Result<PickedFitFile, FitImportError> {
        await repository.loadPickedFile(url: url)
    }

    public func resolveDevice() async -> ImportDeviceResolution {
        await repository.resolveDevice()
    }

    public func validateImport(
        data: [UInt8],
        fileType: GarminSyncFileType
    ) async -> Result<Void, FitImportError> {
        await repository.validateImport(data: data, fileType: fileType)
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
        await repository.importFile(
            data: data,
            fileType: fileType,
            to: device,
            healthKitEnabled: healthKitEnabled
        )
    }
}
