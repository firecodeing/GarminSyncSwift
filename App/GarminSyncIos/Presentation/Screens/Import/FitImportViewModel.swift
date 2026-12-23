import Foundation
import GarminCore
import SwiftUI

@MainActor
final class FitImportViewModel: ObservableObject {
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
        case failed(FitFileImportService.FitImportError)
    }

    @Published var state: State = .idle
    /// Binding for the `.fileImporter` modifier on `FitImportScreen`.
    @Published var isImportFilePickerPresented = false
    @Published var isTypePickerPresented = false
    @Published var isDevicePickerPresented = false
    /// The stored devices listed by the device picker.
    @Published var knownDevices: [DeviceInfo] = []

    /// Persisted HealthKit export toggle (A1, default on, matching the BLE
    /// sync path which always exports). The Data layer never touches
    /// `UserDefaults`: the value is passed to the service as a parameter.
    @AppStorage("exportImportedFitToHealthKit") var exportToHealthKit = true

    private let service: FitFileImportService
    /// Reloads the dashboard stats after a successful import (wired in
    /// `GarminSyncIosApp.init`, the `DebugSettingsScreenViewModel` pattern).
    private let reloadStats: () -> Void

    private var pendingData: [UInt8]?
    private var pendingResult: FitParseResult?

    init(service: FitFileImportService, reloadStats: @escaping () -> Void = {}) {
        self.service = service
        self.reloadStats = reloadStats
    }

    // MARK: - File picker

    func chooseFile() {
        state = .pickingFile
        isImportFilePickerPresented = true
    }

    /// Handles the `.fileImporter` `onCompletion` result. With
    /// `allowsMultipleSelection: false` the picker delivers at most one URL.
    func filePickerDidFinish(with result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else {
                state = .failed(.filePickerFailed)
                return
            }
            state = .detecting
            Task { await startImport(url: url) }
        case .failure:
            state = .failed(.filePickerFailed)
        }
    }

    /// Handles the `.fileImporter` `onCancellation`: no import.
    func filePickerDidCancel() {
        guard state == .pickingFile else { return }
        state = .idle
    }

    // MARK: - Manual type picker (D2)

    func typePickerDidSelect(_ fileType: GarminFileType) {
        guard state == .awaitingTypeSelection, let data = pendingData else { return }
        state = .parsing
        isTypePickerPresented = false
        Task { await parseAndResolve(data: data, fileType: fileType) }
    }

    /// Cancelling the type picker performs no import.
    func typePickerDidCancel() {
        guard state == .awaitingTypeSelection else { return }
        isTypePickerPresented = false
        pendingData = nil
        state = .idle
    }

    // MARK: - Device picker (D3)

    /// `device == nil` is the explicit "No device" (standalone) choice.
    func devicePickerDidSelect(_ device: DeviceInfo?) {
        guard state == .awaitingDeviceSelection, let result = pendingResult else { return }
        state = .importing
        isDevicePickerPresented = false
        Task { await finishPersist(result: result, device: device) }
    }

    /// Cancelling the device picker performs no import.
    func devicePickerDidCancel() {
        guard state == .awaitingDeviceSelection else { return }
        isDevicePickerPresented = false
        pendingResult = nil
        state = .idle
    }

    // MARK: - Alerts

    func dismissError() {
        if case .failed = state {
            state = .idle
        }
    }

    func dismissSuccess() {
        if case .succeeded = state {
            state = .idle
        }
    }

    var errorMessage: String {
        guard case .failed(let error) = state else { return "" }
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

    private func startImport(url: URL) async {
        let loaded = await service.loadPickedFile(url: url)
        switch loaded {
        case .failure(let error):
            state = .failed(error)
        case .success(let file):
            if let fileType = file.detectedType {
                await parseAndResolve(data: file.data, fileType: fileType)
            } else {
                // Detection failed: manual type selection (D2).
                pendingData = file.data
                state = .awaitingTypeSelection
                isTypePickerPresented = true
            }
        }
    }

    private func parseAndResolve(data: [UInt8], fileType: GarminFileType) async {
        let parsed = await service.parse(data, fileType: fileType)
        switch parsed {
        case .failure(let error):
            pendingData = nil
            state = .failed(error)
        case .success(let result):
            pendingData = nil
            pendingResult = result
            await resolveAndPersist(result: result)
        }
    }

    private func resolveAndPersist(result: FitParseResult) async {
        switch await service.resolveDevice() {
        case .device(let device):
            await finishPersist(result: result, device: device)
        case .chooseDevice:
            // No device registered or connected: ask the user (D3).
            knownDevices = await service.knownDevices()
            state = .awaitingDeviceSelection
            isDevicePickerPresented = true
        }
    }

    private func finishPersist(result: FitParseResult, device: DeviceInfo?) async {
        state = .importing
        let outcome: Result<Void, FitFileImportService.FitImportError>
        if let device {
            outcome = await service.persist(result, to: device)
        } else {
            outcome = await service.persistStandalone(result)
        }
        pendingResult = nil
        switch outcome {
        case .failure(let error):
            state = .failed(error)
        case .success:
            // Best-effort HealthKit export; its failure never fails the
            // import because persistence already succeeded.
            await service.exportToHealthKit(result, enabled: exportToHealthKit)
            state = .succeeded
            reloadStats()
        }
    }
}
