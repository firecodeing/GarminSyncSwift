# Plan

## Overview and goal

`FitParserRegistry` produces `.hrv` and `.vitals` results, but
`GarminFileSyncService.exportToHealthKit` drops them (`default: break`), and
`HealthKitExporter.shareTypes` does not request write access for the matching
HealthKit types. This plan closes the gap end to end:

1. Request write access for the missing HealthKit quantity types
   (`heartRateVariabilitySDNN`, `bodyMass`, `bodyFatPercentage`, and
   `bodyMassIndex` — see decision D3). Blood pressure export is dropped at
   user request (decision D4).
2. Add export methods for HRV samples and weight samples to
   `HealthKitExporter`, following the existing `exportActivitySample` /
   `exportSleepSession(_:)` patterns.
3. Expose the methods through the `HealthKitRepository` protocol and its
   `HealthKitExportService` implementation.
4. Wire the `.hrv` and `.vitals` cases of `exportToHealthKit` so downloaded
   HRV/vitals FIT files export their samples during sync (the `.vitals` case
   exports weights only).
5. Update the test stub and add focused tests.

Scope decision D1 (user-approved, not re-opened): full export flow — extend
`shareTypes` AND implement the export methods wired into the sync pipeline,
with blood pressure export dropped per the user's revision (decision D4).

## Decisions

| ID | Decision | Rationale |
|----|----------|-----------|
| D1 | Full export flow: extend `shareTypes` and implement export methods | User-approved scope decision |
| D2 | Skip `FitHrvData.summaries` (weeklyAverage, lastNightAverage, baseline ranges); export only `hrvSamples` | Summaries are aggregates, not individual SDNN measurements. Writing them as `heartRateVariabilitySDNN` samples would mix weekly averages into the per-measurement time series and misrepresent them to HealthKit consumers; the averages are also derivable from the exported samples |
| D3 | Weight samples export `bodyMass` (primary) plus `bodyFatPercentage` and `bodyMassIndex` when the fields are present; both extra identifiers are added to `shareTypes` | D1 approved the full export flow and the FIT weight-scale message carries these fields; the revised R1 scope names exactly these four identifiers |
| D4 | Blood pressure export dropped entirely at user request: no `bloodPressureSystolic`/`bloodPressureDiastolic` share types, no exporter method, no protocol method, no `.vitals` blood-pressure wiring, no tests | User decision on revision; `FitBloodPressureSample` data is still persisted locally by the existing SwiftData persistence path |
| A1 | Assumption: `FitWeightSample.weight` is kilograms per the FIT profile | Verify against `FITSwiftSDK` `WeightScaleMesg.getWeight()` during build; if the SDK returns another unit, adjust the `HKUnit` and record a deviation |

## HealthKit type mappings

| Fit source | HealthKit identifier | `HKUnit` | Notes |
|------------|---------------------|----------|-------|
| `FitHrvSample.value` (milliseconds) | `HKQuantityType[.heartRateVariabilitySDNN]` | `HKUnit.secondUnit(with: .milli)` | One sample per `FitHrvSample` with non-nil timestamp and value |
| `FitWeightSample.weight` (kilograms, assumption A1) | `HKQuantityType[.bodyMass]` | `HKUnit.kilogram()` | Primary weight mapping |
| `FitWeightSample.percentFat` (percent) | `HKQuantityType[.bodyFatPercentage]` | `HKUnit.percent()` | Decision D3, only when present |
| `FitWeightSample.bmi` (dimensionless) | `HKQuantityType[.bodyMassIndex]` | `HKUnit.count()` | Decision D3, only when present |

All samples are instantaneous: `HKQuantitySample(start: date, end: date)`,
matching `exportActivitySample`. `FitBloodPressureSample` has no HealthKit
mapping under decision D4.

## File-by-file changes

### 1. `Sources/HealthKitExport/HealthKitExporter.swift`

Extend `shareTypes` with the four new quantity types (each guarded like the
existing entries):

```swift
if let t = HKQuantityType.quantityType(forIdentifier: .heartRateVariabilitySDNN) { types.insert(t) }
if let t = HKQuantityType.quantityType(forIdentifier: .bodyMass) { types.insert(t) }
if let t = HKQuantityType.quantityType(forIdentifier: .bodyFatPercentage) { types.insert(t) }
if let t = HKQuantityType.quantityType(forIdentifier: .bodyMassIndex) { types.insert(t) }
```

