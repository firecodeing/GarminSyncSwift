import Domain
import Foundation
import SwiftUI

@MainActor
public final class FitImportViewModel: ObservableObject {
    /// The import flow state machine (plan section 6).
    enum State: Equatable {
        case idle
        case pickingFile
        case detecting
        case awaitingTypeSelection
        case parsing
        case awaitingDeviceSelection
        case importing
        case succeeded
        case failed(FitImportError)
    }

    /// One picked file's progress through the batch, shown in the import
    /// list.
    enum FileProgress: Equatable {
        case pending
        case importing
        case succeeded
        case failed(FitImportError)
    }

    /// A row of the import list: the picked file and where it stands.
    struct FileImportStatus: Identifiable, Equatable {
        let id: UUID
        let url: URL
        var progress: FileProgress

        init(url: URL, progress: FileProgress = .pending) {
            id = UUID()
            self.url = url
            self.progress = progress
        }

        /// The picker delivers security-scoped URLs whose last path
        /// component is the file's name.
        var displayName: String {
            url.lastPathComponent
        }
    }

    @Published var state: State = .idle
    /// Binding for the `.fileImporter` modifier on `FitImportScreen`.
    @Published var isImportFilePickerPresented = false
    @Published var isTypePickerPresented = false
    @Published var isDevicePickerPresented = false
    /// The stored devices listed by the device picker.
    @Published var knownDevices: [DeviceInfo] = []
    /// The picked batch's files and their per-file progress, shown as the
    /// import list. One failed file does not stop the others: its row
    /// carries the failure inline and the batch continues.
    @Published private(set) var fileStatuses: [FileImportStatus] = []
    /// The number of files in the running import batch; the batch view
    /// model is per selection, so this is 0 outside an import.
    @Published private(set) var batchTotal = 0

    /// Persisted HealthKit export toggle (A1, default on, matching the BLE
    /// sync path which always exports). The Data layer never touches
    /// `UserDefaults`: the value is passed to the import use case as a parameter.
    @AppStorage("exportImportedFitToHealthKit") var exportToHealthKit = true

    /// The Domain import contract behind a thin use case, so the view model
    /// never references a repository protocol; the Data conformance keeps
    /// parsing and persisting behind coarse operations, so no GarminCore
    /// type crosses into Presentation.
    private let importUseCase: any FitImportUseCaseProtocol
    /// Reloads the dashboard stats after a successful import (wired in
    /// `GarminSyncIosApp.init`, the `DebugSettingsScreenViewModel` pattern).
    private let reloadStats: () -> Void

    /// Per-file scratch of the file currently between detection and the
    /// coarse import: its bytes while a type or device pick is pending.
    private var pendingData: [UInt8]?
    private var pendingFileType: GarminSyncFileType?
    /// The id of the file currently being imported, for the list row.
    private var currentFileId: UUID?
    /// The device resolved once for the whole batch: `.some(.some(device))`
    /// a chosen device, `.some(nil)` the explicit "No device" choice, `nil`
    /// not resolved yet — later files of the batch reuse the choice.
    private var batchDevice: DeviceInfo??

    public init(useCase: any FitImportUseCaseProtocol, reloadStats: @escaping () -> Void = {}) {
        importUseCase = useCase
        self.reloadStats = reloadStats
    }

    // MARK: - File picker

    func chooseFile() {
        state = .pickingFile
        isImportFilePickerPresented = true
    }

