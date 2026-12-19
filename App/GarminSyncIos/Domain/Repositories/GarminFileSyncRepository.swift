//
//  GarminFileSyncRepository.swift
//  GarminSyncIos
//
//  Created by buildmachine on 19/12/25.
//

import Combine

@MainActor
protocol GarminFileSyncRepository: AnyObject {
    var syncState: AnyPublisher<GarminSyncState, Never> { get }
    var discoveredFiles: AnyPublisher<[GarminSyncFile], Never> { get }

    func requestFileList()
}
