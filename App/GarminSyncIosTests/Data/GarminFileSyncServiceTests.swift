import Combine
import Foundation
import GarminProtobuf
import Testing
@testable import GarminCore
@testable import GarminSyncIos

@MainActor
struct GarminFileSyncServiceTests {
    @Test
    func requestFileListDoesNotCrashWithoutCommunicator() {
        let repository = BLEGarminRepository(createCentral: false)
        let service = GarminFileSyncService(bleRepository: repository)

        service.requestFileList()

        #expect(service.syncStateSubject.value == .idle)
    }

    @Test
    func resetClearsState() {
        let repository = BLEGarminRepository(createCentral: false)
        let service = GarminFileSyncService(bleRepository: repository)
        service.requestFileList()

        service.reset()

        #expect(service.syncStateSubject.value == .idle)
        #expect(service.discoveredFilesSubject.value.isEmpty)
        #expect(service.downloadProgressSubject.value == nil)
    }

    @Test
    func requestFileListTriggersHealthKitAuthOnce() async {
        let repository = BLEGarminRepository(createCentral: false)
        let healthKit = StubHealthKitRepository()
        let service = GarminFileSyncService(bleRepository: repository)
        service.healthKitRepository = healthKit

        service.requestFileList()
        service.requestFileList()

        try? await Task.sleep(nanoseconds: 100_000_000)

        #expect(healthKit.requestAuthorizationCallCount == 1)
    }

    @Test
    func handleGFIDPacketIgnoresInvalidPackets() {
        let repository = BLEGarminRepository(createCentral: false)
        let service = GarminFileSyncService(bleRepository: repository)

        service.handleGFIDPacket([0x00, 0x01, 0x02])

        #expect(service.syncStateSubject.value == .idle)
    }

