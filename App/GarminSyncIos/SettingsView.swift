//
//  SettingsView.swift
//  GarminSyncIos
//
//  Created by buildmachine on 19/12/25.
//

import Foundation
import SwiftUI

@MainActor
struct SettingsView: View {
    @AppStorage("autoConnect") private var autoConnect = true
    @AppStorage("syncOnConnect") private var syncOnConnect = true

    var body: some View {
        Form {
            Section("Connection") {
                Toggle("Connect automatically", isOn: $autoConnect)
                Toggle("Sync when connected", isOn: $syncOnConnect)
            }
            Section("About") {
                HStack {
                    Text("Version")
                    Spacer()
                    Text(appVersion)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle("Settings")
    }

    private var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}
