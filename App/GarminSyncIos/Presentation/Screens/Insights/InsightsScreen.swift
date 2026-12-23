import SwiftUI

@MainActor
struct InsightsScreen: View {
    @ObservedObject var viewModel: InsightsScreenViewModel
    /// Retained because `ContentView` (Phases 1–2 scope) still passes an
    /// accent color; the Field Instrument screens render on the fixed brand
    /// palette of `FieldMeshGradient` instead.
    let accentColor: Color

    var body: some View {
        ZStack(alignment: .top) {
            // Applied here (outermost) so the wash extends under the
            // status bar and the transparent navigation bar.
            FieldMeshGradient()
                .ignoresSafeArea()
            Group {
                if let snapshot = viewModel.snapshot, !snapshot.isEmpty {
                    content(for: snapshot)
                } else {
                    statusContent
                }
            }
        }
        .fieldPageBackground()
        .navigationTitle(String(localized: "Insights"))
        .transparentNavigationBar()
        .task {
            viewModel.load()
        }
    }

    /// Scrollable content with pull-to-refresh; delivery is on-demand only
    /// (D3) — there is no automatic or background refresh.
    @ViewBuilder
    private func content(for snapshot: InsightsSnapshot) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: FieldLayout.sectionGap) {
                if !snapshot.baselineComplete {
                    // While the baseline is incomplete the progress sits in
                    // place of the readiness ring and the insight lists, so
                    // no insight renders with a fabricated baseline.
                    baselineProgress(days: snapshot.baselineDays, target: snapshot.baselineTargetDays)
                } else {
                    if let readiness = snapshot.readiness {
                        readinessRing(readiness: readiness)
                    }
                    if let load = snapshot.trainingLoad {
                        VStack(alignment: .leading, spacing: FieldLayout.spacing4) {
                            trainingLoadRow(result: load, snapshot: snapshot)
                            acwrCaveat
                        }
                    }
                    let hasSleep = snapshot.deepSleepDebt != nil || snapshot.sleepPerformance != nil
                        || snapshot.remTrend != nil || snapshot.sleepRegularity != nil
                    let hasActivity = snapshot.intensityDistribution != nil || snapshot.recoveryGap != nil
                        || snapshot.consistency != nil || snapshot.weeklyStructure != nil
                    if !hasSleep && !hasActivity {
                        balancedPlaceholder
                    } else {
                        if hasSleep {
                            sectionHeader(String(localized: "Sleep"))
                            sleepRows(snapshot: snapshot)
                        }
                        if hasActivity {
                            sectionHeader(String(localized: "Activity"))
                            activityRows(snapshot: snapshot)
                        }
                    }
                }
            }
            .padding(FieldLayout.screenInset)
        }
        .refreshable {
            viewModel.load()
        }
    }

    /// Loading and empty states share the dashboard's scroll pattern so the
    /// content sits in the page flow below the transparent navigation bar.
    private var statusContent: some View {
        ScrollView {
            VStack(spacing: FieldLayout.spacing16) {
                if viewModel.isLoading {
                    ProgressView()
                } else {
                    Text(String(localized: "No synced data yet"))
                        .font(FieldType.body)
                        .foregroundStyle(FieldPalette.labelSecondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(FieldLayout.screenInset)
        }
    }

    // MARK: - Readiness and training load

    /// Bare readiness ring on top, tappable to the readiness detail page.
    private func readinessRing(readiness: ReadinessScore) -> some View {
        NavigationLink {
            ReadinessDetailScreen(readiness: readiness)
        } label: {
            ReadinessRingView(score: readiness.score, band: readiness.band)
                .frame(maxWidth: .infinity)
                .padding(.vertical, FieldLayout.spacing8)
        }
    }

    /// Baseline progress shown while fewer than the target days of data
    /// exist: bare text with a progress indicator, no card.
    private func baselineProgress(days: Int, target: Int) -> some View {
        VStack(alignment: .leading, spacing: FieldLayout.spacing8) {
            Text(String(localized: "Collecting baseline"))
                .font(FieldType.title)
                .foregroundStyle(FieldPalette.labelPrimary)
            Text(
                String(
                    format: NSLocalizedString(
                        "%d of %d days",
                        comment: "Baseline progress"
                    ),
                    days,
                    target
                )
            )
            .font(FieldType.body)
            .foregroundStyle(FieldPalette.labelSecondary)
            ProgressView(value: Double(days) / Double(target))
                .tint(FieldPalette.garminBlue)
        }
    }

    /// A1 Training Load row: ACWR value, tappable to the training load detail
    /// page. The contested-ACWR caveat sits below the row as bare text.
    private func trainingLoadRow(result: TrainingLoadResult, snapshot: InsightsSnapshot) -> some View {
        MetricRow(
            title: String(localized: "Training Load"),
            value: String(
                format: NSLocalizedString("ACWR %.2f", comment: "ACWR value"),
                result.acwr
            ),
            systemImage: "flame.fill",
            destination: TrainingLoadDetailScreen(series: snapshot.workloadDays, result: result)
        )
    }

    /// The contested-ACWR caveat as bare caption text under the training load
    /// row (it also sits on the training load detail page).
    private var acwrCaveat: some View {
        Text(String(localized: "ACWR is scientifically contested and is not an injury predictor."))
            .font(FieldType.caption)
            .foregroundStyle(FieldPalette.labelSecondary)
    }

    // MARK: - Insight rows

    /// Sleep insight rows in display order, with hairline dividers between
    /// the rows that are present.
    @ViewBuilder
    private func sleepRows(snapshot: InsightsSnapshot) -> some View {
        VStack(spacing: 0) {
            if let result = snapshot.deepSleepDebt {
                deepSleepRow(
                    result: result,
                    snapshot: snapshot,
                    showsDivider: snapshot.sleepPerformance != nil || snapshot.remTrend != nil
                        || snapshot.sleepRegularity != nil
                )
            }
            if let result = snapshot.sleepPerformance {
                sleepPerformanceRow(
                    result: result,
                    showsDivider: snapshot.remTrend != nil || snapshot.sleepRegularity != nil
                )
            }
            if let result = snapshot.remTrend {
                remTrendRow(
                    result: result,
                    snapshot: snapshot,
                    showsDivider: snapshot.sleepRegularity != nil
                )
            }
            if let result = snapshot.sleepRegularity {
                sleepRegularityRow(result: result)
            }
        }
    }

    /// Activity insight rows in display order, with hairline dividers between
    /// the rows that are present.
    @ViewBuilder
    private func activityRows(snapshot: InsightsSnapshot) -> some View {
        VStack(spacing: 0) {
            if let result = snapshot.intensityDistribution {
                intensityRow(
                    result: result,
                    snapshot: snapshot,
                    showsDivider: snapshot.recoveryGap != nil || snapshot.consistency != nil
                        || snapshot.weeklyStructure != nil
                )
            }
            if let result = snapshot.recoveryGap {
                recoveryRow(
                    result: result,
                    snapshot: snapshot,
                    showsDivider: snapshot.consistency != nil || snapshot.weeklyStructure != nil
                )
            }
            if let result = snapshot.consistency {
                consistencyRow(result: result, showsDivider: snapshot.weeklyStructure != nil)
            }
            if let result = snapshot.weeklyStructure {
                weeklyStructureRow(result: result)
            }
        }
    }

    /// S1 Deep Sleep Debt row, tappable to its detail page.
    private func deepSleepRow(
        result: DeepSleepDebtResult,
        snapshot: InsightsSnapshot,
        showsDivider: Bool
    ) -> some View {
        MetricRow(
            title: String(localized: "Deep Sleep Debt"),
            value: String(
                format: NSLocalizedString("%d min deficit", comment: "Deep sleep deficit"),
                Int(result.deficitMinutes)
            ),
            systemImage: "moon.zzz.fill",
            destination: DeepSleepDetailScreen(series: snapshot.deepSleepNights, result: result),
            showsDivider: showsDivider
        )
    }

    /// S2 Sleep→Performance Correlation row (value only).
    private func sleepPerformanceRow(result: SleepPerformanceResult, showsDivider: Bool) -> some View {
        MetricRow(
            title: String(localized: "Sleep & Performance"),
            value: String(
                format: NSLocalizedString("r = %.2f", comment: "Sleep-performance correlation"),
                result.pearson
            ),
            systemImage: "chart.line.uptrend.xyaxis",
            showsDivider: showsDivider
        )
    }

    /// S3 REM Trend row, tappable to its detail page.
    private func remTrendRow(
        result: RemTrendResult,
        snapshot: InsightsSnapshot,
        showsDivider: Bool
    ) -> some View {
        MetricRow(
            title: String(localized: "REM Trend"),
            value: String(
                format: NSLocalizedString("%d%% REM", comment: "REM share"),
                Int(result.lastRemPercent)
            ),
            systemImage: "moon.stars.fill",
            destination: RemTrendDetailScreen(series: snapshot.remNights, result: result),
            showsDivider: showsDivider
        )
    }

    /// S4 Sleep Regularity row (value only).
    private func sleepRegularityRow(result: SleepRegularityResult) -> some View {
        MetricRow(
            title: String(localized: "Sleep Regularity"),
            value: String(
                format: NSLocalizedString("%d min variation", comment: "Sleep start variation"),
                Int(result.startTimeStdDevMinutes)
            ),
            systemImage: "clock.fill"
        )
    }

    /// A2 Intensity Distribution row, tappable to its detail page.
    private func intensityRow(
        result: IntensityResult,
        snapshot: InsightsSnapshot,
        showsDivider: Bool
    ) -> some View {
        MetricRow(
            title: String(localized: "Intensity Distribution"),
            value: String(
                format: NSLocalizedString("%d%% vigorous", comment: "Vigorous share"),
                Int(result.vigorousPercent)
            ),
            systemImage: "flame.fill",
            destination: IntensityDetailScreen(series: snapshot.intensityDays, result: result),
            showsDivider: showsDivider
        )
    }

    /// A3 Recovery Gap row, tappable to its detail page.
    private func recoveryRow(
        result: RecoveryGapResult,
        snapshot: InsightsSnapshot,
        showsDivider: Bool
    ) -> some View {
        MetricRow(
            title: String(localized: "Recovery Gap"),
            value: String(
                format: NSLocalizedString("%d suppressed nights", comment: "Suppressed night count"),
                result.suppressedNights
            ),
            systemImage: "heart.circle.fill",
            destination: RecoveryDetailScreen(series: snapshot.nocturnalHrv, result: result),
            showsDivider: showsDivider
        )
    }

    /// A4 Consistency vs Intensity row (value only).
    private func consistencyRow(result: ConsistencyResult, showsDivider: Bool) -> some View {
        MetricRow(
            title: String(localized: "Consistency vs Intensity"),
            value: String(
                format: NSLocalizedString(
                    "CV %.2f / %.2f",
                    comment: "Steps and vigorous coefficients of variation"
                ),
                result.stepsCV,
                result.vigorousCV
            ),
            systemImage: "scope",
            showsDivider: showsDivider
        )
    }

    /// A5 Weekly Structure row (value only), with the suggestions as bare
    /// caption text below the row — there is no detail page for them.
    private func weeklyStructureRow(result: WeeklyStructureResult) -> some View {
        VStack(alignment: .leading, spacing: FieldLayout.spacing4) {
            MetricRow(
                title: String(localized: "Weekly Structure"),
                value: String(
                    format: NSLocalizedString("%d training days", comment: "Training day count"),
                    result.trainingDays
                ),
                systemImage: "calendar"
            )
            if !result.suggestions.isEmpty {
                Text(
                    result.suggestions.map { WeeklySuggestionMapper.label(for: $0) }
                        .joined(separator: ", ")
                )
                .font(FieldType.caption)
                .foregroundStyle(FieldPalette.labelSecondary)
            }
        }
    }

    // MARK: - Placeholders and headers

    /// Empty state shown when no insight fired: bare text, no card.
    private var balancedPlaceholder: some View {
        VStack(alignment: .leading, spacing: FieldLayout.spacing8) {
            Text(String(localized: "All metrics balanced"))
                .font(FieldType.title)
                .foregroundStyle(FieldPalette.labelPrimary)
            Text(String(localized: "Sleep and activity trends are consistent with your baseline."))
                .font(FieldType.body)
                .foregroundStyle(FieldPalette.labelSecondary)
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(FieldType.title)
            .foregroundStyle(FieldPalette.labelPrimary)
    }
}
