//
//  GarminConnectionState.swift
//  GarminSyncIos
//
//  Created by buildmachine on 19/12/25.
//

enum GarminConnectionState: Equatable {
    case disconnected
    case connecting
    case connected
    case reconnecting
}
