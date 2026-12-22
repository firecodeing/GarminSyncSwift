import SwiftUI

@MainActor
struct InsightsView: View {
    @ObservedObject var viewModel: InsightsViewModel
    let accentColor: Color

    var body: some View {
        ZStack(alignment: .top) {
            // Applied here (outermost) so the gradient extends under the
            // status bar and the transparent navigation bar.
            PageMeshGradient(accent: accentColor)
                .ignoresSafeArea()
            Group {
                if let snapshot = viewModel.snapshot, !snapshot.isEmpty {
                    content(for: snapshot)
                } else {
                    statusContent
                }
            }
        }
        .background(Color(.systemGroupedBackground))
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
            VStack(alignment: .leading, spacing: 16) {
                if !snapshot.baselineComplete {
                    // While the baseline is incomplete the progress card
                    // replaces the readiness card and the insight lists, so
                    // no insight renders with a fabricated baseline.
                    baselineProgressCard(days: snapshot.baselineDays, target: snapshot.baselineTargetDays)
                } else {
                    if let readiness = snapshot.readiness {
                        readinessCard(readiness: readiness)
                    }
                    if let load = snapshot.trainingLoad {
                        trainingLoadCard(result: load, snapshot: snapshot)
                    }
                    let hasSleep = snapshot.deepSleepDebt != nil || snapshot.sleepPerformance != nil
                        || snapshot.remTrend != nil || snapshot.sleepRegularity != nil
                    let hasActivity = snapshot.intensityDistribution != nil || snapshot.recoveryGap != nil
                        || snapshot.consistency != nil || snapshot.weeklyStructure != nil
                    if !hasSleep && !hasActivity {
                        balancedCard
                    } else {
                        if hasSleep {
                            sectionHeader(String(localized: "Sleep"))
                            if let result = snapshot.deepSleepDebt {
                                deepSleepCard(result: result, snapshot: snapshot)
                            }
                            if let result = snapshot.sleepPerformance {
                                sleepPerformanceCard(result: result)
                            }
                            if let result = snapshot.remTrend {
                                remTrendCard(result: result, snapshot: snapshot)
                            }
                            if let result = snapshot.sleepRegularity {
                                sleepRegularityCard(result: result)
                            }
                        }
                        if hasActivity {
                            sectionHeader(String(localized: "Activity"))
                            if let result = snapshot.intensityDistribution {
                                intensityCard(result: result, snapshot: snapshot)
                            }
                            if let result = snapshot.recoveryGap {
                                recoveryCard(result: result, snapshot: snapshot)
                            }
                            if let result = snapshot.consistency {
                                consistencyCard(result: result)
                            }
                            if let result = snapshot.weeklyStructure {
                                weeklyStructureCard(result: result)
                            }
                        }
                    }
                }
            }
            .padding()
        }
        .scrollContentBackground(.hidden)
        .refreshable {
            viewModel.load()
        }
    }

    /// Loading and empty states share the dashboard's scroll pattern so the
    /// content sits in the page flow below the transparent navigation bar.
    private var statusContent: some View {
        ScrollView {
            VStack(spacing: 16) {
                if viewModel.isLoading {
                    ProgressView()
                } else {
                    noDataCard
                }
            }
            .padding()
        }
        .scrollContentBackground(.hidden)
    }

    // MARK: - Cards

    /// Readiness ring card on top, tappable to the readiness detail page.
    private func readinessCard(readiness: ReadinessScore) -> some View {
        NavigationLink {
            ReadinessDetailView(readiness: readiness)
        } label: {
            CardSurface {
                ReadinessRingView(score: readiness.score, band: readiness.band)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    /// Baseline progress card shown while fewer than the target days of data
    /// exist.
    private func baselineProgressCard(days: Int, target: Int) -> some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                Text(String(localized: "Collecting baseline"))
                    .font(.headline)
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
                .foregroundStyle(.secondary)
                ProgressView(value: Double(days) / Double(target))
            }
        }
    }

    /// A1 Training Load card: ACWR value, band, and the contested-ACWR
    /// caveat; tappable to the training load detail page.
    private func trainingLoadCard(result: TrainingLoadResult, snapshot: InsightsSnapshot) -> some View {
        NavigationLink {
            TrainingLoadDetailView(series: snapshot.workloadDays, result: result)
        } label: {
            insightCard(
                title: String(localized: "Training Load"),
                value: String(
                    format: NSLocalizedString("ACWR %.2f", comment: "ACWR value"),
                    result.acwr
                ),
                subtitle: bandLabel(result.band),
                caption: String(
                    localized: "ACWR is scientifically contested and is not an injury predictor."
                ),
                systemImage: "flame.fill",
                tint: Color(.systemOrange),
                chevron: true
            )
        }
    }

    /// S1 Deep Sleep Debt card, tappable to its detail page.
    private func deepSleepCard(result: DeepSleepDebtResult, snapshot: InsightsSnapshot) -> some View {
        NavigationLink {
            DeepSleepDetailView(series: snapshot.deepSleepNights, result: result)
        } label: {
            insightCard(
                title: String(localized: "Deep Sleep Debt"),
                value: String(
                    format: NSLocalizedString("%d min deficit", comment: "Deep sleep deficit"),
                    Int(result.deficitMinutes)
                ),
                subtitle: String(
                    format: NSLocalizedString(
                        "7-night average %d min vs %d min baseline",
                        comment: "Deep sleep debt summary"
                    ),
                    Int(result.averageDeepMinutes),
                    Int(result.baselineDeepMinutes)
                ),
                systemImage: "moon.zzz.fill",
                tint: Color(.systemIndigo),
                chevron: true
            )
        }
    }

    /// S2 Sleep→Performance Correlation card (value only).
    private func sleepPerformanceCard(result: SleepPerformanceResult) -> some View {
        insightCard(
            title: String(localized: "Sleep & Performance"),
            value: String(
                format: NSLocalizedString("r = %.2f", comment: "Sleep-performance correlation"),
                result.pearson
            ),
            subtitle: String(
                format: NSLocalizedString("%d night/day pairs", comment: "Correlation pair count"),
                result.pairCount
            ),
            systemImage: "chart.line.uptrend.xyaxis",
            tint: Color(.systemBlue)
        )
    }

    /// S3 REM Trend card, tappable to its detail page.
    private func remTrendCard(result: RemTrendResult, snapshot: InsightsSnapshot) -> some View {
        NavigationLink {
            RemTrendDetailView(series: snapshot.remNights, result: result)
        } label: {
            insightCard(
                title: String(localized: "REM Trend"),
                value: String(
                    format: NSLocalizedString("%d%% REM", comment: "REM share"),
                    Int(result.lastRemPercent)
                ),
                subtitle: String(
                    format: NSLocalizedString("%d pts below baseline", comment: "REM trend drop"),
                    Int(result.dropPoints)
                ),
                systemImage: "moon.stars.fill",
                tint: Color(.systemPurple),
                chevron: true
            )
        }
    }

    /// S4 Sleep Regularity card (value only).
    private func sleepRegularityCard(result: SleepRegularityResult) -> some View {
        insightCard(
            title: String(localized: "Sleep Regularity"),
            value: String(
                format: NSLocalizedString("%d min variation", comment: "Sleep start variation"),
                Int(result.startTimeStdDevMinutes)
            ),
            subtitle: String(
                format: NSLocalizedString("%d nights", comment: "Night count"),
                result.nightCount
            ),
            systemImage: "clock.fill",
            tint: Color(.systemTeal)
        )
    }

    /// A2 Intensity Distribution card, tappable to its detail page.
    private func intensityCard(result: IntensityResult, snapshot: InsightsSnapshot) -> some View {
        NavigationLink {
            IntensityDetailView(series: snapshot.intensityDays, result: result)
        } label: {
            insightCard(
                title: String(localized: "Intensity Distribution"),
                value: String(
                    format: NSLocalizedString("%d%% vigorous", comment: "Vigorous share"),
                    Int(result.vigorousPercent)
                ),
                subtitle: String(
                    format: NSLocalizedString(
                        "%d min vigorous of %d min",
                        comment: "Intensity totals"
                    ),
                    Int(result.totalVigorousMinutes),
                    Int(result.totalModerateMinutes + result.totalVigorousMinutes)
                ),
                systemImage: "flame.fill",
                tint: Color(.systemOrange),
                chevron: true
            )
        }
    }

    /// A3 Recovery Gap card, tappable to its detail page.
    private func recoveryCard(result: RecoveryGapResult, snapshot: InsightsSnapshot) -> some View {
        NavigationLink {
            RecoveryDetailView(series: snapshot.nocturnalHrv, result: result)
        } label: {
            insightCard(
                title: String(localized: "Recovery Gap"),
                value: String(
                    format: NSLocalizedString("%d suppressed nights", comment: "Suppressed night count"),
                    result.suppressedNights
                ),
                subtitle: String(
                    format: NSLocalizedString("Nocturnal HRV baseline %d ms", comment: "HRV baseline"),
                    Int(result.baselineHrv)
                ),
                systemImage: "heart.circle.fill",
                tint: Color(.systemTeal),
                chevron: true
            )
        }
    }

    /// A4 Consistency vs Intensity card (value only).
    private func consistencyCard(result: ConsistencyResult) -> some View {
        insightCard(
            title: String(localized: "Consistency vs Intensity"),
            value: String(
                format: NSLocalizedString(
                    "CV %.2f / %.2f",
                    comment: "Steps and vigorous coefficients of variation"
                ),
                result.stepsCV,
                result.vigorousCV
            ),
            subtitle: String(localized: "steps / vigorous"),
            systemImage: "scope",
            tint: Color(.systemGreen)
        )
    }

    /// A5 Weekly Structure card (value only).
    private func weeklyStructureCard(result: WeeklyStructureResult) -> some View {
        insightCard(
            title: String(localized: "Weekly Structure"),
            value: String(
                format: NSLocalizedString("%d training days", comment: "Training day count"),
                result.trainingDays
            ),
            subtitle: result.suggestions.map(suggestionLabel).joined(separator: ", "),
            systemImage: "calendar",
            tint: Color(.systemBlue)
        )
    }

    /// Empty state shown when no insight fired.
    private var balancedCard: some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                Text(String(localized: "All metrics balanced"))
                    .font(.headline)
                Text(String(localized: "Sleep and activity trends are consistent with your baseline."))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    /// Placeholder shown when there is no synced data at all.
    private var noDataCard: some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                Text(String(localized: "Insights"))
                    .font(.headline)
                Text(String(localized: "No synced data yet"))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.headline)
            .padding(.top, 8)
    }

    /// MetricCardView-pattern card: tinted SF Symbol badge, title, value,
    /// optional subtitle and caption, optional chevron.
    private func insightCard(
        title: String,
        value: String,
        subtitle: String? = nil,
        caption: String? = nil,
        systemImage: String,
        tint: Color,
        chevron: Bool = false
    ) -> some View {
        CardSurface {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 12) {
                    Image(systemName: systemImage)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Color.white)
                        .frame(width: 40, height: 40)
                        .background(tint, in: RoundedRectangle(cornerRadius: 10))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(value)
                            .font(.title2.bold())
                        if let subtitle {
                            Text(subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if chevron {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }
                if let caption {
                    Text(caption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(value)")
    }

    private func bandLabel(_ band: AcwrBand) -> String {
        switch band {
        case .high:
            return String(localized: "High")
        case .low:
            return String(localized: "Low")
        case .sustainable:
            return String(localized: "Sustainable")
        case .intermediate:
            return String(localized: "Intermediate")
        }
    }

    private func suggestionLabel(_ suggestion: WeeklySuggestion) -> String {
        switch suggestion {
        case .noRestDay:
            return String(localized: "No rest day")
        case .tooManyTrainingDays:
            return String(localized: "6+ training days")
        case .longestDayDominant:
            return String(localized: "One dominant day")
        case .clusteredRestDays:
            return String(localized: "Rest days clustered")
        }
    }
}
