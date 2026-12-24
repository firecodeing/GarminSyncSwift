import Domain
import Foundation
import GarminCore

/// FIT file import orchestration for files picked from device storage.
///
/// Conforms to the Domain ``FitFileImportRepository``: its protocol surface
/// uses only Domain types (bytes, ``GarminSyncFileType``, ``DeviceInfo`` and
/// the pure Domain error enum), so neither `FitParseResult` nor
/// `GarminFileType` crosses into Presentation. Parsing, persisting and the
/// HealthKit export stay inside Data behind the coarse `importFile`
/// operation; the GarminCore-typed helpers below remain the Data-internal
/// implementation (and testability seam).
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
    private let healthKitRepository: (any HealthKitRepository)?
    private let maxFileSizeBytes: Int
    private var hasRequestedHealthKitAuth = false

    public init(
        persistence: any GarminSyncPersistenceRepository,
        registrationStore: any DeviceRegistrationRepository,
        deviceRepository: any GarminDeviceRepository,
        healthKitRepository: (any HealthKitRepository)? = nil,
        maxFileSizeBytes: Int = FitFileImportService.maxFileSizeBytes
    ) {
        self.persistence = persistence
        self.registrationStore = registrationStore
        self.deviceRepository = deviceRepository
        self.healthKitRepository = healthKitRepository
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
    /// when `device` is nil — the explicit "No device" choice), then runs
    /// the best-effort HealthKit export. `FitParseResult` never leaves the
    /// Data layer.
    public func importFile(
        data: [UInt8],
        fileType: GarminSyncFileType,
        to device: DeviceInfo?,
        healthKitEnabled: Bool
    ) async -> Result<Void, FitImportError> {
        guard let coreType = GarminSyncFileTypeMapper.toCore(fileType) else {
            return .failure(.unsupportedType)
        }
        let parsed = await parse(data, fileType: coreType)
        switch parsed {
        case .failure(let error):
            return .failure(error)
        case .success(let result):
            let persisted: Result<Void, FitImportError>
            if let device {
                persisted = await persist(result, to: device)
            } else {
                persisted = await persistStandalone(result)
            }
            switch persisted {
            case .failure(let error):
                return .failure(error)
            case .success:
                // Best-effort export: persistence already succeeded, so an
                // export failure never fails the import.
                await exportToHealthKit(result, enabled: healthKitEnabled)
                return .success(())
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

    /// Best-effort HealthKit export of a successfully persisted import,
    /// using the same per-type mapping as the BLE sync path. When `enabled`
    /// is false no HealthKit call is made. Export failures are best-effort
    /// only: persistence already succeeded, so the import stays successful.
    public func exportToHealthKit(_ result: FitParseResult, enabled: Bool) async {
        guard enabled, let healthKit = healthKitRepository else { return }
        if !hasRequestedHealthKitAuth {
            hasRequestedHealthKitAuth = true
            try? await RequestHealthKitAuthorizationUseCase(repository: healthKit).execute()
        }
        // Best-effort export: persistence already succeeded.
        try? await Self.exportParsed(result, to: healthKit)
    }

    // MARK: - HealthKit export mapping (mirrors the BLE sync path)

    private static func exportParsed(_ parsed: FitParseResult, to healthKit: any HealthKitRepository) async throws {
        switch parsed {
        case .monitoring(let data):
            for sample in data.samples {
                guard let date = sample.date else { continue }
                try await healthKit.exportActivitySample(
                    timestamp: date,
                    heartRate: sample.heartRate.map { Int($0) },
                    calories: sample.calories.map { Double($0) },
                    steps: sample.steps.map { Int($0) },
                    distance: sample.distance,
                    activeTime: sample.activeTime
                )
            }
        case .sleep(let data):
            guard let session = data.session else { return }
            try await healthKit.exportSleepSession(exportedSleepSession(from: session))
        case .hrv(let data):
            for sample in data.hrvSamples {
                try await healthKit.exportHrvSample(
                    ExportedHrvSample(timestamp: sample.timestamp, value: sample.value)
                )
            }
        case .vitals(let data):
            // Blood pressure samples are not exported to HealthKit; they
            // stay persisted locally only.
            for sample in data.weights {
                try await healthKit.exportWeightSample(exportedWeightSample(from: sample))
            }
        default:
            break
        }
    }

    private static func exportedSleepSession(from session: FitSleepSession) -> ExportedSleepSession {
        ExportedSleepSession(
            inBedStartDate: session.inBedStartDate,
            inBedEndDate: session.inBedEndDate,
            events: session.events.map { event in
                ExportedSleepEvent(
                    startDate: event.startDate,
                    endDate: event.endDate,
                    stage: exportedSleepStage(from: event.stage)
                )
            }
        )
    }

    private static func exportedSleepStage(from stage: SleepStage) -> ExportedSleepStage {
        switch stage {
        case .awake:
            return .awake
        case .light:
            return .light
        case .deep:
            return .deep
        case .rem:
            return .rem
        }
    }

    private static func exportedWeightSample(from sample: FitWeightSample) -> ExportedWeightSample {
        ExportedWeightSample(
            date: sample.date,
            weight: sample.weight,
            percentFat: sample.percentFat,
            bmi: sample.bmi,
            muscleMass: sample.muscleMass,
            boneMass: sample.boneMass
        )
    }
}
