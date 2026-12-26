import Testing
@testable import Domain
@testable import Presentation

struct GarminSyncFileTypeLocalizationTests {
    @Test
    func everyCaseHasANonEmptyDisplayName() {
        for type in GarminSyncFileType.allCases {
            #expect(!type.localizedDisplayName.isEmpty)
        }
    }

    @Test
    func displayNamesMatchLocalizedStrings() {
        #expect(GarminSyncFileType.activity.localizedDisplayName == String(localized: "Activity"))
        #expect(GarminSyncFileType.monitorDaily.localizedDisplayName == String(localized: "Monitor Daily"))
        #expect(GarminSyncFileType.deviceXml.localizedDisplayName == String(localized: "Device XML"))
        #expect(GarminSyncFileType.kpi.localizedDisplayName == String(localized: "KPI"))
        #expect(GarminSyncFileType.unknown.localizedDisplayName == String(localized: "Unknown"))
    }
}
