import Domain
import Foundation

@MainActor
public final class InsightsScreenViewModel: ObservableObject {
    @Published var snapshot: InsightsSnapshot?
    @Published var isLoading = false
    /// The device whose persisted data the insights render: the connected
    /// watch, or the last known device while disconnected.
    @Published var dataDeviceId: String?

    private let useCase: HealthInsightsUseCaseProtocol
    /// Structured subscription to the data-device stream; cancelled with
    /// the view model. The loop body writes `@Published` state, so the
    /// task keeps the inherited Main-actor entry.
    private var stateTask: Task<Void, Never>?
    private var insightsTask: Task<Void, Never>?

    public init(useCase: HealthInsightsUseCaseProtocol, stateUseCase: DashboardStateUseCaseProtocol) {
        self.useCase = useCase
        let state = stateUseCase.execute()
        stateTask = Task { [weak self] in
            for await value in state.dataDeviceId {
                guard let self else { break }
                self.dataDeviceId = value
                if value == nil {
                    // No data device known: clear the snapshot; loading stays
                    // on-demand. A disconnect alone keeps the last known id,
                    // so persisted insights stay visible.
                    self.insightsTask?.cancel()
                    self.snapshot = nil
                    self.isLoading = false
                }
            }
        }
    }

    /// Reloads the insights snapshot for the data device, or clears it when
    /// no data device is known. On-demand only (D3): called when the tab
    /// appears, on pull-to-refresh, and after a manual FIT import wrote
    /// new data. The 30-day aggregation runs in a `@concurrent` task and
    /// hops back via `MainActor.run` only for the UI-owned `@Published`
    /// mutation.
    public func load() {
        insightsTask?.cancel()
        guard let deviceId = dataDeviceId else {
            snapshot = nil
            isLoading = false
            return
        }
        isLoading = true
        let useCase = useCase
        insightsTask = Task { @concurrent in
            let snapshot = await useCase.execute(deviceId: deviceId, now: Date())
            await MainActor.run { [weak self] in
                guard let self, !Task.isCancelled else { return }
                self.snapshot = snapshot
                self.isLoading = false
            }
        }
    }

    // MARK: - Insight display values

    /// Whether any sleep insight fired in the snapshot — gates the Sleep
    /// section versus the balanced placeholder.
    func hasSleepInsights(for snapshot: InsightsSnapshot) -> Bool {
        snapshot.deepSleepDebt != nil || snapshot.sleepPerformance != nil
            || snapshot.remTrend != nil || snapshot.sleepRegularity != nil
    }

    /// Whether any activity insight fired in the snapshot — gates the
    /// Activity section versus the balanced placeholder.
    func hasActivityInsights(for snapshot: InsightsSnapshot) -> Bool {
        snapshot.intensityDistribution != nil || snapshot.recoveryGap != nil
            || snapshot.consistency != nil || snapshot.weeklyStructure != nil
    }

    /// Which placeholder the no-insights slot renders. When the trailing
    /// week lacks minute data the computers had no input, so "no insight
    /// fired" means insufficient data rather than balanced trends. When the
    /// week was recorded but every day is a rest day (all recorded minutes
    /// are zero) the week-scale computers bail on a zero total, so the
    /// balanced claim is unverifiable and a distinct rest-week placeholder
    /// renders instead.
    func placeholderKind(for snapshot: InsightsSnapshot) -> InsightsPlaceholderKind {
        guard snapshot.activityMinutesSufficient else { return .insufficientData }
        return totalRecordedActivityMinutes(for: snapshot) > 0 ? .balanced : .noRecordedActivity
    }

    /// Total moderate plus vigorous minutes recorded across the snapshot's
    /// intensity days. Zero means the trailing week was recorded but contains
    /// only rest days — reusable by the activity cards, which also bail on a
    /// zero total.
    func totalRecordedActivityMinutes(for snapshot: InsightsSnapshot) -> Double {
        snapshot.intensityDays.reduce(0) { $0 + $1.moderateMinutes + $1.vigorousMinutes }
    }

