import Domain
import SwiftUI

/// One entry of the manual FIT file-type picker: a friendly label mapped to
/// the Domain file type the import runs with.
struct FitImportTypeOption: Identifiable, Equatable {
    let id: String
    let label: LocalizedStringKey
    let fileType: GarminSyncFileType
}

/// Manual FIT file-type picker sheet, shown when content-based detection
/// fails (D2). It lists only the types that have a typed parser in
/// `FitParserRegistry`; blind try-all-parsers never occurs. The selection
/// is a Domain enum value; Data maps it back to the protocol type.
struct FitImportTypePicker: View {
    /// The importable types with friendly labels. Every entry maps to a
    /// Domain file type that `FitParserRegistry` parses with a typed parser.
    static let options: [FitImportTypeOption] = [
        FitImportTypeOption(id: "activity", label: "Workout / Activity", fileType: .activity),
        FitImportTypeOption(id: "monitoring", label: "Monitoring / Daily activity", fileType: .monitorDaily),
        FitImportTypeOption(id: "sleep", label: "Sleep", fileType: .sleep),
        FitImportTypeOption(id: "hrv", label: "Heart rate variability", fileType: .hrvStatus),
        FitImportTypeOption(id: "vitals", label: "Weight & blood pressure", fileType: .weight),
        FitImportTypeOption(id: "goals", label: "Goals", fileType: .goals),
        FitImportTypeOption(id: "settings", label: "Settings / user profile", fileType: .settings),
    ]

    let onSelect: (GarminSyncFileType) -> Void
    let onCancel: () -> Void

    var body: some View {
        NavigationStack {
            List(FitImportTypePicker.options) { option in
                Button {
                    onSelect(option.fileType)
                } label: {
                    Text(option.label)
                }
            }
            .navigationTitle(String(localized: "File Type"))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "Cancel")) {
                        onCancel()
                    }
                }
            }
        }
    }
}
