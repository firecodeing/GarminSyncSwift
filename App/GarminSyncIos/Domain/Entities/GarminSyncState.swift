//
//  GarminSyncState.swift
//  GarminSyncIos
//
//  Created by buildmachine on 19/12/25.
//

enum GarminSyncState: Equatable {
    case idle
    case requestingFileList
    case fileListReceived(Int)
    case failed(String)
}
