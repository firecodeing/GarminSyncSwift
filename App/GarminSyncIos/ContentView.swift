//
//  ContentView.swift
//  GarminSyncIos
//
//  Created by buildmachine on 19/12/25.
//

import BLEKit
import GarminCore
import GarminProtobuf
import SwiftUI

struct ContentView: View {
    var body: some View {
        VStack(spacing: 20) {
            Image(systemName: "figure.run.circle.fill")
                .imageScale(.large)
                .foregroundStyle(.tint)
            Text("GarminSync iOS")
                .font(.title)
            Text("Bluetooth sync with Garmin devices")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}

#Preview {
    ContentView()
}
