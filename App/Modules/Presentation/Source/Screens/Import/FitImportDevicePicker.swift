import Domain
import SwiftUI

/// Device picker sheet, shown when no device is registered or connected at
/// import time (D3). It lists every `Device` row stored in the local database plus an
/// explicit "No device" option; only that explicit choice persists standalone
/// (device = nil).
struct FitImportDevicePicker: View {
    let devices: [DeviceInfo]
    /// `nil` selects the explicit "No device" (standalone) option.
    let onSelect: (DeviceInfo?) -> Void
    let onCancel: () -> Void

    var body: some View {
        NavigationStack {
            List {
                ForEach(devices, id: \.deviceId) { device in
                    Button(device.name) {
                        onSelect(device)
                    }
                }
                Button(String(localized: "No device")) {
                    onSelect(nil)
                }
            }
            .navigationTitle(String(localized: "Source Device"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel")) {
                        onCancel()
                    }
                }
            }
        }
    }
}
