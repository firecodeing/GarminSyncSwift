import Domain
import Foundation
import Synchronization

/// Registration store backed by `UserDefaults`.
///
/// Not Main-actor-isolated: `UserDefaults` access runs behind a de-isolated
/// API, and the small synchronous accessors are protected by a `Mutex`
/// (available at the iOS 18.0 target) so concurrent threads can read them
/// safely. State changes are published through async streams with
/// thread-safe yield.
///
/// `@unchecked Sendable` with a documented safety invariant: every cached
/// value and stream registration is mutex-protected, and `UserDefaults` is
/// documented thread-safe; the injected `defaults` object is only touched
/// from the synchronous accessors and commands. Removal plan: once
/// Foundation marks `UserDefaults` `Sendable`, the annotation can be dropped.
public final class DeviceRegistrationStore: DeviceRegistrationRepository, @unchecked Sendable {
    private static let lastDeviceIdKey = "lastConnectedDeviceId"
    private static let hasRegisteredDeviceKey = "hasRegisteredDevice"

    private let defaults: UserDefaults
    private let registrationStorage: StreamState<Bool>
    private let lastDeviceIdStorage: StreamState<UUID?>

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        var lastDeviceId: UUID?
        if let string = defaults.string(forKey: Self.lastDeviceIdKey) {
            lastDeviceId = UUID(uuidString: string)
        }
        registrationStorage = StreamState(defaults.bool(forKey: Self.hasRegisteredDeviceKey))
        lastDeviceIdStorage = StreamState(lastDeviceId)
    }

    public var isDeviceRegistered: Bool {
        registrationStorage.value
    }

    public var isDeviceRegisteredStream: AsyncStream<Bool> {
        registrationStorage.stream
    }

    public var lastConnectedDeviceId: UUID? {
        get { lastDeviceIdStorage.value }
        set {
            defaults.set(newValue?.uuidString, forKey: Self.lastDeviceIdKey)
            lastDeviceIdStorage.value = newValue
        }
    }

    public var lastConnectedDeviceIdStream: AsyncStream<UUID?> {
        lastDeviceIdStorage.stream
    }

    public func updateLastConnectedDevice(_ device: GarminDevice?) async {
        lastConnectedDeviceId = device?.id
    }

    public func markDeviceRegistered() async {
        guard !isDeviceRegistered else { return }
        defaults.set(true, forKey: Self.hasRegisteredDeviceKey)
        registrationStorage.value = true
    }

    public func forgetDevice() async {
        defaults.removeObject(forKey: Self.hasRegisteredDeviceKey)
        defaults.removeObject(forKey: Self.lastDeviceIdKey)
        registrationStorage.value = false
        lastDeviceIdStorage.value = nil
    }
}
