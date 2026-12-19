//
//  RequestGarminFileList.swift
//  GarminSyncIos
//
//  Created by buildmachine on 19/12/25.
//

import Combine

@MainActor
protocol RequestGarminFileListUseCase {
    var syncState: AnyPublisher<GarminSyncState, Never> { get }
    var discoveredFiles: AnyPublisher<[GarminSyncFile], Never> { get }

    func requestFileList()
}

@MainActor
struct RequestGarminFileList: RequestGarminFileListUseCase {
    private let repository: GarminFileSyncRepository

    init(repository: GarminFileSyncRepository) {
        self.repository = repository
    }

    var syncState: AnyPublisher<GarminSyncState, Never> { repository.syncState }
    var discoveredFiles: AnyPublisher<[GarminSyncFile], Never> { repository.discoveredFiles }

    func requestFileList() {
        repository.requestFileList()
    }
}
