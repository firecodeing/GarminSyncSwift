#if canImport(SwiftData)
import Foundation
import Testing
@testable import GarminCore
@testable import GarminSyncIos

@MainActor
struct FitImportViewModelTests {
    /// Minimal FIT files produced with the FIT SDK encoder: an activity
    /// file (file_id only), a monitoring file (file_id + one monitoring
    /// message with a timestamp), and a readable file with no file_id type.
    private static let activityFitBase64 = "DiDnUgsAAAAuRklUjdlAAAAAAAEAAQAABFQv"
    private static let monitoringFitBase64 = "DiDnUhkAAAAuRklUDQxAAAAAAAEAAQAAD0AAADcAAf0EhgAARsMjuN8="
    private static let noTypeFitBase64 = "DiDnUgcAAAAuRklUjYxAAAAAAAAAQcQ="
    private static let healthKitToggleKey = "exportImportedFitToHealthKit"

    private final class ReloadStatsBox: @unchecked Sendable {
        private let lock = NSLock()
        private var count = 0

        func increment() {
            lock.lock()
            count += 1
            lock.unlock()
        }

        var value: Int {
            lock.lock()
            defer { lock.unlock() }
            return count
        }
    }

    private struct Fixture {
        let sut: FitImportViewModel
        let persistence: GarminSyncPersistenceRepositoryMock
        let healthKit: HealthKitRepositoryMock
        let reloadBox: ReloadStatsBox
    }

    private func makeFixture(
        isRegistered: Bool = false,
        lastConnectedDeviceId: UUID? = nil,
        connectedDevice: GarminDevice? = nil,
        knownDevices: [DeviceInfo] = [],
        maxFileSizeBytes: Int = FitFileImportService.maxFileSizeBytes
    ) -> Fixture {
        let persistence = GarminSyncPersistenceRepositoryMock()
        persistence.knownDevicesDeviceInfoReturnValue = knownDevices
        let registration = DeviceRegistrationRepositoryMock()
        registration.underlyingIsDeviceRegistered = isRegistered
        registration.lastConnectedDeviceId = lastConnectedDeviceId
        let devices = GarminDeviceRepositoryMock()
        devices.currentConnectedDevice = connectedDevice
        let healthKit = HealthKitRepositoryMock()
        let service = FitFileImportService(
            persistence: persistence,
            registrationStore: registration,
            deviceRepository: devices,
            healthKitRepository: healthKit,
            maxFileSizeBytes: maxFileSizeBytes
        )
        let reloadBox = ReloadStatsBox()
        let sut = FitImportViewModel(service: service, reloadStats: { reloadBox.increment() })
        return Fixture(sut: sut, persistence: persistence, healthKit: healthKit, reloadBox: reloadBox)
    }

    private func writeTempFile(_ base64: String, named name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("fit-import-vm-tests-\(name).fit")
        try Data(base64Encoded: base64)!.write(to: url)
        return url
    }

    private func resetHealthKitToggle() {
        UserDefaults.standard.removeObject(forKey: Self.healthKitToggleKey)
    }

    // MARK: - File picker closures (AC2)

