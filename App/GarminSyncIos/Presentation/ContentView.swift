//
//  ContentView.swift
//  GarminSyncIos
//
//  Created by buildmachine on 19/12/25.
//

import SwiftUI

@MainActor
struct ContentView: View {
    @ObservedObject var scanViewModel: ScanViewModel
    @ObservedObject var dashboardViewModel: DashboardViewModel

    var body: some View {
        NavigationStack {
            Group {
                if dashboardViewModel.connectedDevice != nil {
                    DashboardView(viewModel: dashboardViewModel)
                } else {
                    ScanView(viewModel: scanViewModel)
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
        .task {
            scanViewModel.start()
        }
    }
}