    /// Whether the Activity section is absent for lack of input rather than
    /// a genuinely empty result: no activity insight fired and the snapshot
    /// records no positive activity minutes (missing minute fields or an
    /// all-zero week). The section then needs an explanatory note. When
    /// positive minutes exist but no threshold crossed, the absence needs
    /// none. recoveryGap is HRV-driven and can fire without any minutes, so
    /// the decision keys on section absence plus a zero minute total, not
    /// on minutes alone.
    func shouldExplainMissingActivitySection(for snapshot: InsightsSnapshot) -> Bool {
        !hasActivityInsights(for: snapshot) && totalRecordedActivityMinutes(for: snapshot) == 0
    }

    /// Baseline progress under the header, e.g. "20 of 14 days".
    func baselineProgressText(days: Int, target: Int) -> String {
        String(
            format: NSLocalizedString("%d of %d days", comment: "Baseline progress"),
            days,
            target
        )
    }

    /// The baseline progress bar's fraction, clamped to a zero denominator
    /// — the progress is never fabricated when the target is unknown.
    func baselineProgressFraction(days: Int, target: Int) -> Double {
        target > 0 ? Double(days) / Double(target) : 0
    }

    /// A1 Training Load row value, e.g. "ACWR 1.24".
    func trainingLoadValue(for result: TrainingLoadResult) -> String {
        String(format: NSLocalizedString("ACWR %.2f", comment: "ACWR value"), result.acwr)
    }

    /// S1 Deep Sleep Debt row value, e.g. "45 min deficit".
    func deepSleepDebtValue(for result: DeepSleepDebtResult) -> String {
        String(
            format: NSLocalizedString("%d min deficit", comment: "Deep sleep deficit"),
            Int(result.deficitMinutes)
        )
    }

    /// S2 Sleep→Performance Correlation row value, e.g. "r = 0.42".
    func sleepPerformanceValue(for result: SleepPerformanceResult) -> String {
        String(
            format: NSLocalizedString("r = %.2f", comment: "Sleep-performance correlation"),
            result.pearson
        )
    }

    /// S3 REM Trend row value, e.g. "22% REM".
    func remTrendValue(for result: RemTrendResult) -> String {
        String(format: NSLocalizedString("%d%% REM", comment: "REM share"), Int(result.lastRemPercent))
    }

    /// S4 Sleep Regularity row value, e.g. "35 min variation".
    func sleepRegularityValue(for result: SleepRegularityResult) -> String {
        String(
            format: NSLocalizedString("%d min variation", comment: "Sleep start variation"),
            Int(result.startTimeStdDevMinutes)
        )
    }

    /// A2 Intensity Distribution row value, e.g. "18% vigorous".
    func intensityValue(for result: IntensityResult) -> String {
        String(
            format: NSLocalizedString("%d%% vigorous", comment: "Vigorous share"),
            Int(result.vigorousPercent)
        )
    }

    /// A3 Recovery Gap row value, e.g. "3 suppressed nights".
    func recoveryGapValue(for result: RecoveryGapResult) -> String {
        String(
            format: NSLocalizedString("%d suppressed nights", comment: "Suppressed night count"),
            result.suppressedNights
        )
    }

    /// A4 Consistency vs Intensity row value, e.g. "CV 0.31 / 0.42".
    func consistencyValue(for result: ConsistencyResult) -> String {
        String(
            format: NSLocalizedString(
                "CV %.2f / %.2f",
                comment: "Steps and vigorous coefficients of variation"
            ),
            result.stepsCV,
            result.vigorousCV
        )
    }

    /// A5 Weekly Structure row value, e.g. "4 training days".
    func weeklyStructureValue(for result: WeeklyStructureResult) -> String {
        String(
            format: NSLocalizedString("%d training days", comment: "Training day count"),
            result.trainingDays
        )
    }

    /// A5 Weekly Structure suggestions below the row, e.g. "add intervals, sleep earlier".
    func weeklySuggestionsText(for result: WeeklyStructureResult) -> String {
        result.suggestions.map { WeeklySuggestionMapper.label(for: $0) }
            .joined(separator: ", ")
    }
}

/// Which placeholder the no-insights slot renders: `balanced` asserts
/// trends are consistent with the baseline; `insufficientData` honestly
/// reports that the activity-minute input is missing; `noRecordedActivity`
/// reports that the recorded week contains only rest days, so no activity
/// trend can be verified.
enum InsightsPlaceholderKind {
    case balanced
    case insufficientData
    case noRecordedActivity
}