Add two public methods. Each guards the type lookup and the sample's
required fields, builds `HKQuantity`/`HKQuantitySample` values, and saves them,
mirroring `exportActivitySample`. Samples with a missing timestamp or missing
mapped value are skipped (the method returns without saving for that field),
matching the monitoring pipeline's `guard let date else { continue }` semantics.
Taking the `Fit*` types directly (rather than primitive parameters) follows the
existing `exportSleepSession(_ session: FitSleepSession)` pattern; the
`HealthKitExport` module already depends on `GarminCore`.

```swift
public func exportHrvSample(_ sample: FitHrvSample) async throws
public func exportWeightSample(_ sample: FitWeightSample) async throws
```

Behavior per method:

| Method | Behavior |
|--------|----------|
| `exportHrvSample` | Requires `sample.timestamp` and `sample.value`; saves one `heartRateVariabilitySDNN` quantity sample (unit: milliseconds) |
| `exportWeightSample` | Requires `sample.date`; saves a `bodyMass` sample when `weight` is present, a `bodyFatPercentage` sample when `percentFat` is present, and a `bodyMassIndex` sample when `bmi` is present (decision D3). `muscleMass` and `boneMass` have no planned HealthKit mapping and are skipped |

There is no `exportBloodPressureSample` method (decision D4).

### 2. `App/GarminSyncIos/Domain/Repositories/HealthKitRepository.swift`

Add the two method signatures to the protocol (same signatures as the
exporter):

```swift
func exportHrvSample(_ sample: FitHrvSample) async throws
func exportWeightSample(_ sample: FitWeightSample) async throws
```

### 3. `App/GarminSyncIos/Data/HealthKitExportService.swift`

Implement the two protocol requirements as plain delegations to the
matching `HealthKitExporter` methods, exactly as the existing methods do.

### 4. `App/GarminSyncIos/Data/GarminFileSyncService.swift`

In `exportToHealthKit`, replace the `default: break` coverage for the two new
cases (the `default` branch stays for `.activity`, which has no per-sample
export today):

```swift
case .hrv(let data):
    for sample in data.hrvSamples {
        try await healthKit.exportHrvSample(sample)
    }
case .vitals(let data):
    for sample in data.weights {
        try await healthKit.exportWeightSample(sample)
    }
```

The `.vitals` case iterates only `data.weights`; `data.bloodPressures` is not
exported (decision D4). Error propagation is unchanged: a thrown error reaches
the existing `do/catch`, which emits `.failed` and returns `false`, so the
caller does not emit the `.exportedToHealthKit` completion event.

### 5. `App/GarminSyncIosTests/Stubs/StubHealthKitRepository.swift`

Add call-count properties (`exportHrvSampleCallCount`,
`exportWeightSampleCallCount`) and implement the two new protocol methods:
increment the matching counter and throw `StubError.testError` when
`shouldThrowError` is set, exactly as the existing stub methods do. Without
this, the app test target no longer conforms to the extended protocol and
stops compiling. No blood pressure stub method (decision D4).

### 6. Tests

| Test | What it asserts |
|------|-----------------|
| `Tests/HealthKitExportTests/HealthKitExporterTests.swift` — extend `shareTypesContainsExpectedTypes` | The four new identifiers are present in `HealthKitExporter.shareTypes` |
| `App/GarminSyncIosTests/Data/GarminFileSyncServiceTests.swift` — HRV wiring | An HRV file (`fit_type_68`) whose parsed `hrvSamples` produce `exportHrvSampleCallCount` equal to the sample count, plus a completion event |
| Same file — vitals wiring | A weight file (`fit_type_9`) produces `exportWeightSampleCallCount` equal to the parsed weight sample count; a blood pressure file (`fit_type_14`) produces no export call (decision D4) |
| Same file — failure propagation | With `shouldThrowError = true` on the new paths, `.failed` is emitted without the completion event |
| Same file — stale tests | `sendsCompletionEventWhenHealthKitExportNotApplicable` (vitals files no longer fall through the export switch — re-scope or replace it with the new vitals wiring tests) and the HRV comment in `sendsCompletionEventWhenHealthKitRepositoryIsNil` are updated |

