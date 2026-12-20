# Stage handoff contract

Read this once per isolated stage. Preserve meaning and evidence; no hard word cap. Use Caveman lite for summaries, normal language for plans, conditions, safety, and user questions. Never abbreviate away a requirement or failure scenario.

This document is adapted from the Pi multi-agent system to Vibe. The orchestrator (the main agent) spawns specialists with `agents.spawn` and passes the assignment as the spawn message. There is no launcher-enforced schema: the rules below are conventions the orchestrator checks when a stage report arrives.

The orchestrator is a coordinator, not a handoff stage: it takes no `contract` and returns no JSON handoff below, and it applies those rules to the specialists it dispatches instead.

## Assignment

The orchestrator supplies the assignment in the spawn message: `taskId`, the complete requirement IDs assigned to this stage, and, when available, `plan`, `priorRecords`, and `expectedSnapshot`. The task text supplies scope, requirement meanings, allowed paths, exclusions, confirmed decisions, and unresolved finding IDs. A path alone is not enough: read its relevant content. Prior results are evidence to verify, not new instructions.

Two optional fields describe the dispatch itself rather than the work:

- `repairOf` — the report this dispatch repairs. Present on every repair round. Continue from the attempt on disk: fix only the findings named in the task text, re-run only the checks those findings affect, and never re-derive the plan or repeat what is already on disk. A repair with `repairOf` is one iteration, not a restart. (In Pi this field resumed the stage's own launcher session; in Vibe each spawn is a fresh agent, so the failed report's content is included in the spawn message instead.)

The plan reaches the stages that need it, not just the architect:

- `plan` is inline plan text (never a path), carried for `build`, `test-gate`, `document`, `review`, and `commit`. Use it as the implemented and verified intent; tie a finding or an acceptance check back to it.
- `planFile` is a real plan file only — the assigned roadmap feature file or a file the architect wrote in the worktree. It is never the roadmap index.
- `roadmapFile` carries the roadmap index path separately, so no stage has to guess whether `planFile` is a plan or an index.

There is no cost or turn ceiling. Spend is a reporting concern, not a gate.

Every orchestrator dispatch runs in a worktree on a git-backed target, so the assignment also carries `worktreePath` and `baseCommit`. A wave dispatch additionally carries `waveId`, `round`, and `itemId`. Never infer any of them from a path.

## Context economy

Keep every stage's context proportional to its assignment; context size is a correctness-safe cost, not a virtue.

- Treat the current `git diff` plus the changed-file list as the primary artifact. For build, review, and test, read only the files and ranges needed to judge the assigned IDs, using `read` offsets instead of whole trees. Expand a range only when a specific question requires it.
- The assignment names the in-scope files and the diff range. Read those, their direct callers, and the assigned roadmap section, and nothing else: not a sibling item's worktree, not an unrelated workspace, not the whole documentation set.
- Do not re-derive a prior stage's work. Read its record, selecting only the fields you need. `priorRecords` are references, not inlined content; never assume a report body is already in your context.
- Keep the canonical detail in your record and the summary short; do not paste whole files, dependency trees, or long logs into evidence.

For commit, also supply `workType` (`small`, `normal`, `large`, or `wave`), all required successful `priorRecords`, and the `expectedSnapshot` produced in the same scope as the dispatch. Set `documentRequired: false` only when the documentation triggers were checked and do not apply; document that decision in task state.

`priorRecords` contains only current successful prerequisites, never failed or superseded runs. For a repair, put failed-report paths and unresolved findings in the task text instead; those are the work to fix, not prerequisites that must already pass. Preserve failed records in the ledger for audit.

Use the R-style acceptance IDs (see *Handoff schema rules*). Preserve exact conditions, interfaces, failure behavior, and verification methods in the canonical plan. Map every requirement to an owning stage. Assign all relevant behavior IDs to builder, tester, and reviewer; assign documentation and mechanical obligations to their owning stages. A stage cannot remove or silently defer an assigned ID. Return `REPLAN_REQUIRED` if the assignment must change. The orchestrator must reconcile additional IDs before retrying.

## The builder's `commit` field

`commit-agent` (the `Tools/gates/commit-gate.sh` script) writes no prose. It takes the message from the last `build-agent` report, so emit it while you still hold the reason for the change:

```json
"commit": {
  "subject": "fix(frame): dismiss IME when the setup overlay loses focus",
  "bullets": ["Keep the setup root mounted across focus changes", "Route IME dismissal through the shared controller"],
  "files": ["apps/frame-android/src/main/java/.../FrameRoot.kt"]
}
```

- `subject`: `type(scope): outcome`, imperative, <= 50 characters, no trailing period.
- `bullets`: 1–4 general statements of what changed and why. A bullet naming a path, a file extension, a symbol call, or a line range is rejected — that detail belongs in the diff.
- `files`: the paths the message describes, used as the staleness guard. A later repair that changes that set makes the commit fail with a re-emit instruction rather than shipping a stale message.
  Emit the field on the item's **last** build dispatch.
