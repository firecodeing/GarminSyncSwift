import Foundation

/// Debug-data tools contract: the store operations the debug settings screen
/// uses to inspect and reseed the local data. Pure Foundation types only, so
/// the Domain layer stays free of infrastructure dependencies.
public protocol DebugDataStore: AnyObject, Sendable {
    /// UUID string of the registered device, or nil when no device is
    /// registered. The debug menu uses it to disable seeding.
    var registeredDeviceId: String? { get async }

    /// Seeds example data for the registered device. Returns false when no
    /// device is registered, in which case nothing is inserted.
    func insertExampleDataForRegisteredDevice(now: Date) async -> Bool

    /// Deletes every row of every registered model, then saves, and clears
    /// the device registration. Destructive: only reachable from the debug
    /// menu behind a confirmation dialog.
    func clearAllData() async throws
}
