import Foundation
import SwiftUI

@MainActor
struct SettingsScreen: View {
    @ObservedObject var deviceSettingsViewModel: DeviceSettingsScreenViewModel
    @ObservedObject var syncSettingsViewModel: SyncSettingsScreenViewModel
    @ObservedObject var scanViewModel: ScanScreenViewModel
    let accentColor: Binding<AppAccentColor>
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
                settingsLink(title: "About", systemImage: "info.circle.fill") {
                    AboutSettingsScreen()
                }
            }
            Section("Appearance") {
                Picker("Accent Color", selection: accentColor) {
                    ForEach(AppAccentColor.allCases, id: \.self) { accent in
                        HStack(spacing: 8) {
                            Circle()
                                .fill(accent.color)
                                .frame(width: 16, height: 16)
                            Text(accent.displayName)
                        }
                        .tag(accent)
                    }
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
