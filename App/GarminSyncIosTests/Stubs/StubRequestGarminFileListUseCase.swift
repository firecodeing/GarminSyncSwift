//
//  StubRequestGarminFileListUseCase.swift
//  GarminSyncIosTests
//
//  Created by buildmachine on 19/12/25.
//

import Combine
@testable import GarminSyncIos

@MainActor
final class StubRequestGarminFileListUseCase: RequestGarminFileListUseCase {
    var requestFileListCallCount = 0

    let syncStateSubject = PassthroughSubject<GarminSyncState, Never>()
    let discoveredFilesSubject = PassthroughSubject<[GarminSyncFile], Never>()

    var syncState: AnyPublisher<GarminSyncState, Never> {
        syncStateSubject.eraseToAnyPublisher()
    }

    var discoveredFiles: AnyPublisher<[GarminSyncFile], Never> {
        discoveredFilesSubject.eraseToAnyPublisher()
    }

    func requestFileList() {
        requestFileListCallCount += 1
    }
}
