import Domain
import Foundation
import GarminCore
import GarminEntities

/// FIT file import orchestration for files picked from device storage.
///
/// Conforms to the Domain ``FitFileImportRepository``: its protocol surface
/// uses only Domain types (bytes, ``GarminSyncFileType``, ``DeviceInfo`` and
/// the pure Domain error enum), so neither `FitParseResult` nor
/// `GarminFileType` crosses into Presentation. Parsing and persisting stay
/// inside Data behind the coarse `importFile` operation; the GarminCore-typed
/// helpers below remain the Data-internal implementation (and testability
/// seam).
///
/// An actor (not Main-actor-isolated): the view model (Main actor) awaits
/// its methods; file reads and FIT parsing hop to detached executors, and
/// persistence hops to the persistence actor. Only `Sendable` values cross
/// those boundaries.
public actor FitFileImportService: FitFileImportRepository {
    /// Maximum accepted FIT file size: 100 MB (user-confirmed A4).
    public static let maxFileSizeBytes = 104_857_600

    private let persistence: any GarminSyncPersistenceRepository
    private let registrationStore: any DeviceRegistrationRepository
    private let deviceRepository: any GarminDeviceRepository
    private let maxFileSizeBytes: Int

    public init(
        persistence: any GarminSyncPersistenceRepository,
        registrationStore: any DeviceRegistrationRepository,
        deviceRepository: any GarminDeviceRepository,
        maxFileSizeBytes: Int = FitFileImportService.maxFileSizeBytes
    ) {
        self.persistence = persistence
        self.registrationStore = registrationStore
        self.deviceRepository = deviceRepository
        self.maxFileSizeBytes = maxFileSizeBytes
    }

    // MARK: - FitFileImportRepository

    /// Reads the picked file inside a security-scoped access, enforces the
    /// size limit before any parsing, and detects the FIT file type from
    /// the file content. The security-scoped resource is released on every
    /// exit path (success and all error paths). The detector runs inside
    /// Data; its GarminCore result is mapped to the Domain enum here.
    public func loadPickedFile(url: URL) async -> Result<PickedFitFile, FitImportError> {
        // The detached task captures only `Sendable` values: the file URL
        // and the size limit; actor state stays on the actor.
        let maxSize = maxFileSizeBytes
        return await Task.detached { () -> Result<PickedFitFile, FitImportError> in
            guard url.startAccessingSecurityScopedResource() else {
                return .failure(.securityScopedAccessFailed)
            }
            defer { url.stopAccessingSecurityScopedResource() }
            // Size check from the file resource values, before any parsing.
            let resourceSize = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize
            if let resourceSize, resourceSize > maxSize {
                return .failure(.fileTooLarge)
            }
            let data: Data
            do {
                data = try Data(contentsOf: url)
            } catch {
                return .failure(.securityScopedAccessFailed)
            }
            if data.count > maxSize {
                return .failure(.fileTooLarge)
            }
            let bytes = [UInt8](data)
            switch FitFileTypeDetector.analyze(bytes) {
            case .notFitFile:
                return .failure(.notValidFitFile)
            case .undetectableType:
                return .success(PickedFitFile(data: bytes, detectedType: nil))
            case .detected(let fileType):
                return .success(
                    PickedFitFile(data: bytes, detectedType: GarminSyncFileTypeMapper.toDomain(fileType))
                )
            }
        }.value
    }

    /// Resolves the target device for the imported rows (D3): the connected
    /// device first, then the registered device, otherwise the user must
    /// choose via the device picker.
    public func resolveDevice() async -> ImportDeviceResolution {
        if let connected = deviceRepository.currentConnectedDevice {
            return .device(DeviceInfo(
                deviceId: connected.id.uuidString,
                name: connected.name ?? "Garmin Watch"
            ))
        }
        if registrationStore.isDeviceRegistered, let lastId = registrationStore.lastConnectedDeviceId {
            let deviceId = lastId.uuidString
            let stored = await persistence.knownDevices().first { $0.deviceId == deviceId }
            return .device(DeviceInfo(deviceId: deviceId, name: stored?.name ?? "Garmin Watch"))
        }
        return .chooseDevice
    }

    /// Every device row stored in the local database, for the device picker.
    public func knownDevices() async -> [DeviceInfo] {
        await persistence.knownDevices()
    }

    /// Validates that the bytes parse with the resolved file type, without
    /// resolving a device, persisting, or exporting. Runs the same FIT
    /// parsing as `importFile` (same type mapping, same parser, same error
    /// mapping) so a parse error surfaces before the device picker; the
    /// later `importFile` call may parse the bytes again.
    public func validateImport(data: [UInt8], fileType: GarminSyncFileType) async -> Result<Void, FitImportError> {
        guard let coreType = GarminSyncFileTypeMapper.toCore(fileType) else {
            return .failure(.unsupportedType)
        }
        switch await parse(data, fileType: coreType) {
        case .failure(let error):
            return .failure(error)
        case .success:
            return .success(())
        }
    }

    /// Coarse import operation: maps the Domain file type back to the
    /// protocol type, parses, persists (linked to `device`, or standalone
    /// when `device` is nil — the explicit "No device" choice).
    /// `FitParseResult` never leaves the Data layer.
    public func importFile(
        data: [UInt8],
        fileType: GarminSyncFileType,
        to device: DeviceInfo?
    ) async -> Result<Void, FitImportError> {
        guard let coreType = GarminSyncFileTypeMapper.toCore(fileType) else {
            return .failure(.unsupportedType)
        }
        let parsed = await parse(data, fileType: coreType)
        switch parsed {
        case .failure(let error):
            return .failure(error)
        case .success(let result):
            if let device {
                return await persist(result, to: device)
            } else {
                return await persistStandalone(result)
            }
        }
    }

    // MARK: - Data-internal import steps (GarminCore-typed)

    /// Parses the loaded bytes with the resolved file type. A type without
    /// a typed parser yields `.unsupportedType`; a throwing parser yields
    /// `.parseFailed`. Nothing is persisted on either path.
    public func parse(_ data: [UInt8], fileType: GarminFileType) async -> Result<FitParseResult, FitImportError> {
        await Task.detached { () -> Result<FitParseResult, FitImportError> in
            do {
                guard let result = try FitParserRegistry.parse(data, fileType: fileType) else {
                    return .failure(.unsupportedType)
                }
                return .success(result)
            } catch {
                return .failure(.parseFailed)
            }
        }.value
    }

    /// Persists the parsed result linked to the chosen device. A failed
    /// save leaves no partial rows (single atomic save in the persistence
    /// owner).
    public func persist(_ result: FitParseResult, to device: DeviceInfo) async -> Result<Void, FitImportError> {
        do {
            try await persistence.persist(result, deviceId: device.deviceId, deviceName: device.name)
            return .success(())
        } catch {
            return .failure(.saveFailed)
        }
    }

    /// Persists the parsed result with no device link. Reachable only when
    /// the user explicitly chose "No device" in the device picker.
    public func persistStandalone(_ result: FitParseResult) async -> Result<Void, FitImportError> {
        do {
            try await persistence.persistStandalone(result)
            return .success(())
        } catch {
            return .failure(.saveFailed)
        }
    }
}
