import SwiftUI

/// Quiet hero metric for Field Instrument screens: a small label above a
/// large monospace number with an optional unit beside it and an optional
/// caption below, on no background. Place it on the page background (see
/// `FieldPageBackground`); the value applies `.minimumScaleFactor` so large
/// numbers never clip, per the `FieldType.hero` contract.
struct HeroMetric: View {
    let label: String
    let value: String
    let unit: String?
    let caption: String?

    init(label: String, value: String, unit: String? = nil, caption: String? = nil) {
        self.label = label
        self.value = value
        self.unit = unit
        self.caption = caption
    }

    var body: some View {
        VStack(alignment: .leading, spacing: FieldLayout.spacing4) {
            Text(label)
                .font(FieldType.label)
                .tracking(FieldType.labelTracking)
                .foregroundStyle(FieldPalette.labelSecondary)
            HStack(alignment: .firstTextBaseline, spacing: FieldLayout.spacing4) {
                Text(value)
                    .font(FieldType.hero)
                    .foregroundStyle(FieldPalette.labelPrimary)
                    .minimumScaleFactor(0.5)
                if let unit {
                    Text(unit)
                        .font(FieldType.label)
                        .foregroundStyle(FieldPalette.labelSecondary)
                }
            }
            if let caption {
                Text(caption)
                    .font(FieldType.caption)
                    .foregroundStyle(FieldPalette.labelSecondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityLabel)
    }

    /// Combined VoiceOver label, e.g. "Heart Rate, 72 bpm. Last 7 days".
    private var accessibilityLabel: String {
        let valueText: String
        if let unit {
            valueText = String(localized: "\(value) \(unit)")
        } else {
            valueText = value
        }
        if let caption {
            return String(localized: "\(label), \(valueText). \(caption)")
        }
        return String(localized: "\(label), \(valueText)")
    }
}