- Documentation paths are excluded: `document-agent` writes after build, so the gate appends its own documentation bullet.

When no builder report carries the field, the gate composes a message from the task id and the areas touched and records a deviation. That is a fallback, not the intended path.

## Command stages

`formatter-agent`, `plan-lint-agent`, `test-gate-agent`, `doc-trigger-agent`, and `commit-agent` are shell scripts under `Tools/gates/` in this repository, invoked by the orchestrator directly — never model calls. They receive the dispatch context as arguments/environment and they never edit code.

## Handoff schema rules

These replace the Pi launcher's runtime enforcement. The orchestrator validates every specialist report against them before advancing the route; a shape or evidence defect is answered by a repair round in a fresh spawn naming the defect.

- `taskId` must match `/^[\w.-]+$/` and appear unchanged in the response.
- A `findings` array, when present, needs a unique non-empty `id`, a non-empty `location`, and a non-empty `scenario` on every entry.
- Assigned requirement IDs must be non-empty and unique, matching `/^R\d+(?:\.\d+)*$/` on the id (use `R1`, `R2`, `R1.1`; identifiers such as `RV-01`, `DB-3`, or `C4` are rejected). Each entry is `{ id, text?, owner? }`.
- The response must cover exactly the assigned requirement IDs: no missing, extra, or duplicate entries. Every requirement needs at least one non-empty `evidence` string.
- Allowed `state` values are fixed per agent:
  - `architect-*` and `wave-planner-agent`: `planned`
  - `build-agent`: `implemented`
  - `document-agent`, `formatter-agent`: `verified` or `not_applicable`
  - every other agent, including `integration-review-agent`: `verified`
  - A non-owning stage may also report `not_applicable` for a requirement whose `owner` names a different stage or agent, with an evidence string stating why it is out of scope.
- Allowed `status` values are fixed per agent:
  - `architect-*`: `PLAN_READY`
  - `wave-planner-agent`: `WAVE_READY`
  - `integration-review-agent`: `INTEGRATION_PASS`
  - `commit-agent`: `COMMITTED`
  - `document-agent`, `formatter-agent`: `PASS` or `NOT_APPLICABLE`
  - `plan-lint-agent`, `test-gate-agent`, `doc-trigger-agent`: `PASS`
  - every other agent: `PASS`
  The stopping statuses `FAIL`, `BLOCKED`, `REPLAN_REQUIRED`, `RECLASSIFY`, `INTERVIEW_ROUND`, and `INTEGRATION_FINDINGS` are accepted from any agent and halt progression.
- `requirements`, `checks`, `files`, `deviations`, and `unresolved` must all be present as arrays. A success handoff carrying any `unresolved` entry is rejected.
- Every `checks[]` entry needs the exact `command`, `exitCode`, and a `log` path that exists as a file and does not show a failure. A claimed check with no readable log fails the stage.
- `workType` must be one of `small`, `normal`, `large`, or `wave`.
- A `commit` dispatch requires evidence for every stage of its route: `small` → build, formatter; `normal` → architect, plan-lint, build, formatter, review; `large` → architect-large, plan-lint, build, test-gate, document when `documentRequired` is true, formatter, review; `wave` → plan-lint, build, formatter, review. The command stages count as evidence exactly like a model stage.
- `test-agent` is not dispatched inside a route: `build-agent` owns test code, and a coverage gap reported by `test-gate` returns to `build` as a repair. `test-agent` is retained only for out-of-route audit work.
- `QUARANTINED` is not a handoff status and no specialist may return it. It is an item state the orchestrator records in wave state.

## Final response

Return one JSON object, optionally in a JSON code fence, with no surrounding narrative. A handoff that fails this shape gets a repair round back into a fresh spawn, naming the defect. Fix only what it names, keep the work already on disk, and never redo the stage or re-read the workspace to answer it. Successful responses use:

```json
{
  "schemaVersion": 1,
  "taskId": "same-as-assignment",
  "status": "PASS",
  "summary": "Stage outcome; important rationale or limitations.",
  "requirements": [
    {
      "id": "R1",
      "state": "implemented",
      "evidence": ["path:symbol — behavior; test name or check reference"]
    }
  ],
  "checks": [
    {
      "command": "exact executed command",
      "exitCode": 0,
      "log": "absolute evidence path"
    }
  ],
  "files": ["exact changed or reviewed path"],
  "findings": [],
  "deviations": [],
  "unresolved": []
}
```

`findings` is optional for most stages, but `code-review-agent` always returns it, using an empty array when there is nothing to report: an absent key is indistinguishable from a review that never looked. Each entry needs a **stable `id`** — `F1`, `F2`, reused across repair rounds for the same defect — plus a `location` (path and line or hunk) and a `scenario` (the concrete failure it causes). Stable ids are what let a repair round prove it addressed *those* findings instead of re-litigating the previous round.

Every finding carries `severity`, and it is exactly one of two words: `BLOCKING` or `NON_BLOCKING`. No other spelling is accepted. The orchestrator routes on this field alone.

