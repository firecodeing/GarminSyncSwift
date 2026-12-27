import Foundation
import GarminEntities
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
    // A monitoringA file whose single monitoring record carries a
    // timestamp and a heart rate — a record without values is dropped by
    // the parser's GB-style empty-sample filter and persists nothing.
    private static let monitoringFitBase64 = "DiDnUh0AAAAuRklUDP9AAAAAAAEAAQAAD0AAADcAAv0EhhsBAgAQDgAAPHxv"

    private struct Fixture {
        let service: FitFileImportService
        let persistence: SyncPersistenceService
    }

    private func makeFixture(
        isRegistered: Bool = false,
        lastConnectedDeviceId: UUID? = nil,
        connectedDevice: GarminDevice? = nil,
        maxFileSizeBytes: Int = FitFileImportService.maxFileSizeBytes
    ) throws -> Fixture {
        let persistence = try SyncPersistenceService(database: PersistenceDatabase.makeQueue())
        let registration = DeviceRegistrationRepositoryMock()
        registration.underlyingIsDeviceRegistered = isRegistered
        registration.lastConnectedDeviceId = lastConnectedDeviceId
        let devices = GarminDeviceRepositoryMock()
        devices.currentConnectedDevice = connectedDevice
        let service = FitFileImportService(
            persistence: persistence,
            registrationStore: registration,
            deviceRepository: devices,
            maxFileSizeBytes: maxFileSizeBytes
        )
        return Fixture(service: service, persistence: persistence)
    }

    private func writeTempFile(_ data: Foundation.Data, named name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("fit-import-tests-\(name).fit")
        try data.write(to: url)
        return url
    }

    private enum FixtureError: Error {
        case invalidBase64Fixture
    }

    /// Decodes an embedded base64 FIT fixture; a corrupted constant throws
    /// instead of force-unwrapping.
    private func decodeFixture(_ base64: String) throws -> Foundation.Data {
        guard let data = Foundation.Data(base64Encoded: base64) else {
            throw FixtureError.invalidBase64Fixture
        }
        return data
    }

    private func activityFitData() throws -> [UInt8] {
        [UInt8](try decodeFixture(Self.activityFitBase64))
    }

    // MARK: - File picker

    @Test
    func loadPickedFileReadsBytesAndDetectsType() async throws {
        let fixture = try makeFixture()
        let url = try writeTempFile(
            try decodeFixture(Self.activityFitBase64),
            named: "activity"
        )
        defer { try? FileManager.default.removeItem(at: url) }

        let result = await fixture.service.loadPickedFile(url: url)

        guard case .success(let file) = result else {
            Issue.record("expected a successful load")
            return
        }
        #expect(try file.data == activityFitData())
        #expect(file.detectedType == .activity)
    }

    @Test
    func loadPickedFileRejectsOversizedFile() async throws {
        let fixture = try makeFixture(maxFileSizeBytes: 10)
        let url = try writeTempFile(
            try decodeFixture(Self.activityFitBase64),
            named: "oversized"
        )
        defer { try? FileManager.default.removeItem(at: url) }

        let result = await fixture.service.loadPickedFile(url: url)

        guard case .failure(let error) = result else {
            Issue.record("expected a file-too-large failure")
            return
        }
        #expect(error == .fileTooLarge)
    }

    @Test
    func loadPickedFileReportsUndetectableType() async throws {
        let fixture = try makeFixture()
        let url = try writeTempFile(
            try decodeFixture(Self.noTypeFitBase64),
            named: "no-type"
        )
        defer { try? FileManager.default.removeItem(at: url) }

        let result = await fixture.service.loadPickedFile(url: url)

        guard case .success(let file) = result else {
            Issue.record("expected a successful load")
            return
        }
        #expect(file.detectedType == nil)
    }

    // MARK: - Device resolution

    @Test
    func resolveDevicePrefersConnectedDevice() async throws {
        let device = GarminDevice(id: UUID(), name: "Connected Watch")
        let fixture = try makeFixture(connectedDevice: device)

        let resolution = await fixture.service.resolveDevice()

        guard case .device(let info) = resolution else {
            Issue.record("expected a resolved device")
            return
        }
        #expect(info.deviceId == device.id.uuidString)
        #expect(info.name == "Connected Watch")
    }

    @Test
    func resolveDeviceFallsBackToRegisteredDevice() async throws {
        let deviceId = UUID()
        let fixture = try makeFixture(isRegistered: true, lastConnectedDeviceId: deviceId)

        let resolution = await fixture.service.resolveDevice()

        guard case .device(let info) = resolution else {
            Issue.record("expected a resolved device")
            return
        }
        #expect(info.deviceId == deviceId.uuidString)
    }

    @Test
    func resolveDeviceAsksWhenNothingRegistered() async throws {
        let fixture = try makeFixture()

        let resolution = await fixture.service.resolveDevice()

        #expect(resolution == .chooseDevice)
    }

    @Test
    func knownDevicesListsStoredDevices() async throws {
        let fixture = try makeFixture()
        try await fixture.persistence.persist(.activity(FitActivityData(
            sessions: [],
            records: [],
            laps: [],
            sports: [],
            events: [],
            timeInZones: []
        )), deviceId: "device-1", deviceName: "Alpha Watch")
        try await fixture.persistence.persist(.activity(FitActivityData(
            sessions: [],
            records: [],
            laps: [],
            sports: [],
            events: [],
            timeInZones: []
        )), deviceId: "device-2", deviceName: "Zeta Watch")

        let devices = await fixture.service.knownDevices()

        #expect(devices == [
            DeviceInfo(deviceId: "device-1", name: "Alpha Watch"),
            DeviceInfo(deviceId: "device-2", name: "Zeta Watch"),
        ])
    }

    // MARK: - Coarse import operation (A6 protocol surface)

    @Test
    func importFileParsesPersistsToDevice() async throws {
        let fixture = try makeFixture()
        let device = DeviceInfo(deviceId: "device-1", name: "Test Watch")

        let result = await fixture.service.importFile(
            data: [UInt8](try decodeFixture(Self.monitoringFitBase64)),
            fileType: .monitorDaily,
            to: device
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
    }

    @Test
    func importFileWithoutDevicePersistsStandalone() async throws {
        let fixture = try makeFixture()

        let result = await fixture.service.importFile(
            data: [UInt8](try decodeFixture(Self.monitoringFitBase64)),
            fileType: .monitorDaily,
            to: nil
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
            data: try activityFitData(),
            fileType: .ecg,
            to: DeviceInfo(deviceId: "device-1", name: "Test Watch")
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
            to: DeviceInfo(deviceId: "device-1", name: "Test Watch")
        )

        guard case .failure(let error) = result else {
            Issue.record("expected a parse failure")
            return
        }
        #expect(error == .parseFailed)
    }
}
