import Foundation
import SwiftUI

@MainActor
struct SettingsView: View {
    @ObservedObject var dashboardViewModel: DeviceViewModel
    @ObservedObject var scanViewModel: ScanViewModel
    @ObservedObject var registrationViewModel: DeviceRegistrationViewModel
    let accentColor: Binding<AppAccentColor>
    #if DEBUG
    let persistenceService: SyncPersistenceService?
    #endif
    let legacySyncFlushSetting: LegacySyncFlushSettingUseCaseProtocol

    var body: some View {
        Form {
            Section {
                settingsLink(title: "Device", systemImage: "applewatch") {
                    DeviceSettingsView(
                        dashboardViewModel: dashboardViewModel,
                        scanViewModel: scanViewModel,
                        registrationViewModel: registrationViewModel
                    )
                }
                settingsLink(title: "Sync", systemImage: "arrow.triangle.2.circlepath") {
                    SyncSettingsView(
                        dashboardViewModel: dashboardViewModel,
                        legacySyncFlushSetting: legacySyncFlushSetting
                    )
                }
                settingsLink(title: "Connection", systemImage: "antenna.radiowaves.left.and.right") {
                    ConnectionSettingsView()
                }
                settingsLink(title: "About", systemImage: "info.circle.fill") {
                    AboutSettingsView()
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
                    DebugSettingsView(
                        dashboardViewModel: dashboardViewModel,
                        persistenceService: persistenceService
                    )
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
