import Testing
@testable import Domain
@testable import Presentation

struct TransientAlertPresentationMapperTests {
    @Test
    func persistFailedMapsToSyncErrorTitle() {
        let alert = TransientAlert.persistFailed(fileType: .monitorDaily)

        #expect(TransientAlertPresentationMapper.title(for: alert) == String(localized: "Sync Error"))
    }

    @Test
    func persistFailedMapsToLocalizedMessageWithDisplayName() {
        let alert = TransientAlert.persistFailed(fileType: .monitorDaily)

        #expect(
            TransientAlertPresentationMapper.message(for: alert)
                == String(
                    format: String(localized: "Could not save %@"),
                    String(localized: "Monitor Daily")
                )
        )
    }

    @Test
    func persistFailedMessageUsesTheAlertFileTypeDisplayName() {
        let activity = TransientAlert.persistFailed(fileType: .activity)
        let sleep = TransientAlert.persistFailed(fileType: .sleep)

        #expect(
            TransientAlertPresentationMapper.message(for: activity)
                == String(format: String(localized: "Could not save %@"), String(localized: "Activity"))
        )
        #expect(
            TransientAlertPresentationMapper.message(for: sleep)
                == String(format: String(localized: "Could not save %@"), String(localized: "Sleep"))
        )
    }
}