Fixture construction: build the FIT bytes with the `FITSwiftSDK` `Encoder`
(the style used by `Tests/GarminCoreTests/FitVitalsParserTests.swift`) if the
module is importable from the app test target; otherwise extend the existing
hand-crafted byte-array fixture style (`monitoringFitFile`) with correct
CRCs. The builder verifies which approach compiles and keeps fixtures
CRC-valid.

Note: the exporter save methods themselves are not unit-tested against a real
`HKHealthStore` (they require user authorization), the same limitation that
applies to `exportActivitySample` today; wiring is verified through the
stub-based sync service tests.

### 7. Documentation

`docs/architecture/fit-parsing.md` states that HealthKit export covers only the
data types that already have a HealthKit representation; update that page's
concept (which parsed FIT data types are exported to HealthKit after this
change). Do not copy symbol inventories, file lists, or configuration values
into `docs/`.

## Error handling, security, and privacy

Save failures throw from `healthStore.save` and propagate through the existing
`do/catch` in `exportToHealthKit` (`.failed` event, no completion event). No
new error paths are introduced.

HRV and body measurements are sensitive health data: export happens only after
the user grants HealthKit write authorization; `requestAuthorization`
continues to request write-only access (`read: []`); no sample values are
logged. Blood pressure values are not exported to HealthKit (decision D4) and
remain persisted only in the local SwiftData store.

Rollout note: `requestHealthKitAuthIfNeeded` requests authorization once per
app launch (`hasRequestedHealthKitAuth`), so users who previously granted
access will be asked again on next launch for the expanded type set.

No new dependencies, no persistence/SwiftData schema change (migrations not
applicable), no UI change (accessibility not applicable), iOS 17+ availability
unchanged.

## Acceptance criteria

- R1 — `Sources/HealthKitExport/HealthKitExporter.swift` `shareTypes`:
  `HealthKitExporterTests.shareTypesContainsExpectedTypes` fails when any of
  `heartRateVariabilitySDNN`, `bodyMass`, `bodyFatPercentage`, or
  `bodyMassIndex` is missing from `HealthKitExporter.shareTypes`, and fails if
  `bloodPressureSystolic` or `bloodPressureDiastolic` is present (decision D4).
- R2 — `Sources/HealthKitExport/HealthKitExporter.swift`
  `exportHrvSample`/`exportWeightSample`: a sample with a nil timestamp (or nil
  mapped value) produces no HealthKit save for that field, and a valid sample
  produces one `HKQuantitySample` per present mapped field with
  `start == end == sample date`; a field with no mapping (for example
  `muscleMass`, `boneMass`, or any blood pressure field) produces no sample,
  and no `exportBloodPressureSample` method exists (decision D4).
- R3 — `App/GarminSyncIos/Domain/Repositories/HealthKitRepository.swift` and
  `App/GarminSyncIos/Data/HealthKitExportService.swift`: the app target fails
  to compile if any conformer lacks the two new protocol methods, and
  `HealthKitExportService` forwards each new call to the matching
  `HealthKitExporter` method without altering its arguments; no blood pressure
  protocol method exists (decision D4).
- R4 — `App/GarminSyncIos/Data/GarminFileSyncService.swift`
  `exportToHealthKit`: a parsed `.hrv` result calls `exportHrvSample` once per
  `hrvSamples` entry and a parsed `.vitals` result calls `exportWeightSample`
  once per `weights` entry while never calling any export method for
  `bloodPressures`, so a `fit_type_68`/`fit_type_9` download that previously
  produced no stub export call now produces the matching call counts in
  `GarminFileSyncServiceTests` and a `fit_type_14` download produces none
  (decision D4).
- R5 — `App/GarminSyncIosTests/Stubs/StubHealthKitRepository.swift` and
  `App/GarminSyncIosTests/Data/GarminFileSyncServiceTests.swift`: the test
  target compiles against the extended protocol, the new tests assert call
  counts (including zero export calls for blood pressure files) and
  `.failed`-without-completion behavior when the stub throws, and the stale
  vitals/HRV tests are updated so no test still asserts that vitals or HRV
  files skip HealthKit export.
