import Foundation
import SwiftUI

@MainActor
struct SettingsScreen: View {
    @ObservedObject var deviceSettingsViewModel: DeviceSettingsScreenViewModel
    @ObservedObject var syncSettingsViewModel: SyncSettingsScreenViewModel
    @ObservedObject var scanViewModel: ScanScreenViewModel
    /// The FIT import view model; nil on platforms without SwiftData, where
    /// the row shows a "not available" state instead of crashing.
    let fitImportViewModel: FitImportViewModel?
    #if DEBUG
    @ObservedObject var debugSettingsViewModel: DebugSettingsScreenViewModel
    #endif

    var body: some View {
        Form {
            Section {
                settingsLink(title: "Device", systemImage: "applewatch") {
                    DeviceSettingsScreen(
                        viewModel: deviceSettingsViewModel,
                        scanViewModel: scanViewModel
                    )
                }
                settingsLink(title: "Sync", systemImage: "arrow.triangle.2.circlepath") {
                    SyncSettingsScreen(viewModel: syncSettingsViewModel)
                }
                settingsLink(title: "Connection", systemImage: "antenna.radiowaves.left.and.right") {
                    ConnectionSettingsScreen()
                }
                if let fitImportViewModel {
                    settingsLink(title: "Import FIT file", systemImage: "square.and.arrow.down") {
                        FitImportScreen(viewModel: fitImportViewModel)
                    }
                } else {
                    unavailableRow(title: "Import FIT file", systemImage: "square.and.arrow.down")
                }
                settingsLink(title: "About", systemImage: "info.circle.fill") {
                    AboutSettingsScreen()
                }
            }
            #if DEBUG
            Section("Debug") {
                settingsLink(title: "Debug", systemImage: "hammer") {
                    DebugSettingsScreen(viewModel: debugSettingsViewModel)
                }
            }
            #endif
        }
        .navigationTitle("Settings")
    }

    @ViewBuilder
    private func unavailableRow(title: LocalizedStringKey, systemImage: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: systemImage)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.white)
                .frame(width: 28, height: 28)
                .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 7))
            Text(title)
            Text(String(localized: "Not available"))
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func settingsLink<Content: View>(
        title: LocalizedStringKey,
        systemImage: String,
        @ViewBuilder destination: () -> Content
    ) -> some View {
        NavigationLink {
            destination()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: systemImage)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color.white)
                    .frame(width: 28, height: 28)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 7))
                Text(title)
            }
        }
    }
}
