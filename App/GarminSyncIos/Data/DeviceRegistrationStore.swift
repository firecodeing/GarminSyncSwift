import Combine
import Foundation

@MainActor
final class DeviceRegistrationStore: DeviceRegistrationRepository {
    private static let lastDeviceIdKey = "lastConnectedDeviceId"
    private static let hasRegisteredDeviceKey = "hasRegisteredDevice"

    private let defaults: UserDefaults
    private let registrationSubject: CurrentValueSubject<Bool, Never>
    private let lastDeviceIdSubject: CurrentValueSubject<UUID?, Never>

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        registrationSubject = CurrentValueSubject<Bool, Never>(
            defaults.bool(forKey: Self.hasRegisteredDeviceKey)
        )
        var lastDeviceId: UUID?
        if let string = defaults.string(forKey: Self.lastDeviceIdKey) {
            lastDeviceId = UUID(uuidString: string)
        }
        lastDeviceIdSubject = CurrentValueSubject<UUID?, Never>(lastDeviceId)
    }

    var isDeviceRegistered: Bool {
        registrationSubject.value
    }

    var isDeviceRegisteredPublisher: AnyPublisher<Bool, Never> {
        registrationSubject.eraseToAnyPublisher()
    }

    var lastConnectedDeviceId: UUID? {
        get { lastDeviceIdSubject.value }
        set {
            defaults.set(newValue?.uuidString, forKey: Self.lastDeviceIdKey)
            lastDeviceIdSubject.send(newValue)
        }
    }

    var lastConnectedDeviceIdPublisher: AnyPublisher<UUID?, Never> {
        lastDeviceIdSubject.eraseToAnyPublisher()
    }

    func updateLastConnectedDevice(_ device: GarminDevice?) {
        lastConnectedDeviceId = device?.id
    }

    func markDeviceRegistered() {
        guard !isDeviceRegistered else { return }
        defaults.set(true, forKey: Self.hasRegisteredDeviceKey)
        registrationSubject.send(true)
    }

    func forgetDevice() {
        defaults.removeObject(forKey: Self.hasRegisteredDeviceKey)
        defaults.removeObject(forKey: Self.lastDeviceIdKey)
        registrationSubject.send(false)
        lastDeviceIdSubject.send(nil)
    }
}