    /// Handles the `.fileImporter` `onCompletion` result. With
    /// `allowsMultipleSelection: true` the picker delivers the whole
    /// selection; the files import one at a time, in selection order, and
    /// one file's failure never stops the others.
    func filePickerDidFinish(with result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard !urls.isEmpty else {
                state = .failed(.filePickerFailed)
                return
            }
            fileStatuses = urls.map { FileImportStatus(url: $0) }
            batchTotal = urls.count
            batchDevice = nil
            state = .detecting
            processNextFile()
        case .failure:
            state = .failed(.filePickerFailed)
        }
    }

    /// Handles the `.fileImporter` `onCancellation`: no import.
    func filePickerDidCancel() {
        guard state == .pickingFile else { return }
        state = .idle
    }

    /// The 1-based number of the file currently being imported.
    var currentBatchIndex: Int {
        let done = fileStatuses.filter {
            $0.progress == .succeeded || isFailed($0.progress)
        }.count
        return min(done + 1, max(batchTotal, 1))
    }

    /// The status line of an import in progress: "Importing file 2 of
    /// 5…" inside a multi-file batch, "Importing…" for a single file.
    var importingStatusText: String {
        guard batchTotal > 1 else { return String(localized: "Importing…") }
        return String(
            format: NSLocalizedString("Importing file %d of %d…", comment: "Batch import progress"),
            currentBatchIndex,
            batchTotal
        )
    }

    /// The success alert's message: the singular form for one file, the
    /// plural form when every file of the batch succeeded, and the partial
    /// form naming how many made it when some failed.
    var successMessage: String {
        let succeeded = fileStatuses.filter { $0.progress == .succeeded }.count
        let failed = fileStatuses.filter { isFailed($0.progress) }.count
        if failed > 0 {
            return String(
                format: NSLocalizedString("Imported %d of %d files.", comment: "Partial batch import"),
                succeeded,
                batchTotal
            )
        }
        guard batchTotal > 1 else {
            return String(localized: "The FIT file was imported.")
        }
        return String(localized: "The FIT files were imported.")
    }

    private func isFailed(_ progress: FileProgress) -> Bool {
        if case .failed = progress { return true }
        return false
    }

    // MARK: - Manual type picker (D2)

    func typePickerDidSelect(_ fileType: GarminSyncFileType) {
        guard state == .awaitingTypeSelection, let data = pendingData else { return }
        isTypePickerPresented = false
        Task { await resolveAndImport(data: data, fileType: fileType) }
    }

    /// Cancelling the type picker ends the batch: the current file returns
    /// to pending, nothing further imports.
    func typePickerDidCancel() {
        guard state == .awaitingTypeSelection else { return }
        isTypePickerPresented = false
        endBatchCancelled()
    }

    // MARK: - Device picker (D3)

    /// `device == nil` is the explicit "No device" (standalone) choice. The
    /// choice applies to the rest of the batch: later files skip the
    /// picker.
    func devicePickerDidSelect(_ device: DeviceInfo?) {
        guard
            state == .awaitingDeviceSelection,
            let data = pendingData,
            let fileType = pendingFileType else { return }
        isDevicePickerPresented = false
        batchDevice = .some(device)
        Task { await performImport(data: data, fileType: fileType, device: device) }
    }

    /// Cancelling the device picker ends the batch: the current file
    /// returns to pending, nothing further imports.
    func devicePickerDidCancel() {
        guard state == .awaitingDeviceSelection else { return }
        isDevicePickerPresented = false
        endBatchCancelled()
    }

    // MARK: - Alerts

    func dismissError() {
        if case .failed = state {
            state = .idle
            batchTotal = 0
        }
    }

    func dismissSuccess() {
        if case .succeeded = state {
            state = .idle
        }
    }

    var errorMessage: String {
        guard case .failed(let error) = state else { return "" }
        return Self.message(for: error)
    }

    /// The user-facing text of one import error, shared by the failure
    /// alert and the import list's failed rows.
    static func message(for error: FitImportError) -> String {
        switch error {
        case .notValidFitFile:
            return String(localized: "The selected file is not a valid FIT file.")
        case .fileTooLarge:
            return String(localized: "The selected file is larger than the 100 MB import limit.")
        case .unsupportedType:
            return String(
                localized: "This file type isn't supported for import. Supported kinds: activity, monitoring, sleep, heart rate variability, weight and blood pressure."
            )
        case .parseFailed:
            return String(localized: "The FIT file could not be parsed.")
        case .securityScopedAccessFailed:
            return String(localized: "The selected file could not be accessed.")
        case .saveFailed:
            return String(localized: "The imported data could not be saved.")
        case .filePickerFailed:
            return String(localized: "The file could not be selected.")
        }
    }

    // MARK: - Import flow

    /// Starts the next pending file of the batch: loads and detects it,
    /// then validates and imports. A finished file (either outcome) moves
    /// the batch on to the next one; the batch ends when no file is
    /// pending anymore, whatever the individual outcomes were.
    private func processNextFile() {
        guard let index = fileStatuses.firstIndex(where: { $0.progress == .pending }) else {
            batchDevice = nil
            // Every file failed: surface the first failure as the error
            // alert instead of an empty success. A partial batch ends in
            // .succeeded with the failed rows carrying their errors inline.
            let failedRows = fileStatuses.filter { isFailed($0.progress) }
            if
                failedRows.count == fileStatuses.count,
                case .failed(let error) = failedRows.first?.progress
            {
                state = .failed(error)
                return
            }
            state = .succeeded
            if fileStatuses.contains(where: { $0.progress == .succeeded }) {
                reloadStats()
            }
            return
        }
        currentFileId = fileStatuses[index].id
        fileStatuses[index].progress = .importing
        state = .detecting
        Task { await startImport(url: fileStatuses[index].url) }
    }

    /// Clears the per-file scratch state without touching the list.
    private func clearFileScratch() {
        pendingData = nil
        pendingFileType = nil
        currentFileId = nil
    }

    /// Marks the current file failed in the list and continues with the
    /// next pending file — one bad file never stops the batch.
    private func markCurrentFileFailed(_ error: FitImportError) {
        if let currentFileId, let index = fileStatuses.firstIndex(where: { $0.id == currentFileId }) {
            fileStatuses[index].progress = .failed(error)
        }
        clearFileScratch()
        processNextFile()
    }

    /// A cancelled type or device picker ends the batch: the current file
    /// returns to pending in the list and the flow goes idle.
    private func endBatchCancelled() {
        if let currentFileId, let index = fileStatuses.firstIndex(where: { $0.id == currentFileId }) {
            fileStatuses[index].progress = .pending
        }
        clearFileScratch()
        batchDevice = nil
        state = .idle
    }

    private func startImport(url: URL) async {
        let loaded = await importUseCase.loadPickedFile(url: url)
        switch loaded {
        case .failure(let error):
            markCurrentFileFailed(error)
        case .success(let file):
            if let fileType = file.detectedType {
                await resolveAndImport(data: file.data, fileType: fileType)
            } else {
                // Detection failed: manual type selection (D2).
                pendingData = file.data
                state = .awaitingTypeSelection
                isTypePickerPresented = true
            }
        }
    }

    /// Validates the bytes first so a parse error surfaces before the
    /// device picker appears, then resolves the target device (D3) before
    /// the coarse import runs, so the parsed result never leaves the Data
    /// layer. The device is resolved once for the whole batch: files
    /// after the first reuse the choice instead of re-asking. When no
    /// device is registered or connected, the user picks one (or "No
    /// device").
    private func resolveAndImport(data: [UInt8], fileType: GarminSyncFileType) async {
        state = .parsing
        switch await importUseCase.validateImport(data: data, fileType: fileType) {
        case .failure(let error):
            markCurrentFileFailed(error)
        case .success:
            if let batchDevice {
                await performImport(data: data, fileType: fileType, device: batchDevice)
                return
            }
            switch await importUseCase.resolveDevice() {
            case .device(let device):
                batchDevice = .some(.some(device))
                await performImport(data: data, fileType: fileType, device: device)
            case .chooseDevice:
                knownDevices = await importUseCase.knownDevices()
                pendingData = data
                pendingFileType = fileType
                state = .awaitingDeviceSelection
                isDevicePickerPresented = true
            }
        }
    }

    private func performImport(data: [UInt8], fileType: GarminSyncFileType, device: DeviceInfo?) async {
        state = .importing
        let outcome = await importUseCase.importFile(
            data: data,
            fileType: fileType,
            to: device,
            healthKitEnabled: exportToHealthKit
        )
        switch outcome {
        case .failure(let error):
            markCurrentFileFailed(error)
        case .success:
            if let currentFileId, let index = fileStatuses.firstIndex(where: { $0.id == currentFileId }) {
                fileStatuses[index].progress = .succeeded
            }
            clearFileScratch()
            processNextFile()
        }
    }
}
