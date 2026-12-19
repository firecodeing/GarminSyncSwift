//
//  RequestGarminFileListTests.swift
//  GarminSyncIosTests
//
//  Created by buildmachine on 19/12/25.
//

import Testing
@testable import GarminSyncIos

@MainActor
struct RequestGarminFileListTests {
    @Test
    func requestFileListForwardsToRepository() {
        let repository = StubGarminFileSyncRepository()
        let sut = RequestGarminFileList(repository: repository)

        sut.requestFileList()

        #expect(repository.requestFileListCallCount == 1)
    }

    @Test
    func syncStateForwardsRepositoryUpdates() {
        let repository = StubGarminFileSyncRepository()
        let sut = RequestGarminFileList(repository: repository)
        var received: [GarminSyncState] = []
        let cancellable = sut.syncState.sink { received.append($0) }

        repository.syncStateSubject.send(.requestingFileList)
        repository.syncStateSubject.send(.fileListReceived(3))

        #expect(received == [.requestingFileList, .fileListReceived(3)])
        withExtendedLifetime(cancellable) {}
    }

    @Test
    func discoveredFilesForwardsRepositoryUpdates() {
        let repository = StubGarminFileSyncRepository()
        let sut = RequestGarminFileList(repository: repository)
        var received: [GarminSyncFile] = []
        let cancellable = sut.discoveredFiles.sink { received.append(contentsOf: $0) }
        let files = [GarminSyncFile(name: "Monitoring"), GarminSyncFile(name: "DeviceXml")]

        repository.discoveredFilesSubject.send(files)

        #expect(received == files)
        withExtendedLifetime(cancellable) {}
    }
}
