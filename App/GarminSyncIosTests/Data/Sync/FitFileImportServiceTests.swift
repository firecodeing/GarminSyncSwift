import Foundation
import Persistence
import SQLiteData
import Testing
@testable import Data
@testable import Domain
@testable import GarminCore

struct FitFileImportServiceTests {
    /// Minimal FIT files (a `file_id` message only), produced with the FIT
    /// SDK encoder: one declares the activity type, one declares no type.
    private static let activityFitBase64 = "DiDnUgsAAAAuRklUjdlAAAAAAAEAAQAABFQv"
    private static let noTypeFitBase64 = "DiDnUgcAAAAuRklUjYxAAAAAAAAAQcQ="
    /// A monitoring file (file_id + one monitoring message), parsed with
    /// the `.monitorDaily` type by the coarse import-operation tests.
    private static let monitoringFitBase64 = "DiDnUhkAAAAuRklUDQxAAAAAAAEAAQAAD0AAADcAAf0EhgAARsMjuN8="

    private struct Fixture {
        let service: FitFileImportService
        let persistence: SyncPersistenceService
        let healthKit: HealthKitRepositoryMock?
    }

    private func makeFixture(
        isRegistered: Bool = false,
        lastConnectedDeviceId: UUID? = nil,
        connectedDevice: GarminDevice? = nil,
        withHealthKit: Bool = true,
        maxFileSizeBytes: Int = FitFileImportService.maxFileSizeBytes
    ) throws -> Fixture {
        let persistence = try SyncPersistenceService(database: PersistenceDatabase.makeQueue())
        let registration = DeviceRegistrationRepositoryMock()
        registration.underlyingIsDeviceRegistered = isRegistered
        registration.lastConnectedDeviceId = lastConnectedDeviceId
        let devices = GarminDeviceRepositoryMock()
        devices.currentConnectedDevice = connectedDevice
        let healthKit = withHealthKit ? HealthKitRepositoryMock() : nil
        let service = FitFileImportService(
            persistence: persistence,
            registrationStore: registration,
            deviceRepository: devices,
            healthKitRepository: healthKit,
            maxFileSizeBytes: maxFileSizeBytes
        )
        return Fixture(service: service, persistence: persistence, healthKit: healthKit)
    }

    private func writeTempFile(_ data: Foundation.Data, named name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("fit-import-tests-\(name).fit")
        try data.write(to: url)
        return url
    }

    private func activityFitData() -> Foundation.Data {
        Foundation.Data(base64Encoded: Self.activityFitBase64)!
    }

    // MARK: - Size limit (AC12)

    @Test
    func maxFileSizeIsOneHundredMegabytes() {
        #expect(FitFileImportService.maxFileSizeBytes == 104_857_600)
    }

    @Test
    func loadPickedFileRejectsOversizedFile() async throws {
        let fixture = try makeFixture(maxFileSizeBytes: 10)
        let url = try writeTempFile(activityFitData(), named: "oversized")
        defer { try? FileManager.default.removeItem(at: url) }

        let result = await fixture.service.loadPickedFile(url: url)

        guard case .failure(let error) = result else {
            Issue.record("expected a file-too-large failure")
            return
        }
        #expect(error == .fileTooLarge)
    }

    // MARK: - Loading and detection (R2, AC3, AC7)

    @Test
    func loadPickedFileDetectsActivityType() async throws {
        let fixture = try makeFixture()
        let url = try writeTempFile(activityFitData(), named: "activity")
        defer { try? FileManager.default.removeItem(at: url) }

        let result = await fixture.service.loadPickedFile(url: url)

        guard case .success(let loaded) = result else {
            Issue.record("expected a successful load")
            return
        }
        // The detector runs inside Data; its GarminCore result is mapped to
        // the Domain enum before it crosses the protocol boundary (A6).
        #expect(loaded.detectedType == GarminSyncFileType.activity)
        #expect(!loaded.data.isEmpty)
    }

    @Test
    func loadPickedFileRejectsNonFitBytes() async throws {
        let fixture = try makeFixture()
        let url = try writeTempFile(Foundation.Data([0, 1, 2, 3, 4, 5]), named: "garbage")
        defer { try? FileManager.default.removeItem(at: url) }

        let result = await fixture.service.loadPickedFile(url: url)

        guard case .failure(let error) = result else {
            Issue.record("expected a not-valid-FIT failure")
            return
        }
        #expect(error == .notValidFitFile)
    }