    @Test
    func parseFailureLeavesItemUnsynced() async {
        let transport = StubCommunicatorTransport()
        let repository = BLEGarminRepository(createCentral: false)
        repository.communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        let service = GarminFileSyncService(bleRepository: repository)
        let handle: UInt32 = 42
        var item = GDI_Proto_FileAccess_ItemReference()
        var dataType = GDI_Proto_FileAccess_DataType()
        dataType.gdxmlString = "fit_type_4"
        item.dataType = dataType
        service.transferHandleToItem[handle] = item

        var events: [FileProcessingEvent] = []
        let cancellable = service.fileProcessingEvents.sink { events.append($0) }

        await service.processDownloadedFile(
            result: FileV2DownloadedData(transferHandle: handle, data: [0x00, 0x01, 0x02, 0x03], success: true),
            handle: handle
        )

        #expect(events.contains { event in
            if case .failed = event {
                return true
            }
            return false
        })
        #expect(transport.writtenData.isEmpty)
        cancellable.cancel()
    }

    @Test
    func discoveredFilesPublisherEmits() {
        let repository = BLEGarminRepository(createCentral: false)
        let service = GarminFileSyncService(bleRepository: repository)
        var received: [GarminSyncFile] = []
        var cancellable: AnyCancellable?
        cancellable = service.discoveredFiles.sink { files in
            received = files
        }

        service.discoveredFilesSubject.send([GarminSyncFile(name: "test")])

        #expect(received.count == 1)
        #expect(received.first?.name == "test")
        cancellable?.cancel()
    }

    @Test
    func sendsCompletionEventWhenHealthKitRepositoryIsNil() async {
        // Without a HealthKit repository every parsed file still completes
        // so the sync pipeline can advance.
        let events = await downloadAndCollectEvents(named: "fit_type_68", data: Self.emptyFitFile)

        #expect(containsCompletionEvent(events))
        #expect(!containsFailedEvent(events))
    }

    @Test
    func exportsHrvSamplesForHrvFile() async {
        let healthKit = StubHealthKitRepository()
        let events = await downloadAndCollectEvents(
            named: "fit_type_68",
            data: Self.hrvFitFile,
            healthKit: healthKit
        )

        #expect(healthKit.exportHrvSampleCallCount == 2)
        #expect(containsCompletionEvent(events))
        #expect(!containsFailedEvent(events))
    }

    @Test
    func exportsWeightSamplesForWeightFile() async {
        let healthKit = StubHealthKitRepository()
        let events = await downloadAndCollectEvents(
            named: "fit_type_9",
            data: Self.weightFitFile,
            healthKit: healthKit
        )

        #expect(healthKit.exportWeightSampleCallCount == 1)
        #expect(containsCompletionEvent(events))
        #expect(!containsFailedEvent(events))
    }

    @Test
    func doesNotExportBloodPressureSamplesForBloodPressureFile() async {
        // Blood pressure export is dropped: the file still completes, but no
        // HealthKit export call is made for its samples.
        let healthKit = StubHealthKitRepository()
        let events = await downloadAndCollectEvents(
            named: "fit_type_14",
            data: Self.bloodPressureFitFile,
            healthKit: healthKit
        )

        #expect(healthKit.exportWeightSampleCallCount == 0)
        #expect(healthKit.exportHrvSampleCallCount == 0)
        #expect(healthKit.exportActivitySampleCallCount == 0)
        #expect(containsCompletionEvent(events))
        #expect(!containsFailedEvent(events))
    }

    @Test
    func sendsFailedEventWithoutCompletionEventWhenHrvExportFails() async {
        let healthKit = StubHealthKitRepository()
        healthKit.shouldThrowError = true
        let events = await downloadAndCollectEvents(
            named: "fit_type_68",
            data: Self.hrvFitFile,
            healthKit: healthKit
        )

        #expect(containsFailedEvent(events))
        #expect(!containsCompletionEvent(events))
    }

    @Test
    func sendsFailedEventWithoutCompletionEventWhenWeightExportFails() async {
        let healthKit = StubHealthKitRepository()
        healthKit.shouldThrowError = true
        let events = await downloadAndCollectEvents(
            named: "fit_type_9",
            data: Self.weightFitFile,
            healthKit: healthKit
        )

        #expect(containsFailedEvent(events))
        #expect(!containsCompletionEvent(events))
    }

    @Test
    func sendsCompletionEventForMonitoringFileWithoutSamples() async {
        let healthKit = StubHealthKitRepository()
        let events = await downloadAndCollectEvents(
            named: "fit_type_32",
            data: Self.emptyFitFile,
            healthKit: healthKit
        )

        #expect(containsCompletionEvent(events))
        #expect(healthKit.exportActivitySampleCallCount == 0)
    }

    @Test
    func sendsCompletionEventAfterSuccessfulHealthKitExport() async {
        let healthKit = StubHealthKitRepository()
        let events = await downloadAndCollectEvents(
            named: "fit_type_32",
            data: Self.monitoringFitFile,
            healthKit: healthKit
        )

        #expect(healthKit.exportActivitySampleCallCount == 1)
        #expect(containsCompletionEvent(events))
        #expect(!containsFailedEvent(events))
    }

    @Test
    func sendsFailedEventWithoutCompletionEventWhenHealthKitExportFails() async {
        let healthKit = StubHealthKitRepository()
        healthKit.shouldThrowError = true
        let events = await downloadAndCollectEvents(
            named: "fit_type_32",
            data: Self.monitoringFitFile,
            healthKit: healthKit
        )

        #expect(containsFailedEvent(events))
        #expect(!containsCompletionEvent(events))
    }

    @Test
    func sendsCompletionEventForFileWithoutTypedParser() async {
        // Workout files have no typed parser; the bytes are discarded after
        // the item is marked synced, which still counts as processed.
        let events = await downloadAndCollectEvents(named: "fit_type_5", data: Self.emptyFitFile)

        #expect(containsCompletionEvent(events))
        #expect(!containsFailedEvent(events))
    }

    @Test
    func sendsCompletionEventForUnknownFileType() async {
        let events = await downloadAndCollectEvents(named: "NOT_A_KNOWN_TYPE", data: Self.emptyFitFile)

        #expect(containsCompletionEvent(events))
        #expect(!containsFailedEvent(events))
    }

    /// Minimal valid FIT file: header plus CRC, no data messages.
    private static let emptyFitFile: [UInt8] = [
        14, 32, 231, 82, 0, 0, 0, 0, 46, 70, 73, 84, 204, 106, 0, 0,
    ]

    /// FIT file containing one monitoring sample with a timestamp.
    private static let monitoringFitFile: [UInt8] = [
        14, 32, 231, 82, 18, 0, 0, 0, 46, 70, 73, 84, 76, 191, 64, 0, 0, 55, 0, 2, 253, 4, 134, 27, 1, 2, 0,
        16, 14, 0, 0, 70, 39, 176,
    ]

    /// FIT file containing two HRV value samples (50 ms and 45 ms).
    private static let hrvFitFile: [UInt8] = [
        14, 32, 231, 82, 26, 0, 0, 0, 46, 70, 73, 84,
        77, 25, 64, 0, 0, 115, 1, 2, 253, 4, 134, 0,
        2, 132, 0, 16, 14, 0, 0, 0, 25, 0, 76, 14,
        0, 0, 128, 22, 68, 155,
    ]

    /// FIT file containing one weight sample (75.5 kg, 18% fat, 22.5 BMI).
    private static let weightFitFile: [UInt8] = [
        14, 32, 231, 82, 29, 0, 0, 0, 46, 70, 73, 84,
        12, 255, 64, 0, 0, 30, 0, 4, 253, 4, 134, 0,
        2, 132, 1, 2, 132, 13, 2, 132, 0, 16, 14, 0,
        0, 126, 29, 8, 7, 225, 0, 248, 164,
    ]

    /// FIT file containing one blood pressure sample (120/80 mmHg).
    private static let bloodPressureFitFile: [UInt8] = [
        14, 32, 231, 82, 24, 0, 0, 0, 46, 70, 73, 84,
        204, 192, 64, 0, 0, 51, 0, 3, 253, 4, 134, 0,
        2, 132, 1, 2, 132, 0, 16, 14, 0, 0, 120, 0,
        80, 0, 249, 161,
    ]

    /// Downloads one item through `processDownloadedFile` and collects the
    /// emitted file processing events.
    private func downloadAndCollectEvents(
        named typeName: String,
        data: [UInt8],
        healthKit: (any HealthKitRepository)? = nil
    ) async -> [FileProcessingEvent] {
        let repository = BLEGarminRepository(createCentral: false)
        let service = GarminFileSyncService(bleRepository: repository)
        service.healthKitRepository = healthKit
        let handle: UInt32 = 42
        var item = GDI_Proto_FileAccess_ItemReference()
        var dataType = GDI_Proto_FileAccess_DataType()
        dataType.gdxmlString = typeName
        item.dataType = dataType
        service.transferHandleToItem[handle] = item

        var events: [FileProcessingEvent] = []
        let cancellable = service.fileProcessingEvents.sink { events.append($0) }
        await service.processDownloadedFile(
            result: FileV2DownloadedData(transferHandle: handle, data: data, success: true),
            handle: handle
        )
        cancellable.cancel()
        return events
    }

    private func containsCompletionEvent(_ events: [FileProcessingEvent]) -> Bool {
        events.contains { event in
            if case .exportedToHealthKit = event { return true }
            return false
        }
    }

    private func containsFailedEvent(_ events: [FileProcessingEvent]) -> Bool {
        events.contains { event in
            if case .failed = event { return true }
            return false
        }
    }
}
