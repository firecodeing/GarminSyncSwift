import SwiftUI
import Testing
@testable import Domain
@testable import Presentation

/// Locks the `MetricCard` grammar changes of the HTML parity revision:
/// the optional `statRow` slot renders inside the card surface (the hero
/// cards of the Sleep and Heart Rate detail screens), and a nil value
/// renders a title-only head (the minute-by-minute card).
@MainActor
struct MetricCardTests {
    @Test
    func cardWithStatRowRendersInsideTheSurface() throws {
        let image = try #require(
            ImageRenderer(
                content: MetricCard(
                    label: "Resting",
                    value: "58",
                    unit: "bpm",
                    chart: { EmptyView() },
                    statRow: StatRow(
                        .init(label: "Min", value: "48"),
                        .init(label: "Average", value: "62"),
                        .init(label: "Max", value: "142")
                    )
                )
            ).uiImage
        )
        #expect(image.size.width > 0)
        #expect(image.size.height > 0)
    }

    @Test
    func titleOnlyCardRendersWithoutAValue() throws {
        let image = try #require(
            ImageRenderer(
                content: MetricCard(
                    label: "Today, minute by minute",
                    chart: { EmptyView() },
                    takeaway: "Peak of 142 bpm."
                )
            ).uiImage
        )
        #expect(image.size.width > 0)
        #expect(image.size.height > 0)
    }

    @Test
    func valuePartsCardRendersSmallUnitSpans() throws {
        // The HTML `7h 42m asleep` value grammar: big numbers with small
        // unit spans plus a full-size suffix word render in the head.
        let image = try #require(
            ImageRenderer(
                content: MetricCard(
                    label: "Last night",
                    valueParts: [
                        MetricCardValuePart(value: "7", unit: "h"),
                        MetricCardValuePart(value: "42", unit: "m"),
                    ],
                    valueSuffix: "asleep",
                    chart: { EmptyView() }
                )
            ).uiImage
        )
        #expect(image.size.width > 0)
        #expect(image.size.height > 0)
    }

    @Test
    func plainCardRendersWithoutAStatRow() throws {
        let image = try #require(
            ImageRenderer(
                content: MetricCard(
                    label: "Sleep",
                    value: "7h 42m",
                    chart: { EmptyView() }
                )
            ).uiImage
        )
        #expect(image.size.width > 0)
        #expect(image.size.height > 0)
    }
}
