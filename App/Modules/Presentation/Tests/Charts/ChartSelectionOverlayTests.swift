import SwiftUI
import Testing
@testable import Domain
@testable import Presentation

/// Locks the shared touch-inspection overlay's mapping and threshold
/// behavior (AC-A2): the 40 pt horizontal-drag threshold separates
/// navigation from inspection, and the x-mapping accounts for a left
/// plot inset so the tooltip always reports the data point under the
/// finger.
@MainActor
struct ChartSelectionOverlayTests {
    private let frame = CGRect(x: 0, y: 0, width: 300, height: 120)

    // MARK: Threshold

    @Test
    func subThresholdDragInspectsInsteadOfNavigating() {
        #expect(!ChartSelectionOverlay.isNavigationDrag(translation: CGSize(width: 39.9, height: 0)))
        #expect(!ChartSelectionOverlay.isNavigationDrag(translation: CGSize(width: -39, height: 0)))
        #expect(ChartSelectionOverlay.direction(translation: CGSize(width: 39, height: 0)) == nil)
    }

    @Test
    func superThresholdHorizontalDragNavigates() {
        #expect(ChartSelectionOverlay.isNavigationDrag(translation: CGSize(width: 40, height: 0)))
        #expect(ChartSelectionOverlay.direction(translation: CGSize(width: 40, height: 0)) == .previous)
        #expect(ChartSelectionOverlay.direction(translation: CGSize(width: -60, height: 0)) == .next)
    }

    @Test
    func verticalDragsDoNotNavigate() {
        #expect(!ChartSelectionOverlay.isNavigationDrag(translation: CGSize(width: 50, height: 80)))
        #expect(ChartSelectionOverlay.direction(translation: CGSize(width: 50, height: 80)) == nil)
    }

    @Test
    func thresholdConstantIsFortyPoints() {
        #expect(ChartSelectionOverlay.navigationDragThreshold == 40)
    }

    // MARK: Selection mapping

    @Test
    func touchAtLeftEdgeSelectsTheFirstPoint() throws {
        let index = try #require(ChartSelectionOverlay.selectedIndex(atX: 0, frame: frame, inset: 0, count: 10))
        #expect(index == 0)
    }

    @Test
    func touchAtRightEdgeSelectsTheLastPoint() throws {
        let index = try #require(ChartSelectionOverlay.selectedIndex(atX: 300, frame: frame, inset: 0, count: 10))
        #expect(index == 9)
    }

    @Test
    func outOfBoundsTouchesClampToTheNearestEdge() throws {
        let left = try #require(ChartSelectionOverlay.selectedIndex(atX: -20, frame: frame, inset: 0, count: 10))
        #expect(left == 0)
        let right = try #require(ChartSelectionOverlay.selectedIndex(atX: 400, frame: frame, inset: 0, count: 10))
        #expect(right == 9)
    }

    @Test
    func selectionAccountsForTheLeftPlotInset() throws {
        let count = 10
        let inset: CGFloat = 40
        // The same plot-space position resolves to the same point with
        // and without the inset.
        let withInset = try #require(
            ChartSelectionOverlay.selectedIndex(atX: 60 + inset, frame: frame, inset: inset, count: count)
        )
        let withoutInset = try #require(
            ChartSelectionOverlay.selectedIndex(atX: 60, frame: frame, inset: 0, count: count)
        )
        #expect(withInset == withoutInset)
    }

    @Test
    func touchesInsideTheInsetSelectTheFirstPoint() throws {
        let index = try #require(
            ChartSelectionOverlay.selectedIndex(atX: 5, frame: frame, inset: 40, count: 10)
        )
        #expect(index == 0)
    }

    @Test
    func emptySeriesHasNoSelection() {
        #expect(ChartSelectionOverlay.selectedIndex(atX: 100, frame: frame, inset: 0, count: 0) == nil)
    }
}