    @Test
    func loadPickedFileWithoutTypeYieldsManualSelection() async throws {
        let fixture = try makeFixture()
        let url = try writeTempFile(
            Foundation.Data(base64Encoded: Self.noTypeFitBase64)!,
            named: "no-type"
        )
        defer { try? FileManager.default.removeItem(at: url) }

        let result = await fixture.service.loadPickedFile(url: url)

        guard case .success(let loaded) = result else {
            Issue.record("expected a successful load")
            return
        }
        #expect(loaded.detectedType == nil)
    }

    @Test
    func loadPickedFileReportsUnreadableFile() async throws {
        let fixture = try makeFixture()
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("fit-import-tests-does-not-exist.fit")

        let result = await fixture.service.loadPickedFile(url: url)

        guard case .failure(let error) = result else {
            Issue.record("expected an access failure")
            return
        }
        #expect(error == .securityScopedAccessFailed)
    }

    // MARK: - Parsing (AC8, AC9)

    @Test
    func parseResolvesTypedParserResult() async throws {
        let fixture = try makeFixture()

        let result = await fixture.service.parse(
            [UInt8](activityFitData()),
            fileType: .activity
        )

        guard case .success(let parsed) = result else {
            Issue.record("expected a successful parse")
            return
        }
        guard case .activity = parsed else {
            Issue.record("expected an activity result")
            return
        }
    }

    @Test
    func parseRejectsTypeWithoutTypedParser() async throws {
        let fixture = try makeFixture()

        let result = await fixture.service.parse(
            [UInt8](activityFitData()),
            fileType: .ecg
        )

        guard case .failure(let error) = result else {
            Issue.record("expected an unsupported-type failure")
            return
        }
        #expect(error == .unsupportedType)
    }

    @Test
    func parseReportsParserThrow() async throws {
        let fixture = try makeFixture()

        let result = await fixture.service.parse([0, 1, 2, 3], fileType: .activity)

        guard case .failure(let error) = result else {
            Issue.record("expected a parse failure")
            return
        }
        #expect(error == .parseFailed)
    }

    // MARK: - Parse validation (surfaces before the device picker)

    @Test
    func validateImportAcceptsParsableBytes() async throws {
        let fixture = makeFixture()

        let result = await fixture.service.validateImport(
            data: [UInt8](activityFitData()),
            fileType: .activity
        )

        guard case .success = result else {
            Issue.record("expected a successful validation")
            return
        }
        // Validation parses only: nothing is persisted.
        let sampleCount = try await fixture.persistence.withModelContext { context in
            try context.fetch(FetchDescriptor<ActivitySample>()).count
        }
        #expect(sampleCount == 0)
    }

    @Test
    func validateImportReportsParseFailure() async throws {
        let fixture = makeFixture()

        let result = await fixture.service.validateImport(data: [0, 1, 2, 3], fileType: .activity)

        guard case .failure(let error) = result else {
            Issue.record("expected a parse failure")
            return
        }
        #expect(error == .parseFailed)
        let sampleCount = try await fixture.persistence.withModelContext { context in
            try context.fetch(FetchDescriptor<ActivitySample>()).count
        }
        #expect(sampleCount == 0)
    }

    @Test
    func validateImportRejectsTypeWithoutTypedParser() async throws {
        let fixture = makeFixture()

        let result = await fixture.service.validateImport(
            data: [UInt8](activityFitData()),
            fileType: .ecg
        )

        guard case .failure(let error) = result else {
            Issue.record("expected an unsupported-type failure")
            return
        }
        #expect(error == .unsupportedType)
    }

    // MARK: - Device resolution (D3, AC5, AC11)

    @Test
    func resolveDevicePrefersConnectedDevice() async throws {
        let id = UUID()
        let fixture = try makeFixture(connectedDevice: GarminDevice(id: id, name: "Connected Watch"))

        let resolution = await fixture.service.resolveDevice()

        #expect(resolution == .device(DeviceInfo(deviceId: id.uuidString, name: "Connected Watch")))
    }

    @Test
    func resolveDeviceUsesRegisteredDevice() async throws {
        let id = UUID()
        let fixture = try makeFixture(isRegistered: true, lastConnectedDeviceId: id)

        let resolution = await fixture.service.resolveDevice()

        guard case .device(let info) = resolution else {
            Issue.record("expected a device resolution")
            return
        }
        #expect(info.deviceId == id.uuidString)
    }

    @Test
    func resolveDeviceAsksWhenNothingRegisteredOrConnected() async throws {
        let fixture = try makeFixture()

        let resolution = await fixture.service.resolveDevice()

        #expect(resolution == .chooseDevice)
    }

