//
//  ContentView.swift
//  GarminSyncIos
//
//  Created by buildmachine on 19/12/25.
//

import SwiftUI

@MainActor
struct ContentView: View {
    @StateObject private var bleManager = GarminBLEManager()

    var body: some View {
        NavigationStack {
            Group {
                if bleManager.connectedDevice != nil {
                    DashboardView(manager: bleManager)
                } else {
                    ScanView(manager: bleManager)
                }
            }
            .navigationTitle("GarminSync")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink("Settings") {
                        SettingsView()
                    }
                }
            }
        }
        .alert("Connection Error", isPresented: errorBinding) {
            Button("OK") { bleManager.errorMessage = nil }
        } message: {
            Text(bleManager.errorMessage ?? "")
        }
        .task {
            bleManager.start()
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: { bleManager.errorMessage != nil },
            set: { if !$0 { bleManager.errorMessage = nil } }
        )
    }
}

#Preview {
    ContentView()
}
