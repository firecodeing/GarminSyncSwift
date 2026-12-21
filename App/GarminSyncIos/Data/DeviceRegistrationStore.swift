import Combine
import Foundation

@MainActor
final class DeviceRegistrationStore: DeviceRegistrationRepository {
    private static let lastDeviceIdKey = "lastConnectedDeviceId"
    private static let hasRegisteredDeviceKey = "hasRegisteredDevice"

    private let defaults: UserDefaults
    private let registrationSubject: CurrentValueSubject<Bool, Never>

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        registrationSubject = CurrentValueSubject<Bool, Never>(
            defaults.bool(forKey: Self.hasRegisteredDeviceKey)
        )
    }

    var isDeviceRegistered: Bool {
        registrationSubject.value
    }

    var isDeviceRegisteredPublisher: AnyPublisher<Bool, Never> {
        registrationSubject.eraseToAnyPublisher()
    }

    var lastConnectedDeviceId: UUID? {
        get {
            guard let string = defaults.string(forKey: Self.lastDeviceIdKey) else { return nil }
            return UUID(uuidString: string)
        }
        set {
            defaults.set(newValue?.uuidString, forKey: Self.lastDeviceIdKey)
        }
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
        registrationSubject.send(false)
    }
}
