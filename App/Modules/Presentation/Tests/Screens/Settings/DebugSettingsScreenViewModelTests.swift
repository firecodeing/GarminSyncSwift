import Foundation
import Testing
@testable import Domain
@testable import Presentation

#if DEBUG
@MainActor
struct DebugSettingsScreenViewModelTests {
    @Test
    func debugLoggingStartsFromInjectedValue() {
        let sut = DebugSettingsScreenViewModel(
            persistenceService: nil,
            reloadStats: {},
            debugLoggingEnabled: true,
            onDebugLoggingChanged: { _ in }
        )

        #expect(sut.debugLoggingEnabled)
    }

    @Test
    func debugLoggingInitDoesNotWriteBackThroughClosure() {
        var callCount = 0
        let sut = DebugSettingsScreenViewModel(
            persistenceService: nil,
            reloadStats: {},
            debugLoggingEnabled: true,
            onDebugLoggingChanged: { _ in callCount += 1 }
        )

        #expect(sut.debugLoggingEnabled)
        #expect(callCount == 0)
    }

    @Test
    func debugLoggingToggleForwardsNewValueThroughClosure() {
        var received: [Bool] = []
        let sut = DebugSettingsScreenViewModel(
            persistenceService: nil,
            reloadStats: {},
            debugLoggingEnabled: false,
            onDebugLoggingChanged: { received.append($0) }
        )

        sut.debugLoggingEnabled = true
        sut.debugLoggingEnabled = false

        #expect(received == [true, false])
    }
}
#endif