    // MARK: - Persistence (AC5, AC6)

    @Test
    func persistLinksRowsToChosenDevice() async throws {
        let fixture = try makeFixture()
        let device = DeviceInfo(deviceId: "device-1", name: "Test Watch")

        let result = await fixture.service.persist(monitoringResult(), to: device)

        guard case .success = result else {
            Issue.record("expected a successful persist")
            return
        }
        let sampleDeviceIds = try await fixture.persistence.withDatabase { db in
            let deviceIds = Dictionary(
                uniqueKeysWithValues: (try Device.all.fetchAll(db)).map { ($0.id, $0.deviceId) }
            )
            return try ActivitySample.all.fetchAll(db).map { sample in
                sample.deviceID.flatMap { deviceIds[$0] }
            }
        }
        #expect(sampleDeviceIds == ["device-1"])
    }

    @Test
    func persistStandaloneLeavesRowsUnlinked() async throws {
        let fixture = try makeFixture()

        let result = await fixture.service.persistStandalone(monitoringResult())

        guard case .success = result else {
            Issue.record("expected a successful standalone persist")
            return
        }
        let counts = try await fixture.persistence.withDatabase { db -> (Int, Int) in
            (
                try ActivitySample.all.fetchAll(db).count,
                try Device.all.fetchAll(db).count
            )
        }
        #expect(counts.0 == 1)
        #expect(counts.1 == 0)
        let sampleDevices = try await fixture.persistence.withDatabase { db in
            try ActivitySample.all.fetchAll(db).map { $0.deviceID == nil }
        }
        #expect(sampleDevices == [true])
    }

