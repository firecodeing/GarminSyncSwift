# Plan

## Acceptance criteria

- `GarminFileSyncService.swift` — `requestStopSync()` sets the stop flag only while a sync session is in progress (`downloadPhaseFinished == false`, not a synced-flags reset) and clears `pendingPullItems`; unmet if a stop during an active session still lets a queued item's pull request go out, or if a stop with no active session changes any state.
- `GarminFileSyncService.swift` — after the stop flag is set, `processDownloadQueue()` sends no new pull requests and `processPendingDownloads()` queues no new downloads, while the in-flight transfer runs to completion and its item is marked synced; unmet if any queued item is requested after `requestStopSync()` or the in-flight file is aborted.
- `GarminFileSyncService.swift` — once the stop flag is set, `collectDiscoveredFiles()` sends no `.fileListReceived` state; unmet if a pagination page arriving after the stop pushes the pipeline out of `.idle`.
- `GarminFileSyncService.swift` — `finishDownloadPhaseIfDrained()` ends a stopped session with the watch `syncComplete` event plus `syncStateSubject.send(.idle)` instead of `.allFilesProcessed`; unmet if a stopped session emits `.allFilesProcessed`, `.completed`, or `.failed`.
- `GarminFileSyncRepository.swift` — the protocol declares `requestStopSync()` and the sourcery mocks are regenerated (`sourcery --config .sourcery-app.yml`); unmet if the protocol lacks the method or the mocks are stale.
- `SyncPipeline.swift` — `SyncPipelineUseCaseProtocol.stopSync()` forwards to `requestStopSync()`, and a stopped session ends in stage `.idle` with no `.failed` stage emitted; unmet if the pipeline latches a failure or stays busy after the stop drain.
- `DeviceViewModel.swift` — `stopSync()` forwards to the pipeline use case and `LiveViewModel.swift` is unchanged; unmet if the view model has no stop entry point or LiveViewModel was modified.
- `SyncSettingsView.swift` — a "Stop" button next to the Sync button is enabled exactly while `dashboardViewModel.isSyncBusy`; unmet if the button is enabled in the idle/completed/failed stages or tapping it does not call `stopSync()`.
- `GarminFileSyncServiceTests.swift` — tests cover stop mid-download (in-flight file finishes and is marked synced, queued items dropped, session ends `.idle`), stop mid-file-list, no-op without an active session, and a clean restart after a stop; unmet if any of these scenarios is missing.
- `SyncPipelineTests.swift` and `DeviceViewModelTests.swift` — tests cover the stopped session ending in `.idle` with a subsequent session reaching `.completed`, and `stopSync()` forwarding to the pipeline mock; unmet if either is missing.
