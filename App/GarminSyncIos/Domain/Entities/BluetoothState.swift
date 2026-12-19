//
//  BluetoothState.swift
//  GarminSyncIos
//
//  Created by buildmachine on 19/12/25.
//

enum BluetoothState: Equatable {
    case unknown
    case resetting
    case unsupported
    case unauthorized
    case poweredOff
    case poweredOn
}
