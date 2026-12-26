import SwiftUI
import Testing
@testable import Domain
@testable import Presentation

/// Locks the restyled `DateNavRow` geometry (AC-P13): the previous/next
/// buttons render at the HTML 34 × 32 pt visual size while their hit
/// areas expand to at least the 44 pt accessibility touch-target floor.
struct DateNavRowTests {
    @Test
    func buttonsRenderAtTheHtmlVisualSize() {
        #expect(DateNavRow.buttonWidth == 34)
        #expect(DateNavRow.buttonHeight == 32)
    }

    @Test
    func hitAreasMeetTheTouchTargetFloor() {
        #expect(DateNavRow.hitArea >= 44)
        #expect(DateNavRow.hitArea >= DateNavRow.buttonWidth)
        #expect(DateNavRow.hitArea >= DateNavRow.buttonHeight)
    }
}
