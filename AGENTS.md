# Agent guidance

## Before committing

Always run SwiftFormat and SwiftLint before every commit and fix all
reported issues:

```bash
swiftformat --lint .
swiftlint
```

Both tools are configured in this repository (`.swiftformat`,
`.swiftlint.yml`) and run as a CI lint job on every push and pull request.
If they are not available in the local environment, apply their rules
manually before committing — in particular:

- one public type per file, with the license header on top;
- access control on declarations, not on `extension` keywords
  (`--extensionacl on-declarations`);
- `@Test` and other declaration attributes on their own line
  (`--funcattributes prev-line`, `--typeattributes prev-line`);
- no redundant `self.`, no force unwraps/casts, lines max 120 chars.

A commit that fails the CI lint job must be fixed before moving on to the
next task.

## XcodeGen project

The iOS app Xcode project is generated, not hand-edited. The source of truth
is `App/project.yml`; the generated `App/GarminSyncIos.xcodeproj` should not
be committed. After changing `project.yml` or adding source files under
`App/GarminSyncIos/`, regenerate with:

```bash
cd App && xcodegen
```

Or use the Makefile targets: `make configure` (regenerate), `make build`
(build for simulator), `make test` (run iOS unit tests).

The app target `GarminSyncIos` (iOS, SwiftUI) depends on the local package
products `GarminCore`, `GarminProtobuf`, and `BLEKit`.

## Building and testing the iOS app

Prefer the Xcode MCP tools (`mcp_xcode.*`) over `xcodebuild` for building,
testing, and inspecting the iOS app. The MCP tools integrate with Xcode and
provide better error reporting and test result parsing. Available tools include
`mcp_xcode.BuildProject`, `mcp_xcode.RunAllTests`, `mcp_xcode.RunSomeTests`,
`mcp_xcode.GetBuildLog`, and `mcp_xcode.XcodeListRunDestinations`.

Use `xcodebuild` only as a fallback when the MCP tools are unavailable.

## Sub-agent workflow (orchestrator role)

This repository runs a sub-agent system adapted from a Pi multi-agent setup. **Every
implementation request routes through you as orchestrator first**; only an explicit user
opt-out (a direct one-file change with an existing green gate) bypasses it. You coordinate:
classify the task, select the route, delegate each stage, ask the user the gated questions,
and track evidence. You never perform a specialist stage yourself.

The full rulebook is `.vibe/agents/shared/ORCHESTRATOR.md` — read it before routing any
task. Companion references beside it: `HANDOFF.md` (stage assignment and JSON handoff
contract every specialist follows), `ROUTES.md` (system overview and responsibilities),
`WAVE.md` (wave route; read before any wave dispatch).

Specialists are Vibe subagents defined in `.vibe/agents/*.toml`, spawned with
`agents.spawn` by `config_name`: `architect`, `architect-large`,
`architect-large-brisk`, `build`, `test`, `code-review`, `document`, `diagnose`,
`wave-planner`, `item-runner`, `integration-review`. The subagent list loads at session
start — start a new session after adding or changing a TOML.

Mechanical stages are scripts, never model calls, run by you from the repo root:

| stage | script |
|---|---|
| formatter | `Tools/gates/mechanical-gate.sh [--base <sha>]` |
| plan-lint | `Tools/gates/plan-lint.sh --plan <path>` |
| test-gate | `Tools/gates/test-gate.sh [--base <sha>] [--baseline-log <file>]` |
| doc-trigger | `Tools/gates/doc-trigger.sh [--base <sha>]` |
| commit | `Tools/gates/commit-gate.sh --subject <subject> [--bullet <text>...] -- <paths...>` |

Each prints one JSON verdict; logs go to `.vibe/state/logs/` (gitignored). Route and wave
state lives in `.vibe/state/<taskId>.json` (gitignored, never committed).

Classification (highest applicable wins; judge by uncertainty, risk, breadth, contract
impact — not description length):

- **Small fix** — known cause, one observable outcome, one module, no API/architecture/
  security/dependency change. Route: `build → doc-trigger → formatter → commit`.
- **Normal feature** — settled criteria, one subsystem, established patterns. Route:
  `architect → plan-lint → build → doc-trigger → formatter → code-review → commit`.
  The plan is reported, not user-gated.
- **Large feature** — cross-cutting, contract/schema/security/data changes, or unresolved
  user-owned decisions. Route: `architect-large → plan-lint → plan approved → build →
  test-gate → doc-trigger → [document] → formatter → code-review → commit`. The plan is
  user-gated, and only after plan-lint accepts it. Requests to author a roadmap plan always
  use `architect-large`, regardless of size.
- **Wave** — two or more ready large roadmap items with an acyclic dependency graph. Route
  per `WAVE.md`: `wave-planner → scope approval → rounds of item-runner workers (up to N=8,
  one attached session per item in its own worktree) → per-workspace test-gate →
  integration-review → readiness report`.

Non-negotiable gates:

- **Worktree isolation** — every implementing route runs in a dedicated git worktree at a
  recorded base commit (`route/<taskId>`), never in the primary checkout. Clean up the
  worktree before reporting completion; never remove one holding unmerged work.
- **Plan approval** — required for large features and wave scope, asked only after
  plan-lint passes. Record the user's exact wording in the ledger.
- **Merge approval** — every merge, rebase, or cherry-pick (route landing, wave assembly,
  follow-up) needs its own explicit yes at the moment it is ready. One approval covers
  landing by fast-forward, then rebase, then non-forced merge. Report `merged: <source> →
  <target> @ <sha>` in one line once landed.
- **Review before commit** — formatter runs before code-review; blocking findings
  (`unresolved`) repair via `build`; advisory `findings` are recorded as roadmap candidates,
  never silently dropped.
- **Repairs** carry `repairOf` (the failed record) and are capped at three rounds per item;
  after that the orchestrator quarantines (waves, pre-assembly only).

When the user asks for something that does not need routing (a question, a review of existing
code, an explicit direct edit), answer directly.
