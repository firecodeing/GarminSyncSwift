import Foundation
import Testing
@testable import Data
@testable import Domain
@testable import GarminCore
@testable import Presentation

/// Bytes standing in for a picked file: the repository is mocked, so the
/// view model tests never parse them. File-scope (nonisolated) so default
/// arguments of the @MainActor test struct can reference it.
private enum FitImportViewModelTestData {
    static let pickedBytes: [UInt8] = [0x0E, 0x10, 0x01, 0x00]
}

@MainActor
struct FitImportViewModelTests {
    /// Minimal FIT file produced with the FIT SDK encoder (a `file_id`
    /// message only, declaring the activity type) — used by the
    /// typed-parser option check below.
    private static let activityFitBase64 = "DiDnUgsAAAAuRklUjdlAAAAAAAEAAQAABFQv"
    private static let healthKitToggleKey = "exportImportedFitToHealthKit"
    private static let fakeURL = URL(fileURLWithPath: "/tmp/fit-import-vm-tests.fit")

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
        let repository: FitFileImportRepositoryMock
        let reloadBox: ReloadStatsBox

        var validateCallsCount: Int {
            repository
                .validateImportDataUInt8FileTypeGarminSyncFileTypeResultVoidFitImportErrorCallsCount
        }

        var resolveDeviceCallsCount: Int {
            repository.resolveDeviceImportDeviceResolutionCallsCount
        }

        var importCallsCount: Int {
            repository
                .importFileDataUInt8FileTypeGarminSyncFileTypeToDeviceDeviceInfoHealthKitEnabledBoolResultVoidFitImportErrorCallsCount
        }