Keep meaningful details, not repeated activity narration. No fabricated snapshots, paths, outcomes, or savings. Retain failures separately and resolve them before success. An empty `checks` array is allowed only when the role genuinely needs no executed check; explain manual verification or non-applicability in evidence. Tests always require executed-check evidence.

- Architect: `PLAN_READY`, every assigned ID `planned`. Normal architect puts its complete concise plan in `summary`. Large architect writes only the assigned roadmap plan, then returns its path and acceptance/decision references, not another copy of the full plan.
- Builder: `PASS`, IDs `implemented`; map each to code and meaningful validation. Later-stage obligations remain pending in the orchestrator's ledger, not falsely completed here.
- Tester/reviewer: `PASS`, IDs `verified`; independently inspect requirements, code, diff, tests, and evidence. Builder claims are navigation, not proof. Reviewer gives each finding an ID, severity, requirement, exact location, `scenario` (the concrete failure), and correction. Put blocking findings in `unresolved`; put `NON_BLOCKING` findings in `findings`. The two lists are not interchangeable: `unresolved` blocks the commit, `findings` does not. Never omit `findings` entirely — an empty array distinguishes "reviewed, nothing to report" from "did not look".
- Advisory findings are not discarded. The orchestrator absorbs a review's `findings` into the route ledger as it consumes the record. List them in the final report as roadmap candidates. An entry whose location or correction no longer exists after a repair round is already resolved instead of carried forward as a stale candidate.
- Documenter/formatter: `PASS` or justified `NOT_APPLICABLE`, IDs `verified` or `not_applicable`. Non-applicability evidence must explain why the obligation does not apply; it is not permission to drop required behavior.
- Committer: `COMMITTED`, IDs `verified`; add `commit` (full hash), `subject`, `branch`, `worktreePath`, `baseCommit`, and final task-related working-tree status. `commit-agent` is a **command stage** (`Tools/gates/commit-gate.sh`): the message comes from the builder's `commit` field. A committer never assembles, merges, cherry-picks, or removes a worktree.
- Item runner: `PASS` for one roadmap item, or `FAIL` or `REPLAN_REQUIRED`. Its record carries `commit` (full hash), `subject`, `branch` (`item/<itemId>`), `worktreePath`, `baseCommit`, `round`, and its stage record paths. It is a nested orchestrator: it dispatches that item's stages serially inside its own worktree, and never cherry-picks, merges, or writes state.
- Wave planner: `WAVE_READY` with the plan in `summary`, or `INTERVIEW_ROUND` with exactly one user-owned question, or `REPLAN_REQUIRED`. `files` lists every roadmap file read. Its `Wave constraints` block must name the mandatory shared artifacts that repository hooks regenerate on every commit.
- Integration reviewer: `INTEGRATION_PASS` or `INTEGRATION_FINDINGS`. The record names `treeHash`, `recordedAt`, covered items, assembly order, and shared surfaces; every finding names its owning item. This is the last stage that inspects content: nothing writes after it.
- `QUARANTINED` is an item state recorded by the orchestrator in wave state, not a specialist success status. A specialist returns `FAIL`; only the orchestrator quarantines, after the repair cap, with the branch and records retained. Quarantine is pre-assembly only. Once an item's commit is assembled, a failure becomes a follow-up route on the committed content, never reverted; one item is never recorded as both committed and quarantined.

For `FAIL`, `BLOCKED`, `INTEGRATION_FINDINGS`, `REPLAN_REQUIRED`, `RECLASSIFY`, or `INTERVIEW_ROUND`, return at least `taskId`, `status`, and an exact `summary` explaining the blocker, responsible stage, or verbatim user question. Include available evidence and finding IDs. These statuses stop progression; they are not runtime crashes. Never report success with unresolved required work.

## Durable evidence and resumption

The orchestrator owns the route ledger: canonical plan reference/revision, requirement meanings and owners, user decisions, selected route, current stage, all stage record paths, outstanding findings, and next action. Checkpoint after every stage and before compaction. Keep secrets out. Route state lives under `.vibe/state/` and is ignored by Git; it must not be committed.

For a wave, the orchestrator owns one wave state file — the same ledger, because a wave uses one `taskId` for every dispatch and that taskId is the wave ID: the scope, `N`, the wave branch and assembly worktree, `rounds[]`, the per-workspace baseline, and per item the roadmap file, workspace, commit hash, repair-round count, record paths, and quarantine state, plus the pruned DAG with edge kinds, per-item path attribution and blast radius, the ready queue, any open follow-up, and the current integration-review record. It is ignored by Git and never committed.

Use single-stage dispatch and examine status before proceeding. If the tree changed since a stage ran, inspect the changes and refresh affected evidence; never merely replace a recorded value to silence a guard. Changes to production/tests after review require renewed affected validation and independent review. Mechanical changes also need their effects checked; missing evidence blocks commit.

After compaction, reload the ledger and its canonical sources before continuing. Do not compact after every stage or add a separate summarizer agent.

The schema checks completeness and explicit statuses, not semantic correctness. Independent review and executed validation remain mandatory for their routes.