    @Test
    func filePickerCompletionImportsAndSucceeds() async throws {
        let id = UUID()
        let fixture = makeFixture(isRegistered: true, lastConnectedDeviceId: id)
        fixture.sut.exportToHealthKit = true
        defer { resetHealthKitToggle() }
        let url = try writeTempFile(Self.activityFitBase64, named: "vm-activity")
        defer { try? FileManager.default.removeItem(at: url) }

        fixture.sut.filePickerDidFinish(with: .success([url]))

        #expect(await waitUntil { fixture.sut.state == .succeeded })
        #expect(
            fixture.persistence
                .persistResultFitParseResultDeviceIdStringDeviceNameStringVoidReceivedArguments?.deviceId
                == id.uuidString
        )
        #expect(fixture.reloadBox.value == 1)
        // The toggle defaults on: HealthKit authorization is requested
        // before the (best-effort) export.
        #expect(fixture.healthKit.requestAuthorizationVoidCallsCount == 1)
    }

    @Test
    func filePickerFailureShowsError() {
        let fixture = makeFixture()

        fixture.sut.filePickerDidFinish(with: .failure(TestError.pickFailed))

        #expect(fixture.sut.state == .failed(.filePickerFailed))
    }

    @Test
    func filePickerCancellationReturnsToIdleWithoutImport() {
        let fixture = makeFixture()

        fixture.sut.chooseFile()
        #expect(fixture.sut.state == .pickingFile)
        #expect(fixture.sut.isImportFilePickerPresented)

        fixture.sut.filePickerDidCancel()

        #expect(fixture.sut.state == .idle)
        #expect(fixture.persistence.persistResultFitParseResultDeviceIdStringDeviceNameStringVoidCallsCount == 0)
        #expect(fixture.persistence.persistStandaloneResultFitParseResultVoidCallsCount == 0)
    }

    // MARK: - Loading errors (AC7, AC12)

    @Test
    func invalidFileShowsNotValidFitError() async throws {
        let fixture = makeFixture()
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("fit-import-vm-tests-garbage.fit")
        try Data([0, 1, 2, 3, 4, 5]).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }

        fixture.sut.filePickerDidFinish(with: .success([url]))

        #expect(await waitUntil { fixture.sut.state == .failed(.notValidFitFile) })
        #expect(fixture.persistence.persistResultFitParseResultDeviceIdStringDeviceNameStringVoidCallsCount == 0)
    }

    @Test
    func oversizedFileShowsTooLargeError() async throws {
        let fixture = makeFixture(maxFileSizeBytes: 10)
        let url = try writeTempFile(Self.activityFitBase64, named: "vm-oversized")
        defer { try? FileManager.default.removeItem(at: url) }

        fixture.sut.filePickerDidFinish(with: .success([url]))

        #expect(await waitUntil { fixture.sut.state == .failed(.fileTooLarge) })
        #expect(fixture.persistence.persistResultFitParseResultDeviceIdStringDeviceNameStringVoidCallsCount == 0)
    }

    // MARK: - Manual type picker (AC4)

    @Test
    func everyTypePickerOptionHasATypedParser() throws {
        let data = [UInt8](Data(base64Encoded: Self.activityFitBase64)!)
        for option in FitImportTypePicker.options {
            let result = try FitParserRegistry.parse(data, fileType: option.fileType)
            #expect(result != nil, "option \(option.id) must have a typed parser")
        }
    }

    @Test
    func undetectableTypePresentsTypePicker() async throws {
        let fixture = makeFixture()
        let url = try writeTempFile(Self.noTypeFitBase64, named: "vm-no-type")
        defer { try? FileManager.default.removeItem(at: url) }

        fixture.sut.filePickerDidFinish(with: .success([url]))

        #expect(await waitUntil { fixture.sut.state == .awaitingTypeSelection })
        #expect(fixture.sut.isTypePickerPresented)
    }

    @Test
    func typePickerSelectionImportsWithChosenType() async throws {
        let id = UUID()
        let fixture = makeFixture(isRegistered: true, lastConnectedDeviceId: id)
        fixture.sut.exportToHealthKit = false
        defer { resetHealthKitToggle() }
        let url = try writeTempFile(Self.noTypeFitBase64, named: "vm-no-type-select")
        defer { try? FileManager.default.removeItem(at: url) }

        fixture.sut.filePickerDidFinish(with: .success([url]))
        #expect(await waitUntil { fixture.sut.state == .awaitingTypeSelection })

        fixture.sut.typePickerDidSelect(.activity)

        #expect(await waitUntil { fixture.sut.state == .succeeded })
        #expect(
            fixture.persistence
                .persistResultFitParseResultDeviceIdStringDeviceNameStringVoidReceivedArguments?.deviceId
                == id.uuidString
        )
    }

    @Test
    func typePickerCancellationPerformsNoImport() async throws {
        let fixture = makeFixture()
        let url = try writeTempFile(Self.noTypeFitBase64, named: "vm-no-type-cancel")
        defer { try? FileManager.default.removeItem(at: url) }

        fixture.sut.filePickerDidFinish(with: .success([url]))
        #expect(await waitUntil { fixture.sut.state == .awaitingTypeSelection })

        fixture.sut.typePickerDidCancel()

        #expect(fixture.sut.state == .idle)
        #expect(fixture.persistence.persistResultFitParseResultDeviceIdStringDeviceNameStringVoidCallsCount == 0)
        #expect(fixture.persistence.persistStandaloneResultFitParseResultVoidCallsCount == 0)
    }

    // MARK: - Device picker (AC5, AC11)

    @Test
    func noDevicePresentsDevicePickerWithStoredDevices() async throws {
        let stored = [DeviceInfo(deviceId: "device-1", name: "Stored Watch")]
        let fixture = makeFixture(knownDevices: stored)
        let url = try writeTempFile(Self.activityFitBase64, named: "vm-no-device")
        defer { try? FileManager.default.removeItem(at: url) }

        fixture.sut.filePickerDidFinish(with: .success([url]))

        #expect(await waitUntil { fixture.sut.state == .awaitingDeviceSelection })
        #expect(fixture.sut.isDevicePickerPresented)
        #expect(fixture.sut.knownDevices == stored)
    }

    @Test
    func deviceSelectionPersistsToSelectedDevice() async throws {
        let stored = DeviceInfo(deviceId: "device-1", name: "Stored Watch")
        let fixture = makeFixture(knownDevices: [stored])
        fixture.sut.exportToHealthKit = false
        defer { resetHealthKitToggle() }
        let url = try writeTempFile(Self.activityFitBase64, named: "vm-device-select")
        defer { try? FileManager.default.removeItem(at: url) }

        fixture.sut.filePickerDidFinish(with: .success([url]))
        #expect(await waitUntil { fixture.sut.state == .awaitingDeviceSelection })

        fixture.sut.devicePickerDidSelect(stored)

        #expect(await waitUntil { fixture.sut.state == .succeeded })
        #expect(
            fixture.persistence
                .persistResultFitParseResultDeviceIdStringDeviceNameStringVoidReceivedArguments?.deviceId
                == "device-1"
        )
        #expect(fixture.persistence.persistStandaloneResultFitParseResultVoidCallsCount == 0)
    }

    @Test
    func noDeviceChoicePersistsStandalone() async throws {
        let fixture = makeFixture(knownDevices: [DeviceInfo(deviceId: "device-1", name: "Stored Watch")])
        fixture.sut.exportToHealthKit = false
        defer { resetHealthKitToggle() }
        let url = try writeTempFile(Self.activityFitBase64, named: "vm-no-device-choice")
        defer { try? FileManager.default.removeItem(at: url) }

        fixture.sut.filePickerDidFinish(with: .success([url]))
        #expect(await waitUntil { fixture.sut.state == .awaitingDeviceSelection })

        fixture.sut.devicePickerDidSelect(nil)

        #expect(await waitUntil { fixture.sut.state == .succeeded })
        #expect(fixture.persistence.persistStandaloneResultFitParseResultVoidCallsCount == 1)
        #expect(fixture.persistence.persistResultFitParseResultDeviceIdStringDeviceNameStringVoidCallsCount == 0)
    }

    @Test
    func devicePickerCancellationPerformsNoImport() async throws {
        let fixture = makeFixture(knownDevices: [DeviceInfo(deviceId: "device-1", name: "Stored Watch")])
        let url = try writeTempFile(Self.activityFitBase64, named: "vm-device-cancel")
        defer { try? FileManager.default.removeItem(at: url) }

        fixture.sut.filePickerDidFinish(with: .success([url]))
        #expect(await waitUntil { fixture.sut.state == .awaitingDeviceSelection })

        fixture.sut.devicePickerDidCancel()

        #expect(fixture.sut.state == .idle)
        #expect(fixture.persistence.persistResultFitParseResultDeviceIdStringDeviceNameStringVoidCallsCount == 0)
        #expect(fixture.persistence.persistStandaloneResultFitParseResultVoidCallsCount == 0)
    }

    // MARK: - Save failure (AC9)

    @Test
    func saveFailureShowsError() async throws {
        let id = UUID()
        let fixture = makeFixture(isRegistered: true, lastConnectedDeviceId: id)
        fixture.persistence
            .persistResultFitParseResultDeviceIdStringDeviceNameStringVoidThrowableError = TestError.saveFailed
        let url = try writeTempFile(Self.activityFitBase64, named: "vm-save-failure")
        defer { try? FileManager.default.removeItem(at: url) }

        fixture.sut.filePickerDidFinish(with: .success([url]))

        #expect(await waitUntil { fixture.sut.state == .failed(.saveFailed) })
        #expect(fixture.reloadBox.value == 0)
    }

    // MARK: - HealthKit export toggle (AC13)

    @Test
    func healthKitExportRunsWhenToggleEnabled() async throws {
        let id = UUID()
        let fixture = makeFixture(isRegistered: true, lastConnectedDeviceId: id)
        fixture.sut.exportToHealthKit = true
        defer { resetHealthKitToggle() }
        let url = try writeTempFile(Self.monitoringFitBase64, named: "vm-monitoring")
        defer { try? FileManager.default.removeItem(at: url) }

        fixture.sut.filePickerDidFinish(with: .success([url]))

        #expect(await waitUntil { fixture.sut.state == .succeeded })
        #expect(fixture.healthKit.requestAuthorizationVoidCallsCount == 1)
        #expect(
            fixture.healthKit
                .exportActivitySampleTimestampDateHeartRateIntCaloriesDoubleStepsIntDistanceDoubleActiveTimeDoubleVoidCallsCount
                == 1
        )
    }

    @Test
    func healthKitExportSkippedWhenToggleDisabled() async throws {
        let id = UUID()
        let fixture = makeFixture(isRegistered: true, lastConnectedDeviceId: id)
        fixture.sut.exportToHealthKit = false
        defer { resetHealthKitToggle() }
        let url = try writeTempFile(Self.monitoringFitBase64, named: "vm-monitoring-toggle-off")
        defer { try? FileManager.default.removeItem(at: url) }

        fixture.sut.filePickerDidFinish(with: .success([url]))

        #expect(await waitUntil { fixture.sut.state == .succeeded })
        #expect(fixture.healthKit.requestAuthorizationVoidCallsCount == 0)
        #expect(
            fixture.healthKit
                .exportActivitySampleTimestampDateHeartRateIntCaloriesDoubleStepsIntDistanceDoubleActiveTimeDoubleVoidCallsCount
                == 0
        )
    }

    @Test
    func healthKitExportFailureDoesNotFailImport() async throws {
        let id = UUID()
        let fixture = makeFixture(isRegistered: true, lastConnectedDeviceId: id)
        fixture.sut.exportToHealthKit = true
        defer { resetHealthKitToggle() }
        fixture.healthKit
            .exportActivitySampleTimestampDateHeartRateIntCaloriesDoubleStepsIntDistanceDoubleActiveTimeDoubleVoidThrowableError
            = TestError.exportFailed
        let url = try writeTempFile(Self.monitoringFitBase64, named: "vm-export-failure")
        defer { try? FileManager.default.removeItem(at: url) }

        fixture.sut.filePickerDidFinish(with: .success([url]))

        // Persistence already succeeded, so the export failure is log-only
        // and the import is still reported as succeeded.
        #expect(await waitUntil { fixture.sut.state == .succeeded })
        #expect(fixture.reloadBox.value == 1)
    }

    private enum TestError: Error {
        case pickFailed
        case saveFailed
        case exportFailed
    }
}
#endif