        var lastImportArguments:
            (data: [UInt8], fileType: GarminSyncFileType, device: DeviceInfo?, healthKitEnabled: Bool)?
        {
            repository
                .importFileDataUInt8FileTypeGarminSyncFileTypeToDeviceDeviceInfoHealthKitEnabledBoolResultVoidFitImportErrorReceivedArguments
        }
    }

    private func makeFixture(
        loadResult: Result<PickedFitFile, FitImportError> = .success(
            PickedFitFile(data: FitImportViewModelTestData.pickedBytes, detectedType: .activity)
        ),
        validateResult: Result<Void, FitImportError> = .success(()),
        resolution: ImportDeviceResolution = .chooseDevice,
        knownDevices: [DeviceInfo] = [],
        importResult: Result<Void, FitImportError> = .success(())
    ) -> Fixture {
        let repository = FitFileImportRepositoryMock()
        repository.loadPickedFileUrlURLResultPickedFitFileFitImportErrorReturnValue = loadResult
        repository
            .validateImportDataUInt8FileTypeGarminSyncFileTypeResultVoidFitImportErrorReturnValue = validateResult
        repository.resolveDeviceImportDeviceResolutionReturnValue = resolution
        repository.knownDevicesDeviceInfoReturnValue = knownDevices
        repository
            .importFileDataUInt8FileTypeGarminSyncFileTypeToDeviceDeviceInfoHealthKitEnabledBoolResultVoidFitImportErrorReturnValue
            = importResult
        let reloadBox = ReloadStatsBox()
        let sut = FitImportViewModel(
            useCase: FitImportUseCase(repository: repository),
            reloadStats: { reloadBox.increment() }
        )
        return Fixture(sut: sut, repository: repository, reloadBox: reloadBox)
    }

    private func resetHealthKitToggle() {
        UserDefaults.standard.removeObject(forKey: Self.healthKitToggleKey)
    }

    // MARK: - File picker closures (AC2)

    @Test
    func filePickerCompletionImportsAndSucceeds() async {
        let device = DeviceInfo(deviceId: "device-1", name: "Test Watch")
        let fixture = makeFixture(resolution: .device(device))
        fixture.sut.exportToHealthKit = true
        defer { resetHealthKitToggle() }

        fixture.sut.filePickerDidFinish(with: .success([Self.fakeURL]))

        #expect(await waitUntil { fixture.sut.state == .succeeded })
        // The coarse import ran with the detected Domain type and the
        // resolved device; the parsed result never left the Data layer.
        #expect(fixture.lastImportArguments?.data == FitImportViewModelTestData.pickedBytes)
        #expect(fixture.lastImportArguments?.fileType == .activity)
        #expect(fixture.lastImportArguments?.device == device)
        #expect(fixture.lastImportArguments?.healthKitEnabled == true)
        #expect(fixture.reloadBox.value == 1)
    }

    @Test
    func filePickerFailureShowsError() {
        let fixture = makeFixture()

        fixture.sut.filePickerDidFinish(with: .failure(TestError.pickFailed))

        #expect(fixture.sut.state == .failed(.filePickerFailed))
    }

    // MARK: - Multi-file batches

    @Test
    func multipleFilesImportSequentiallyAndReloadOnce() async {
        let device = DeviceInfo(deviceId: "device-1", name: "Test Watch")
        let fixture = makeFixture(resolution: .device(device))

        fixture.sut.filePickerDidFinish(
            with: .success([Self.fakeURL, Self.fakeURL, Self.fakeURL])
        )

        #expect(await waitUntil { fixture.sut.state == .succeeded })
        #expect(fixture.importCallsCount == 3)
        #expect(fixture.reloadBox.value == 1)
        #expect(fixture.sut.successMessage == String(localized: "The FIT files were imported."))
    }

    @Test
    func deviceIsResolvedOnceForTheWholeBatch() async {
        let stored = DeviceInfo(deviceId: "device-1", name: "Stored Watch")
        let fixture = makeFixture(knownDevices: [stored])

        fixture.sut.filePickerDidFinish(with: .success([Self.fakeURL, Self.fakeURL]))
        #expect(await waitUntil { fixture.sut.state == .awaitingDeviceSelection })
        #expect(fixture.resolveDeviceCallsCount == 1)

        fixture.sut.devicePickerDidSelect(stored)

        #expect(await waitUntil { fixture.sut.state == .succeeded })
        #expect(fixture.resolveDeviceCallsCount == 1)
        #expect(fixture.importCallsCount == 2)
        let devices = fixture.repository
            .importFileDataUInt8FileTypeGarminSyncFileTypeToDeviceDeviceInfoHealthKitEnabledBoolResultVoidFitImportErrorReceivedInvocations
            .map(\.device)
        #expect(devices == [stored, stored])
    }

    @Test
    func failureMidBatchContinuesWithTheRemainingFiles() async {
        let device = DeviceInfo(deviceId: "device-1", name: "Test Watch")
        // The mock fails every import: file 1 fails inline, file 2 runs
        // anyway — a bad file never stops the batch.
        let fixture = makeFixture(resolution: .device(device), importResult: .failure(.saveFailed))

        fixture.sut.filePickerDidFinish(with: .success([Self.fakeURL, Self.fakeURL]))

        // Both files ran and both failed: the batch ends with the error
        // alert naming the first failure.
        #expect(await waitUntil { fixture.sut.state == .failed(.saveFailed) })
        #expect(fixture.importCallsCount == 2)
        #expect(fixture.reloadBox.value == 0)
        #expect(fixture.sut.fileStatuses.count == 2)
        #expect(fixture.sut.fileStatuses.allSatisfy {
            if case .failed(.saveFailed) = $0.progress { return true }
            return false
        })
    }

    @Test
    func partialBatchShowsInlineFailuresAndSucceeds() async {
        // The first file fails, the second succeeds: the batch continues
        // past the failure, the list marks each outcome inline, and the
        // completion alert names how many made it.
        let repository = FlakyImportRepository(importResults: [.failure(.parseFailed), .success(())])
        let reloadBox = ReloadStatsBox()
        let sut = FitImportViewModel(
            useCase: FitImportUseCase(repository: repository),
            reloadStats: { reloadBox.increment() }
        )

        sut.filePickerDidFinish(with: .success([Self.fakeURL, Self.fakeURL]))

        #expect(await waitUntil { sut.state == .succeeded })
        #expect(sut.fileStatuses[0].progress == .failed(.parseFailed))
        #expect(sut.fileStatuses[1].progress == .succeeded)
        #expect(
            sut.successMessage
                == String(format: NSLocalizedString("Imported %d of %d files.", comment: ""), 1, 2)
        )
        #expect(reloadBox.value == 1)
    }

    /// Repository double whose `importFile` returns one queued result per
    /// call, so a batch can mix failures and successes.
    private final class FlakyImportRepository: FitFileImportRepository, @unchecked Sendable {
        private let lock = NSLock()
        private var importResults: [Result<Void, FitImportError>]

        init(importResults: [Result<Void, FitImportError>]) {
            self.importResults = importResults
        }

        public func loadPickedFile(url: URL) async -> Result<PickedFitFile, FitImportError> {
            .success(PickedFitFile(data: FitImportViewModelTestData.pickedBytes, detectedType: .activity))
        }

        public func resolveDevice() async -> ImportDeviceResolution {
            .device(DeviceInfo(deviceId: "device-1", name: "Test Watch"))
        }

        public func validateImport(
            data: [UInt8],
            fileType: GarminSyncFileType
        ) async -> Result<Void, FitImportError> {
            .success(())
        }

        public func knownDevices() async -> [DeviceInfo] { [] }

        public func importFile(
            data: [UInt8],
            fileType: GarminSyncFileType,
            to device: DeviceInfo?,
            healthKitEnabled: Bool
        ) async -> Result<Void, FitImportError> {
            lock.lock()
            defer { lock.unlock() }
            guard importResults.count > 1 else {
                return importResults.first ?? .success(())
            }
            return importResults.removeFirst()
        }
    }

    @Test
    func batchStatusTextCountsThroughTheFiles() async {
        let fixture = makeFixture(
            loadResult: .success(PickedFitFile(data: FitImportViewModelTestData.pickedBytes, detectedType: nil))
        )

        fixture.sut.filePickerDidFinish(with: .success([Self.fakeURL, Self.fakeURL]))
        #expect(await waitUntil { fixture.sut.state == .awaitingTypeSelection })

        // The first of two files is waiting for its type: the status line
        // counts 1 of 2.
        #expect(
            fixture.sut.importingStatusText
                == String(format: NSLocalizedString("Importing file %d of %d…", comment: ""), 1, 2)
        )

        fixture.sut.typePickerDidCancel()

        #expect(fixture.sut.state == .idle)
        #expect(fixture.importCallsCount == 0)
    }

    @Test
    func filePickerCancellationReturnsToIdleWithoutImport() {
        let fixture = makeFixture()

        fixture.sut.chooseFile()
        #expect(fixture.sut.state == .pickingFile)
        #expect(fixture.sut.isImportFilePickerPresented)

        fixture.sut.filePickerDidCancel()

        #expect(fixture.sut.state == .idle)
        #expect(fixture.importCallsCount == 0)
    }

    // MARK: - Loading errors (AC7, AC12)

    @Test
    func invalidFileShowsNotValidFitError() async {
        let fixture = makeFixture(loadResult: .failure(.notValidFitFile))

        fixture.sut.filePickerDidFinish(with: .success([Self.fakeURL]))

        #expect(await waitUntil { fixture.sut.state == .failed(.notValidFitFile) })
        #expect(fixture.importCallsCount == 0)
    }

    @Test
    func oversizedFileShowsTooLargeError() async {
        let fixture = makeFixture(loadResult: .failure(.fileTooLarge))

        fixture.sut.filePickerDidFinish(with: .success([Self.fakeURL]))

        #expect(await waitUntil { fixture.sut.state == .failed(.fileTooLarge) })
        #expect(fixture.importCallsCount == 0)
    }

    // MARK: - Parse validation (parse error before the device picker)

    @Test
    func parseFailureSurfacesBeforeDevicePicker() async {
        let fixture = makeFixture(validateResult: .failure(.parseFailed))

        fixture.sut.filePickerDidFinish(with: .success([Self.fakeURL]))

        #expect(await waitUntil { fixture.sut.state == .failed(.parseFailed) })
        // The device resolution is never invoked: the parse error surfaces
        // without the device picker appearing first.
        #expect(fixture.validateCallsCount == 1)
        #expect(fixture.resolveDeviceCallsCount == 0)
        #expect(fixture.importCallsCount == 0)
        #expect(fixture.sut.isDevicePickerPresented == false)
    }

    @Test
    func typePickerSelectionValidatesBeforeDevicePicker() async {
        let fixture = makeFixture(
            loadResult: .success(PickedFitFile(data: FitImportViewModelTestData.pickedBytes, detectedType: nil)),
            validateResult: .failure(.parseFailed)
        )

        fixture.sut.filePickerDidFinish(with: .success([Self.fakeURL]))
        #expect(await waitUntil { fixture.sut.state == .awaitingTypeSelection })

        fixture.sut.typePickerDidSelect(.activity)

        #expect(await waitUntil { fixture.sut.state == .failed(.parseFailed) })
        #expect(fixture.validateCallsCount == 1)
        #expect(fixture.resolveDeviceCallsCount == 0)
        #expect(fixture.importCallsCount == 0)
        #expect(fixture.sut.isDevicePickerPresented == false)
    }

    // MARK: - Manual type picker (AC4)

    @Test
    func everyTypePickerOptionHasATypedParser() throws {
        let data = [UInt8](Foundation.Data(base64Encoded: Self.activityFitBase64)!)
        for option in FitImportTypePicker.options {
            guard let coreType = GarminSyncFileTypeMapper.toCore(option.fileType) else {
                Issue.record("option \(option.id) must map to a protocol file type")
                continue
            }
            let result = try FitParserRegistry.parse(data, fileType: coreType)
            #expect(result != nil, "option \(option.id) must have a typed parser")
        }
    }

    @Test
    func undetectableTypePresentsTypePicker() async {
        let fixture = makeFixture(
            loadResult: .success(PickedFitFile(data: FitImportViewModelTestData.pickedBytes, detectedType: nil))
        )

        fixture.sut.filePickerDidFinish(with: .success([Self.fakeURL]))

        #expect(await waitUntil { fixture.sut.state == .awaitingTypeSelection })
        #expect(fixture.sut.isTypePickerPresented)
    }

    @Test
    func typePickerSelectionImportsWithChosenType() async {
        let device = DeviceInfo(deviceId: "device-1", name: "Test Watch")
        let fixture = makeFixture(
            loadResult: .success(PickedFitFile(data: FitImportViewModelTestData.pickedBytes, detectedType: nil)),
            resolution: .device(device)
        )
        fixture.sut.exportToHealthKit = false
        defer { resetHealthKitToggle() }

        fixture.sut.filePickerDidFinish(with: .success([Self.fakeURL]))
        #expect(await waitUntil { fixture.sut.state == .awaitingTypeSelection })

        fixture.sut.typePickerDidSelect(.activity)

        #expect(await waitUntil { fixture.sut.state == .succeeded })
        #expect(fixture.lastImportArguments?.fileType == .activity)
        #expect(fixture.lastImportArguments?.device == device)
    }

    @Test
    func typePickerCancellationPerformsNoImport() async {
        let fixture = makeFixture(
            loadResult: .success(PickedFitFile(data: FitImportViewModelTestData.pickedBytes, detectedType: nil))
        )

        fixture.sut.filePickerDidFinish(with: .success([Self.fakeURL]))
        #expect(await waitUntil { fixture.sut.state == .awaitingTypeSelection })

        fixture.sut.typePickerDidCancel()

        #expect(fixture.sut.state == .idle)
        #expect(fixture.importCallsCount == 0)
    }

    // MARK: - Device picker (AC5, AC11)

    @Test
    func noDevicePresentsDevicePickerWithStoredDevices() async {
        let stored = [DeviceInfo(deviceId: "device-1", name: "Stored Watch")]
        let fixture = makeFixture(knownDevices: stored)

        fixture.sut.filePickerDidFinish(with: .success([Self.fakeURL]))

        #expect(await waitUntil { fixture.sut.state == .awaitingDeviceSelection })
        #expect(fixture.sut.isDevicePickerPresented)
        #expect(fixture.sut.knownDevices == stored)
    }

    @Test
    func deviceSelectionPersistsToSelectedDevice() async {
        let stored = DeviceInfo(deviceId: "device-1", name: "Stored Watch")
        let fixture = makeFixture(knownDevices: [stored])
        fixture.sut.exportToHealthKit = false
        defer { resetHealthKitToggle() }

        fixture.sut.filePickerDidFinish(with: .success([Self.fakeURL]))
        #expect(await waitUntil { fixture.sut.state == .awaitingDeviceSelection })

        fixture.sut.devicePickerDidSelect(stored)

        #expect(await waitUntil { fixture.sut.state == .succeeded })
        #expect(fixture.lastImportArguments?.device == stored)
    }

    @Test
    func noDeviceChoiceImportsStandalone() async {
        let fixture = makeFixture(knownDevices: [DeviceInfo(deviceId: "device-1", name: "Stored Watch")])
        fixture.sut.exportToHealthKit = false
        defer { resetHealthKitToggle() }

        fixture.sut.filePickerDidFinish(with: .success([Self.fakeURL]))
        #expect(await waitUntil { fixture.sut.state == .awaitingDeviceSelection })

        fixture.sut.devicePickerDidSelect(nil)

        #expect(await waitUntil { fixture.sut.state == .succeeded })
        #expect(fixture.lastImportArguments?.device == nil)
    }

    @Test
    func devicePickerCancellationPerformsNoImport() async {
        let fixture = makeFixture(knownDevices: [DeviceInfo(deviceId: "device-1", name: "Stored Watch")])

        fixture.sut.filePickerDidFinish(with: .success([Self.fakeURL]))
        #expect(await waitUntil { fixture.sut.state == .awaitingDeviceSelection })

        fixture.sut.devicePickerDidCancel()

        #expect(fixture.sut.state == .idle)
        #expect(fixture.importCallsCount == 0)
    }

    // MARK: - Save failure (AC9)

    @Test
    func saveFailureShowsError() async {
        let device = DeviceInfo(deviceId: "device-1", name: "Test Watch")
        let fixture = makeFixture(resolution: .device(device), importResult: .failure(.saveFailed))

        fixture.sut.filePickerDidFinish(with: .success([Self.fakeURL]))

        #expect(await waitUntil { fixture.sut.state == .failed(.saveFailed) })
        #expect(fixture.reloadBox.value == 0)
    }

    // MARK: - HealthKit export toggle (AC13)

    @Test
    func healthKitExportToggleEnabledIsPassedToImport() async {
        let device = DeviceInfo(deviceId: "device-1", name: "Test Watch")
        let fixture = makeFixture(resolution: .device(device))
        fixture.sut.exportToHealthKit = true
        defer { resetHealthKitToggle() }

        fixture.sut.filePickerDidFinish(with: .success([Self.fakeURL]))

        #expect(await waitUntil { fixture.sut.state == .succeeded })
        #expect(fixture.lastImportArguments?.healthKitEnabled == true)
    }

    @Test
    func healthKitExportToggleDisabledIsPassedToImport() async {
        let device = DeviceInfo(deviceId: "device-1", name: "Test Watch")
        let fixture = makeFixture(resolution: .device(device))
        fixture.sut.exportToHealthKit = false
        defer { resetHealthKitToggle() }

        fixture.sut.filePickerDidFinish(with: .success([Self.fakeURL]))

        #expect(await waitUntil { fixture.sut.state == .succeeded })
        #expect(fixture.lastImportArguments?.healthKitEnabled == false)
    }

    private enum TestError: Error {
        case pickFailed
    }
}
