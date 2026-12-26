import SwiftUI
import UniformTypeIdentifiers

/// Dedicated FIT file import screen (D1), reached from the Settings screen
/// row. Hosts the `.fileImporter` document picker restricted to `.fit`
/// files with multi-selection — the picked files import one at a time, in
/// selection order — plus the import flow status, the manual type and
/// device picker sheets, and the persisted HealthKit export toggle.
@MainActor
struct FitImportScreen: View {
    @ObservedObject var viewModel: FitImportViewModel

    var body: some View {
        Form {
            Section {
                Button(String(localized: "Choose FIT file…")) {
                    viewModel.chooseFile()
                }
                Toggle(
                    String(localized: "Export imported data to HealthKit"),
                    isOn: $viewModel.exportToHealthKit
                )
            }
            if !viewModel.fileStatuses.isEmpty {
                Section(String(localized: "Files")) {
                    ForEach(viewModel.fileStatuses) { status in
                        FitImportFileRow(status: status)
                    }
                }
            }
            Section {
                statusView
            }
        }
        .navigationTitle(String(localized: "Import FIT File"))
        .fileImporter(
            isPresented: $viewModel.isImportFilePickerPresented,
            allowedContentTypes: [UTType(filenameExtension: "fit")].compactMap { $0 },
            allowsMultipleSelection: true
        ) { result in
            viewModel.filePickerDidFinish(with: result)
        } onCancellation: {
            viewModel.filePickerDidCancel()
        }
        .sheet(isPresented: $viewModel.isTypePickerPresented, onDismiss: viewModel.typePickerDidCancel) {
            FitImportTypePicker(
                onSelect: viewModel.typePickerDidSelect,
                onCancel: viewModel.typePickerDidCancel
            )
        }
        .sheet(isPresented: $viewModel.isDevicePickerPresented, onDismiss: viewModel.devicePickerDidCancel) {
            FitImportDevicePicker(
                devices: viewModel.knownDevices,
                onSelect: viewModel.devicePickerDidSelect,
                onCancel: viewModel.devicePickerDidCancel
            )
        }
        .alert(String(localized: "Import Failed"), isPresented: errorBinding) {
            Button(String(localized: "OK")) {
                viewModel.dismissError()
            }
        } message: {
            Text(viewModel.errorMessage)
        }
        .alert(String(localized: "Import Complete"), isPresented: successBinding) {
            Button(String(localized: "OK")) {
                viewModel.dismissSuccess()
            }
        } message: {
            Text(viewModel.successMessage)
        }
    }

    @ViewBuilder
    private var statusView: some View {
        switch viewModel.state {
        case .idle:
            Text(String(localized: "Pick a FIT file from device storage to import it."))
        case .pickingFile, .detecting, .parsing, .importing:
            HStack {
                ProgressView()
                Text(viewModel.importingStatusText)
            }
        case .awaitingTypeSelection:
            Text(String(localized: "Choose the file type to continue."))
        case .awaitingDeviceSelection:
            Text(String(localized: "Choose the source device to continue."))
        case .succeeded:
            Text(String(localized: "Import complete."))
        case .failed:
            Text(String(localized: "Import failed."))
        }
    }

    private var errorBinding: Binding<Bool> {
        Binding(
            get: {
                if case .failed = viewModel.state { return true }
                return false
            },
            set: { if !$0 { viewModel.dismissError() } }
        )
    }

    private var successBinding: Binding<Bool> {
        Binding(
            get: {
                if case .succeeded = viewModel.state { return true }
                return false
            },
            set: { if !$0 { viewModel.dismissSuccess() } }
        )
    }

    /// One row of the import list: the file's name with its inline
    /// progress — a spinner while importing, a checkmark when imported, a
    /// cross and the error text when the file failed.
    private struct FitImportFileRow: View {
        let status: FitImportViewModel.FileImportStatus

        var body: some View {
            HStack(alignment: .top, spacing: 8) {
                statusIcon
                VStack(alignment: .leading, spacing: 2) {
                    Text(status.displayName)
                        .font(.subheadline)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if case .failed(let error) = status.progress {
                        Text(FitImportViewModel.message(for: error))
                            .font(.caption)
                            .foregroundStyle(.red)
                    }
                }
            }
        }

        @ViewBuilder
        private var statusIcon: some View {
            switch status.progress {
            case .pending:
                Image(systemName: "doc")
                    .foregroundStyle(.secondary)
            case .importing:
                ProgressView()
            case .succeeded:
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(.green)
            case .failed:
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.red)
            }
        }
    }
}