    @Test
    func knownDevicesReturnsStoredDevices() async throws {
        let fixture = try makeFixture()
        try await fixture.persistence.persist(
            monitoringResult(),
            deviceId: "device-2",
            deviceName: "Zeta Watch"
        )
        try await fixture.persistence.persist(
            monitoringResult(),
            deviceId: "device-1",
            deviceName: "Alpha Watch"
        )

        let devices = await fixture.service.knownDevices()

        #expect(devices == [
            DeviceInfo(deviceId: "device-1", name: "Alpha Watch"),
            DeviceInfo(deviceId: "device-2", name: "Zeta Watch"),
        ])
    }

    // MARK: - HealthKit export (AC13)

    @Test
    func healthKitExportRunsWhenEnabled() async throws {
        let fixture = try makeFixture()
        let healthKit = try #require(fixture.healthKit)

        await fixture.service.exportToHealthKit(monitoringResult(), enabled: true)

        #expect(healthKit.requestAuthorizationVoidCallsCount == 1)
        #expect(
            healthKit
                .exportActivitySampleTimestampDateHeartRateIntCaloriesDoubleStepsIntDistanceDoubleActiveTimeDoubleVoidCallsCount
                == 1
        )
    }

    @Test
    func healthKitExportSkippedWhenDisabled() async throws {
        let fixture = try makeFixture()
        let healthKit = try #require(fixture.healthKit)

        await fixture.service.exportToHealthKit(monitoringResult(), enabled: false)

        #expect(healthKit.requestAuthorizationVoidCallsCount == 0)
        #expect(
            healthKit
                .exportActivitySampleTimestampDateHeartRateIntCaloriesDoubleStepsIntDistanceDoubleActiveTimeDoubleVoidCallsCount
                == 0
        )
    }

    @Test
    func healthKitExportFailureIsLogOnly() async throws {
        let fixture = try makeFixture()
        let healthKit = try #require(fixture.healthKit)
        healthKit
            .exportActivitySampleTimestampDateHeartRateIntCaloriesDoubleStepsIntDistanceDoubleActiveTimeDoubleVoidThrowableError
            = TestError.exportFailed

        // Must not throw: the import already persisted, so the export
        // failure is log-only.
        await fixture.service.exportToHealthKit(monitoringResult(), enabled: true)

        #expect(
            healthKit
                .exportActivitySampleTimestampDateHeartRateIntCaloriesDoubleStepsIntDistanceDoubleActiveTimeDoubleVoidCallsCount
                == 1
        )
    }

    // MARK: - Coarse import operation (A6 protocol surface)

    @Test
    func importFileParsesPersistsToDeviceAndExports() async throws {
        let fixture = try makeFixture()
        let healthKit = try #require(fixture.healthKit)
        let device = DeviceInfo(deviceId: "device-1", name: "Test Watch")

        let result = await fixture.service.importFile(
            data: [UInt8](Foundation.Data(base64Encoded: Self.monitoringFitBase64)!),
            fileType: .monitorDaily,
            to: device,
            healthKitEnabled: true
        )

        guard case .success = result else {
            Issue.record("expected a successful import")
            return
        }
        let sampleDeviceIds = try await fixture.persistence.withDatabase { db in
            let deviceIds = Dictionary(
                uniqueKeysWithValues: (try Device.all.fetchAll(db)).map { ($0.id, $0.deviceId) }
            )
            return try ActivitySample.all.fetchAll(db).map { sample in
                sample.deviceID.flatMap { deviceIds[$0] }
            }
        }
        #expect(sampleDeviceIds == ["device-1"])
        #expect(healthKit.requestAuthorizationVoidCallsCount == 1)
        #expect(
            healthKit
                .exportActivitySampleTimestampDateHeartRateIntCaloriesDoubleStepsIntDistanceDoubleActiveTimeDoubleVoidCallsCount
                == 1
        )
    }

    @Test
    func importFileWithoutDevicePersistsStandalone() async throws {
        let fixture = try makeFixture()

        let result = await fixture.service.importFile(
            data: [UInt8](Foundation.Data(base64Encoded: Self.monitoringFitBase64)!),
            fileType: .monitorDaily,
            to: nil,
            healthKitEnabled: false
        )

        guard case .success = result else {
            Issue.record("expected a successful standalone import")
            return
        }
        let counts = try await fixture.persistence.withDatabase { db -> (Int, Int) in
            (
                try ActivitySample.all.fetchAll(db).count,
                try Device.all.fetchAll(db).count
            )
        }
        #expect(counts.0 == 1)
        #expect(counts.1 == 0)
    }

    @Test
    func importFileRejectsTypeWithoutTypedParser() async throws {
        let fixture = try makeFixture()

        let result = await fixture.service.importFile(
            data: [UInt8](activityFitData()),
            fileType: .ecg,
            to: DeviceInfo(deviceId: "device-1", name: "Test Watch"),
            healthKitEnabled: false
        )

        guard case .failure(let error) = result else {
            Issue.record("expected an unsupported-type failure")
            return
        }
        #expect(error == .unsupportedType)
        let sampleCount = try await fixture.persistence.withDatabase { db in
            try ActivitySample.all.fetchAll(db).count
        }
        #expect(sampleCount == 0)
    }

    @Test
    func importFileReportsParseFailure() async throws {
        let fixture = try makeFixture()

        let result = await fixture.service.importFile(
            data: [0, 1, 2, 3],
            fileType: .activity,
            to: DeviceInfo(deviceId: "device-1", name: "Test Watch"),
            healthKitEnabled: false
        )

        guard case .failure(let error) = result else {
            Issue.record("expected a parse failure")
            return
        }
        #expect(error == .parseFailed)
    }

    @Test
    func importFileSkipsHealthKitExportWhenDisabled() async throws {
        let fixture = try makeFixture()
        let healthKit = try #require(fixture.healthKit)

        let result = await fixture.service.importFile(
            data: [UInt8](Foundation.Data(base64Encoded: Self.monitoringFitBase64)!),
            fileType: .monitorDaily,
            to: DeviceInfo(deviceId: "device-1", name: "Test Watch"),
            healthKitEnabled: false
        )

        guard case .success = result else {
            Issue.record("expected a successful import")
            return
        }
        #expect(healthKit.requestAuthorizationVoidCallsCount == 0)
        #expect(
            healthKit
                .exportActivitySampleTimestampDateHeartRateIntCaloriesDoubleStepsIntDistanceDoubleActiveTimeDoubleVoidCallsCount
                == 0
        )
    }

    private enum TestError: Error {
        case exportFailed
    }

    private func monitoringResult() -> FitParseResult {
        let date = Date(timeIntervalSince1970: 2_000_000)
        return .monitoring(FitMonitoringData(
            samples: [FitMonitoringSample(
                date: date,
                heartRate: 120,
                calories: 10,
                activeCalories: 75,
                steps: 100,
                distance: 50,
                cycles: nil,
                activeTime: 30,
                ascent: 5,
                descent: 5,
                moderateActivityMinutes: 10,
                vigorousActivityMinutes: 5
            )],
            restingHeartRates: [],
            restingMetabolicRates: [],
            stresses: [],
            bodyBatterySamples: [],
            spo2Samples: [],
            respirationRateSamples: [],
            hrvSamples: [],
            batterySamples: []
        ))
    }
}
