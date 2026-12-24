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

    @Published var state: State = .idle
    /// Binding for the `.fileImporter` modifier on `FitImportScreen`.
    @Published var isImportFilePickerPresented = false
    @Published var isTypePickerPresented = false
    @Published var isDevicePickerPresented = false
    /// The stored devices listed by the device picker.
    @Published var knownDevices: [DeviceInfo] = []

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

    private var pendingData: [UInt8]?
    private var pendingFileType: GarminSyncFileType?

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

    func typePickerDidSelect(_ fileType: GarminSyncFileType) {
        guard state == .awaitingTypeSelection, let data = pendingData else { return }
        isTypePickerPresented = false
        Task { await resolveAndImport(data: data, fileType: fileType) }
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
        guard
            state == .awaitingDeviceSelection,
            let data = pendingData,
            let fileType = pendingFileType else { return }
        isDevicePickerPresented = false
        Task { await performImport(data: data, fileType: fileType, device: device) }
    }

    /// Cancelling the device picker performs no import.
    func devicePickerDidCancel() {
        guard state == .awaitingDeviceSelection else { return }
        isDevicePickerPresented = false
        pendingData = nil
        pendingFileType = nil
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
        let loaded = await importUseCase.loadPickedFile(url: url)
        switch loaded {
        case .failure(let error):
            state = .failed(error)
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
    /// layer. When no device is registered or connected, the user picks one
    /// (or "No device").
    private func resolveAndImport(data: [UInt8], fileType: GarminSyncFileType) async {
        state = .parsing
        switch await importUseCase.validateImport(data: data, fileType: fileType) {
        case .failure(let error):
            pendingData = nil
            pendingFileType = nil
            state = .failed(error)
        case .success:
            switch await importUseCase.resolveDevice() {
            case .device(let device):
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
        pendingData = nil
        pendingFileType = nil
        switch outcome {
        case .failure(let error):
            state = .failed(error)
        case .success:
            state = .succeeded
            reloadStats()
        }
    }
}
