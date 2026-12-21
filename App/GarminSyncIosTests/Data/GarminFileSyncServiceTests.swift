import Combine
import Foundation
import GarminProtobuf
import Testing
@testable import GarminCore
@testable import GarminSyncIos

private enum TestError: Error {
    case testError
}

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
        let healthKit = HealthKitRepositoryMock()
        let service = GarminFileSyncService(bleRepository: repository)
        service.healthKitRepository = healthKit

        service.requestFileList()
        service.requestFileList()

        try? await Task.sleep(nanoseconds: 100_000_000)

        #expect(healthKit.requestAuthorizationVoidCallsCount == 1)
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
        let transport = CommunicatorTransportMock()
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
        #expect(transport.writeDataUInt8VoidReceivedInvocations.isEmpty)
        cancellable.cancel()
    }

    @Test
    func failedDownloadResultEmitsFailedEvent() async {
        let repository = BLEGarminRepository(createCentral: false)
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
            result: FileV2DownloadedData(transferHandle: handle, data: [0x00, 0x01], success: false),
            handle: handle
        )

        #expect(containsFailedEvent(events))
        #expect(!containsCompletionEvent(events))
        // The failure names the file instead of reporting an encoding error.
        #expect(events.contains { event in
            if case .failed(let fileName, let error) = event {
                if case .fileProcessingFailed(let errorFileName) = error {
                    return fileName == errorFileName
                }
            }
            return false
        })
        cancellable.cancel()
    }

    @Test
    func emptyDownloadDataEmitsFailedEvent() async {
        let repository = BLEGarminRepository(createCentral: false)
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
            result: FileV2DownloadedData(transferHandle: handle, data: [], success: true),
            handle: handle
        )

        #expect(containsFailedEvent(events))
        #expect(!containsCompletionEvent(events))
        cancellable.cancel()
    }

    @Test
    func exportFailureWritesNoModifyFlagsPacket() async {
        let transport = CommunicatorTransportMock()
        let repository = BLEGarminRepository(createCentral: false)
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        repository.communicator = communicator
        registerGFDIHandle(communicator)
        let healthKit = HealthKitRepositoryMock()
        healthKit.failActivitySampleExport()
        let service = GarminFileSyncService(bleRepository: repository)
        service.healthKitRepository = healthKit
        let handle: UInt32 = 42
        var item = GDI_Proto_FileAccess_ItemReference()
        var uid = GDI_Proto_DataTypes_UUID()
        uid.mostSignificant = 1
        uid.leastSignificant = 1
        item.uid = uid
        var dataType = GDI_Proto_FileAccess_DataType()
        dataType.gdxmlString = "fit_type_32"
        item.dataType = dataType
        service.transferHandleToItem[handle] = item

        var events: [FileProcessingEvent] = []
        let cancellable = service.fileProcessingEvents.sink { events.append($0) }
        let baselineWriteCount = transport.writeDataUInt8VoidReceivedInvocations.count

        await service.processDownloadedFile(
            result: FileV2DownloadedData(transferHandle: handle, data: Self.monitoringFitFile, success: true),
            handle: handle
        )

        #expect(containsFailedEvent(events))
        #expect(!containsCompletionEvent(events))
        // The item stays unsynced: no modify-flags request reaches the watch.
        #expect(transport.writeDataUInt8VoidReceivedInvocations.count == baselineWriteCount)
        cancellable.cancel()
    }

    @Test
    func failedPullHaltsSyncSoNextTransferIsNotPaired() throws {
        let service = makeServiceWithCommunicator()
        let failedItem = itemWithUidAndType(uidMost: 101, typeName: "fit_type_4")
        let pulledItem = itemWithUidAndType(uidMost: 102, typeName: "fit_type_4")

        // The watch lists two pullable files; only the first pull request
        // goes out (files are requested one at a time).
        service.handleGFIDPacket(try itemListPacket(items: [failedItem, pulledItem]))
        // The first pull fails: the sync halts, so no further transfer is
        // paired even when its handle arrives.
        service.handleGFIDPacket(try pullItemResponsePacket(result: .noAvailableResources))
        service.handleGFIDPacket(try pullItemResponsePacket(result: .success, transferHandle: 102))

        #expect(service.transferHandleToItem[102] == nil)
    }

    @Test
    func firstFailureHaltsSyncSoLaterFilesAreNotProcessed() async throws {
        let transport = CommunicatorTransportMock()
        let repository = BLEGarminRepository(createCentral: false)
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        repository.communicator = communicator
        registerGFDIHandle(communicator)
        let service = GarminFileSyncService(bleRepository: repository)

        var events: [FileProcessingEvent] = []
        let cancellable = service.fileProcessingEvents.sink { events.append($0) }

        let failedItem = itemWithUidAndType(uidMost: 101, typeName: "fit_type_4")
        let nextItem = itemWithUidAndType(uidMost: 102, typeName: "fit_type_4")

        // The watch lists two pullable files; only the first pull request
        // goes out (files are requested one at a time).
        service.handleGFIDPacket(try itemListPacket(items: [failedItem, nextItem]))

        // The first pull fails: the sync halts with a single failure event.
        service.handleGFIDPacket(try pullItemResponsePacket(result: .noAvailableResources))
        #expect(events.count == 1)
        #expect(containsFailedEvent(events))

        // The second pull response arrives with a transfer handle, but the
        // halted sync never pairs it; only the packet ack reaches the watch.
        var writesBefore = transport.writeDataUInt8VoidReceivedInvocations.count
        service.handleGFIDPacket(try pullItemResponsePacket(result: .success, transferHandle: 102))
        #expect(service.transferHandleToItem[102] == nil)
        #expect(transport.writeDataUInt8VoidReceivedInvocations.count == writesBefore + 1)

        // A newly discovered file after the halt triggers no new pull
        // request; only the packet ack reaches the watch.
        let lateItem = itemWithUidAndType(uidMost: 103, typeName: "fit_type_4")
        writesBefore = transport.writeDataUInt8VoidReceivedInvocations.count
        service.handleGFIDPacket(try itemListPacket(items: [lateItem]))
        #expect(transport.writeDataUInt8VoidReceivedInvocations.count == writesBefore + 1)

        // The in-flight transfer for the second file completes: its result is
        // discarded — no further events and no modify-flags write.
        writesBefore = transport.writeDataUInt8VoidReceivedInvocations.count
        await service.processDownloadedFile(
            result: FileV2DownloadedData(transferHandle: 102, data: Self.monitoringFitFile, success: true),
            handle: 102
        )
        #expect(events.count == 1)
        #expect(transport.writeDataUInt8VoidReceivedInvocations.count == writesBefore)
        cancellable.cancel()
    }

    @Test
    func itemListRequestsFilesOneAtATime() throws {
        let transport = CommunicatorTransportMock()
        let repository = BLEGarminRepository(createCentral: false)
        let communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        repository.communicator = communicator
        registerGFDIHandle(communicator)
        let service = GarminFileSyncService(bleRepository: repository)

        let items = [
            itemWithUidAndType(uidMost: 101, typeName: "fit_type_4"),
            itemWithUidAndType(uidMost: 102, typeName: "fit_type_4"),
            itemWithUidAndType(uidMost: 103, typeName: "fit_type_4"),
        ]
        service.handleGFIDPacket(try itemListPacket(items: items))

        // One ack for the packet plus exactly one pull request: the watch
        // rejects batches of simultaneous pull requests, so files must be
        // requested one at a time. A batch implementation writes 4.
        #expect(transport.writeDataUInt8VoidReceivedInvocations.count == 2)
    }

    @Test
    func awaitingTransferWithoutPendingItemIsRetriedWhenItemArrives() throws {
        let service = makeServiceWithCommunicator()

        // A transfer handle arrives while no pull item is outstanding.
        service.handleGFIDPacket(try pullItemResponsePacket(result: .success, transferHandle: 103))
        #expect(service.transferHandleToItem[103] == nil)

        // A newly discovered file arrives; the pending transfer pairs with it.
        let discoveredItem = itemWithUidAndType(uidMost: 103, typeName: "fit_type_4")
        service.handleGFIDPacket(try itemListPacket(items: [discoveredItem]))

        #expect(service.transferHandleToItem[103]?.uid == discoveredItem.uid)
    }

    @Test
    func newSyncSessionDoesNotReplayStaleFailedPullEvents() throws {
        let service = makeServiceWithCommunicator()
        var events: [FileProcessingEvent] = []
        let cancellable = service.fileProcessingEvents.sink { events.append($0) }

        // Session 1: the watch lists a file and its pull fails.
        let failedItem = itemWithUidAndType(uidMost: 101, typeName: "fit_type_4")
        service.handleGFIDPacket(try itemListPacket(items: [failedItem]))
        service.handleGFIDPacket(try pullItemResponsePacket(result: .noAvailableResources))
        #expect(containsFailedEvent(events))

        // Session 2: a new sync starts; the previous session's failure must
        // not be replayed as a fresh error.
        service.requestFileList()
        events.removeAll()
        service.handleGFIDPacket(try itemListPacket(items: [failedItem]))

        #expect(!containsFailedEvent(events))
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
    func itemListResponseSendsPullableFileCount() throws {
        let service = makeServiceWithCommunicator()
        let items = mixedPullableItems()

        service.handleGFIDPacket(try itemListPacket(items: items))

        #expect(items.count == 8)
        #expect(service.syncStateSubject.value == .fileListReceived(3))
    }

    @Test
    func discoveredFilesContainsOnlyPullableItems() throws {
        let service = makeServiceWithCommunicator()
        let items = mixedPullableItems()

        service.handleGFIDPacket(try itemListPacket(items: items))

        // Only the three pullable items are listed (activity, weight, and
        // the weight entry resolved through the response name map);
        // non-pullable items such as workouts, settings, and unknown types
        // are hidden, and every listed file has a resolvable name.
        let names = service.discoveredFilesSubject.value.map(\.name)
        #expect(names.count == 3)
        #expect(!names.contains("Unknown item"))
    }

    @Test
    func pullableFileCountAccumulatesAcrossItemListPages() throws {
        let service = makeServiceWithCommunicator()
        var states: [GarminSyncState] = []
        let cancellable = service.syncState.sink { states.append($0) }

        service.handleGFIDPacket(try itemListPacket(items: [
            itemWithGdxmlString("fit_type_4"),
            itemWithGdxmlString("fit_type_5"),
        ]))
        service.handleGFIDPacket(try itemListPacket(items: [
            itemWithGdxmlString("fit_type_68"),
        ]))

        #expect(states.contains(.fileListReceived(1)))
        #expect(service.syncStateSubject.value == .fileListReceived(2))
        #expect(service.discoveredFilesSubject.value.count == 2)
        cancellable.cancel()
    }

    @Test
    func itemAddedNotificationSendsPullableFileCount() throws {
        let service = makeServiceWithCommunicator()

        service.handleGFIDPacket(try itemAddedPacket(items: [
            itemWithGdxmlString("fit_type_68"),
            itemWithGdxmlString("fit_type_5"),
        ]))

        #expect(service.syncStateSubject.value == .fileListReceived(1))
        #expect(service.discoveredFilesSubject.value.count == 1)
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
        let healthKit = HealthKitRepositoryMock()
        let events = await downloadAndCollectEvents(
            named: "fit_type_68",
            data: Self.hrvFitFile,
            healthKit: healthKit
        )

        #expect(healthKit.exportHrvSampleSampleExportedHrvSampleVoidCallsCount == 2)
        #expect(containsCompletionEvent(events))
        #expect(!containsFailedEvent(events))
    }

    @Test
    func exportsWeightSamplesForWeightFile() async {
        let healthKit = HealthKitRepositoryMock()
        let events = await downloadAndCollectEvents(
            named: "fit_type_9",
            data: Self.weightFitFile,
            healthKit: healthKit
        )

        #expect(healthKit.exportWeightSampleSampleExportedWeightSampleVoidCallsCount == 1)
        #expect(containsCompletionEvent(events))
        #expect(!containsFailedEvent(events))
    }

    @Test
    func doesNotExportBloodPressureSamplesForBloodPressureFile() async {
        // Blood pressure export is dropped: the file still completes, but no
        // HealthKit export call is made for its samples.
        let healthKit = HealthKitRepositoryMock()
        let events = await downloadAndCollectEvents(
            named: "fit_type_14",
            data: Self.bloodPressureFitFile,
            healthKit: healthKit
        )

        #expect(healthKit.exportWeightSampleSampleExportedWeightSampleVoidCallsCount == 0)
        #expect(healthKit.exportHrvSampleSampleExportedHrvSampleVoidCallsCount == 0)
        #expect(healthKit.activitySampleExportCallsCount == 0)
        #expect(containsCompletionEvent(events))
        #expect(!containsFailedEvent(events))
    }

    @Test
    func sendsFailedEventWithoutCompletionEventWhenHrvExportFails() async {
        let healthKit = HealthKitRepositoryMock()
        healthKit.exportHrvSampleSampleExportedHrvSampleVoidThrowableError = TestError.testError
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
        let healthKit = HealthKitRepositoryMock()
        healthKit.exportWeightSampleSampleExportedWeightSampleVoidThrowableError = TestError.testError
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
        let healthKit = HealthKitRepositoryMock()
        let events = await downloadAndCollectEvents(
            named: "fit_type_32",
            data: Self.emptyFitFile,
            healthKit: healthKit
        )

        #expect(containsCompletionEvent(events))
        #expect(healthKit.activitySampleExportCallsCount == 0)
    }

    @Test
    func sendsCompletionEventAfterSuccessfulHealthKitExport() async {
        let healthKit = HealthKitRepositoryMock()
        let events = await downloadAndCollectEvents(
            named: "fit_type_32",
            data: Self.monitoringFitFile,
            healthKit: healthKit
        )

        #expect(healthKit.activitySampleExportCallsCount == 1)
        #expect(containsCompletionEvent(events))
        #expect(!containsFailedEvent(events))
    }

    @Test
    func sendsFailedEventWithoutCompletionEventWhenHealthKitExportFails() async {
        let healthKit = HealthKitRepositoryMock()
        healthKit.failActivitySampleExport()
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

    /// One item list response mixing pullable and non-pullable types: three
    /// items pass the pull filter, five do not.
    private func mixedPullableItems() -> [GDI_Proto_FileAccess_ItemReference] {
        [
            itemWithGdxmlString("fit_type_4"), // activity: pullable
            itemWithGdxmlString("fit_type_5"), // workouts: not pullable
            itemWithGdxmlString("SETTINGS"), // no matching pullable type name
            itemWithFormat(key: 5), // TYPE_5: unknown type
            itemWithFormat(key: 3), // DEVICE_XML: not pullable
            itemWithGdxmlStringKey(7, gdxmlString: "fit_type_9"), // weight: pullable
            itemWithGdxmlStringKey(7), // resolved through the response name map: pullable
            itemWithGdxmlStringKey(99), // unresolved key: not pullable
        ]
    }

    private func itemWithGdxmlString(_ typeName: String) -> GDI_Proto_FileAccess_ItemReference {
        var item = GDI_Proto_FileAccess_ItemReference()
        var dataType = GDI_Proto_FileAccess_DataType()
        dataType.gdxmlString = typeName
        item.dataType = dataType
        return item
    }

    private func itemWithFormat(key: UInt32) -> GDI_Proto_FileAccess_ItemReference {
        var item = GDI_Proto_FileAccess_ItemReference()
        var dataType = GDI_Proto_FileAccess_DataType()
        dataType.format = .dataXfer
        dataType.gdxmlStringKey = key
        item.dataType = dataType
        return item
    }

    private func itemWithGdxmlStringKey(
        _ key: UInt32,
        gdxmlString: String? = nil
    ) -> GDI_Proto_FileAccess_ItemReference {
        var item = GDI_Proto_FileAccess_ItemReference()
        var dataType = GDI_Proto_FileAccess_DataType()
        dataType.gdxmlStringKey = key
        if let gdxmlString {
            dataType.gdxmlString = gdxmlString
        }
        item.dataType = dataType
        return item
    }

    private func makeServiceWithCommunicator() -> GarminFileSyncService {
        let transport = CommunicatorTransportMock()
        let repository = BLEGarminRepository(createCentral: false)
        repository.communicator = CommunicatorV2(transport: transport, onGFDIPacket: { _ in })
        return GarminFileSyncService(bleRepository: repository)
    }

    private func itemListPacket(items: [GDI_Proto_FileAccess_ItemReference]) throws -> [UInt8] {
        var response = GDI_Proto_FileAccess_ItemListResponse()
        response.items = items
        var service = GDI_Proto_FileAccess_Service()
        service.itemListResponse = response
        return try protobufPacket(for: service)
    }

    private func itemAddedPacket(items: [GDI_Proto_FileAccess_ItemReference]) throws -> [UInt8] {
        var notification = GDI_Proto_FileAccess_ItemAddedNotification()
        notification.items = items
        var service = GDI_Proto_FileAccess_Service()
        service.itemAddedNotification = notification
        return try protobufPacket(for: service)
    }

    private func pullItemResponsePacket(
        result: GDI_Proto_FileAccess_ItemAccessResult,
        transferHandle: UInt32 = 0
    ) throws -> [UInt8] {
        var response = GDI_Proto_FileAccess_PullItemDataResponse()
        response.result = result
        response.transferHandle = transferHandle
        var service = GDI_Proto_FileAccess_Service()
        service.pullItemResponse = response
        return try protobufPacket(for: service)
    }

    private func itemWithUidAndType(
        uidMost: UInt64,
        typeName: String
    ) -> GDI_Proto_FileAccess_ItemReference {
        var item = GDI_Proto_FileAccess_ItemReference()
        var uid = GDI_Proto_DataTypes_UUID()
        uid.mostSignificant = uidMost
        uid.leastSignificant = 1
        item.uid = uid
        var dataType = GDI_Proto_FileAccess_DataType()
        dataType.gdxmlString = typeName
        item.dataType = dataType
        return item
    }

    /// Registers the GFDI service handle on the communicator so outgoing
    /// messages actually reach the transport mock.
    private func registerGFDIHandle(_ communicator: CommunicatorV2) {
        let receive = characteristicUUID("6A4E2810-667B-11E3-949A-0800200C9A66")
        let transmit = characteristicUUID("6A4E2820-667B-11E3-949A-0800200C9A66")
        _ = communicator.start(discovered: DiscoveredMLCharacteristics(notifiable: [receive], writable: [transmit]))
        var writer = MessageWriter()
        writer.writeByte(HandleRequestType.registerMLResp.rawValue)
        writer.writeLong(HandleManagementMessage.clientID)
        writer.writeShort(CommunicatorService.gfdi.rawValue)
        writer.writeByte(0)
        writer.writeByte(0x01)
        _ = communicator.didReceive(from: receive, [0x00] + writer.bytes)
    }

    private func characteristicUUID(_ string: String) -> UUID {
        guard let uuid = UUID(uuidString: string) else {
            Issue.record("Invalid test UUID: \(string)")
            return UUID()
        }
        return uuid
    }

    /// Wraps a file access service into a complete incoming GFDI protobuf
    /// packet, the same shape the watch sends for item list responses.
    private func protobufPacket(for service: GDI_Proto_FileAccess_Service) throws -> [UInt8] {
        var smart = GDI_Proto_Smart_Smart()
        smart.fileAccessService = service
        let data = try smart.serializedData()
        var writer = MessageWriter()
        writer.writeShort(1)
        writer.writeInt(0)
        writer.writeInt(UInt32(data.count))
        writer.writeInt(UInt32(data.count))
        writer.writeBytes([UInt8](data))
        return GFDIEnvelope.build(
            messageType: GarminMessageId.protobufResponse.rawValue,
            body: writer.bytes
        )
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

extension HealthKitRepositoryMock {
    fileprivate var activitySampleExportCallsCount: Int {
        exportActivitySampleTimestampDateHeartRateIntCaloriesDoubleStepsIntDistanceDoubleActiveTimeDoubleVoidCallsCount
    }

    fileprivate func failActivitySampleExport() {
        exportActivitySampleTimestampDateHeartRateIntCaloriesDoubleStepsIntDistanceDoubleActiveTimeDoubleVoidClosure =
            { _, _, _, _, _, _ in throw TestError.testError }
    }
}
