import Foundation

/// The device identity the imported FIT rows should be linked to, or the
/// signal that the user must choose one via the device picker.
public enum ImportDeviceResolution: Equatable, Sendable {
    case device(DeviceInfo)
    case chooseDevice
}
