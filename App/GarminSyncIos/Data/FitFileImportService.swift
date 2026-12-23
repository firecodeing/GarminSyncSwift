import Foundation
import GarminCore

/// FIT file import orchestration for files picked from device storage.
///
/// An actor (not Main-actor-isolated): the view model (Main actor) awaits
/// its methods; file reads and FIT parsing hop to detached executors, and
/// persistence hops to the persistence actor. Only `Sendable` values cross
/// those boundaries.
actor FitFileImportService {
    /// Maximum accepted FIT file size: 100 MB (user-confirmed A4).
    static let maxFileSizeBytes = 104_857_600

    /// User-facing import failure reasons (R5 error table).
    enum FitImportError: Error, Equatable {
        /// The picked bytes are not a readable FIT file.
        case notValidFitFile
        /// The picked file exceeds the size limit.
        case fileTooLarge
        /// The resolved file type has no typed parser.
        case unsupportedType
        /// The typed parser threw.
        case parseFailed
        /// The security-scoped resource of the picked file could not be read.
        case securityScopedAccessFailed
        /// The SwiftData save failed.
        case saveFailed
        /// The document picker delivered an error instead of a URL.
        case filePickerFailed
    }

    /// A picked file loaded into memory, with its detected type (nil when
    /// the file is a readable FIT file whose type needs manual selection).
    struct LoadedFile: Equatable, Sendable {
        let data: [UInt8]
        let detectedType: GarminFileType?
    }

    /// The device identity the imported rows should be linked to, or the
    /// signal that the user must choose one.
    enum DeviceResolution: Equatable, Sendable {
        case device(DeviceInfo)
        case chooseDevice
    }

    private let persistence: any GarminSyncPersistenceRepository
    private let registrationStore: any DeviceRegistrationRepository
    private let deviceRepository: any GarminDeviceRepository
    private let healthKitRepository: (any HealthKitRepository)?
    private let maxFileSizeBytes: Int
    private let logger: SyncLogger
    private var hasRequestedHealthKitAuth = false

    init(
        persistence: any GarminSyncPersistenceRepository,
        registrationStore: any DeviceRegistrationRepository,
        deviceRepository: any GarminDeviceRepository,
        healthKitRepository: (any HealthKitRepository)? = nil,
        maxFileSizeBytes: Int = FitFileImportService.maxFileSizeBytes,
        logger: SyncLogger = SyncLogger(category: "fitImport")
    ) {
        self.persistence = persistence
        self.registrationStore = registrationStore
        self.deviceRepository = deviceRepository
        self.healthKitRepository = healthKitRepository
        self.maxFileSizeBytes = maxFileSizeBytes
        self.logger = logger
    }

    /// Reads the picked file inside a security-scoped access, enforces the
    /// size limit before any parsing, and detects the FIT file type from
    /// the file content. The security-scoped resource is released on every
    /// exit path (success and all error paths).
    func loadPickedFile(url: URL) async -> Result<LoadedFile, FitImportError> {
        // The detached task captures only `Sendable` values: the file URL
        // and the size limit; actor state stays on the actor.
        let maxSize = maxFileSizeBytes
        return await Task.detached { () -> Result<LoadedFile, FitImportError> in
            let started = url.startAccessingSecurityScopedResource()
            defer {
                if started {
                    url.stopAccessingSecurityScopedResource()
                }
            }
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
                return .success(LoadedFile(data: bytes, detectedType: nil))
            case .detected(let fileType):
                return .success(LoadedFile(data: bytes, detectedType: fileType))
            }
        }.value
    }

    /// Parses the loaded bytes with the resolved file type. A type without
    /// a typed parser yields `.unsupportedType`; a throwing parser yields
    /// `.parseFailed`. Nothing is persisted on either path.
    func parse(_ data: [UInt8], fileType: GarminFileType) async -> Result<FitParseResult, FitImportError> {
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

    /// Resolves the target device for the imported rows (D3): the connected
    /// device first, then the registered device, otherwise the user must
    /// choose via the device picker.
    func resolveDevice() async -> DeviceResolution {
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

    /// Every device row stored in SwiftData, for the device picker.
    func knownDevices() async -> [DeviceInfo] {
        await persistence.knownDevices()
    }

    /// Persists the parsed result linked to the chosen device. A failed
    /// save leaves no partial rows (single atomic save in the persistence
    /// owner).
    func persist(_ result: FitParseResult, to device: DeviceInfo) async -> Result<Void, FitImportError> {
        do {
            try await persistence.persist(result, deviceId: device.deviceId, deviceName: device.name)
            return .success(())
        } catch {
            logger.error("fit import persist failed: \(error)")
            return .failure(.saveFailed)
        }
    }

    /// Persists the parsed result with no device link. Reachable only when
    /// the user explicitly chose "No device" in the device picker.
    func persistStandalone(_ result: FitParseResult) async -> Result<Void, FitImportError> {
        do {
            try await persistence.persistStandalone(result)
            return .success(())
        } catch {
            logger.error("fit import standalone persist failed: \(error)")
            return .failure(.saveFailed)
        }
    }

    /// Best-effort HealthKit export of a successfully persisted import,
    /// using the same per-type mapping as the BLE sync path. When `enabled`
    /// is false no HealthKit call is made. Export failures are log-only:
    /// persistence already succeeded, so the import stays successful.
    func exportToHealthKit(_ result: FitParseResult, enabled: Bool) async {
        guard enabled, let healthKit = healthKitRepository else { return }
        do {
            if !hasRequestedHealthKitAuth {
                hasRequestedHealthKitAuth = true
                try? await RequestHealthKitAuthorizationUseCase(repository: healthKit).execute()
            }
            try await Self.exportParsed(result, to: healthKit)
        } catch {
            logger.error("HealthKit export failed (best effort): \(error)")
        }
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
