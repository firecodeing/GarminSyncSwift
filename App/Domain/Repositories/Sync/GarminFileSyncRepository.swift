import Foundation

// sourcery: AutoMockable
/// File sync repository contract. State is exposed as async streams
/// (thread-safe yield from any thread) instead of Combine publishers;
/// commands are `async` and enqueue onto the BLE delegate queue.
///
/// GFDI packets are **not** exposed as a stream: they are delivered
/// synchronously via the `onGFIDPacket` callback on the BLE queue into the
/// queue-confined engine; processing events publish to UI-bound consumers as
/// `AsyncStream` values.
public protocol GarminFileSyncRepository: AnyObject, Sendable {
    var syncState: AsyncStream<GarminSyncState> { get }
    var discoveredFiles: AsyncStream<[GarminSyncFile]> { get }
    var downloadProgress: AsyncStream<DownloadProgress?> { get }
    var fileProcessingEvents: AsyncStream<FileProcessingEvent> { get }
    var batteryLevel: AsyncStream<Int?> { get }
    var lastSyncDate: AsyncStream<Date?> { get }
    var syncedFlagsResetProgress: AsyncStream<SyncedFlagsResetProgress> { get }

    func requestFileList() async
    func requestStopSync() async
    func resetSyncedFlags() async
}
