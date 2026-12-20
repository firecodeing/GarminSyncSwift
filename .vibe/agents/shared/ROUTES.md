# Sub-agent system overview (routes and responsibilities)

Adapted from the Pi global agent system to Vibe, for this repository. Repository-specific architecture, package-manager, testing, formatting, documentation, and security rules belong to the repository root `AGENTS.md`; these agent definitions apply those rules without assuming a particular stack. Every implementation request routes through the orchestrator first; only an explicit user opt-out bypasses it.

Every delegation uses Vibe's `agents.spawn` tool with a `config_name` naming the specialist's TOML in `.vibe/agents/`. The orchestrator passes the assignment (contract) as the spawn message. Wave item workers run as attached sessions in per-item worktrees (see `WAVE.md`).

Worktree isolation is one rule for every orchestrator route, not a wave-only feature: small, normal, large, documentation, and wave all run in a dedicated worktree at a recorded base commit, and the orchestrator removes the worktree and verifies `git worktree list` before reporting completion. Only work done without the orchestrator — a direct main-thread edit or an explicit opt-out — is applied immediately in the primary checkout.

**No merge, rebase, or assembly cherry-pick ever runs without the user saying yes to that exact operation.** A finished route waits for merge approval; plan approval, scope approval, and an earlier merge approval in the same run do not satisfy the gate. One approval covers landing the work by any safe method: fast-forward first, then rebase onto the current target head, then a non-forced merge — an intermediate failure moves to the next method instead of asking again, and only when all of them fail is the user told. Once the approved operation lands, the report is one line — `merged: <source> → <target> @ <sha>` — plus cleanup evidence, and nothing else.

Project agents inherit the root `AGENTS.md` handoff-style rule: use Caveman lite for routine status and completion handoffs, while keeping safety-critical, ambiguous, or detailed planning communication in normal clear language.

## Handoffs, context, and tools

Specialists follow `HANDOFF.md` beside this file. The one exception is `diagnose-agent`: it runs **before** the orchestrator, so no `taskId`, no ledger, and no contract exist to hand off into. It returns a plain report instead, and that report is what the orchestrator later takes as its task text.

Three launcher behaviours are worth knowing because they change how a route behaves:

- **Repair rounds.** A dispatch whose assignment carries `repairOf` continues the failed attempt: fix only the named findings, re-run only the affected checks. In Vibe each spawn is a fresh agent, so the failed report's content travels in the spawn message; there is no warm session to resume.
- **Command stages.** An agent whose role is a shell script under `Tools/gates/` is not a model. The orchestrator runs that script and records its verdict — format, lint, and type-check are deterministic tool calls, so paying a reasoning model for them is waste. See `Tools/gates/mechanical-gate.sh`.
- **Accounting, not ceilings.** There is no spend cap and no turn cap. Cost is a reporting concern.

The orchestrator keeps ignored task state under `.vibe/state/`, dispatches one stage per step and up to eight concurrent specialists per step (eight item workers in a wave round), and reconciles every requirement and finding. Agents read canonical sources rather than passing copies of the conversation.

Use `rg` for scoped text searches and `jq` for exact JSON projections. Do not add structural searches when a simple text search already answers the question.

## Deterministic gates and measurement

Everything that can be decided by an exit code is a script under `Tools/gates/`, invoked by the orchestrator, never a model call.

| script | stage | decides |
|---|---|---|
| `Tools/gates/mechanical-gate.sh` | `formatter-agent` | format, lint, and build over the changed set |
| `Tools/gates/plan-lint.sh` | `plan-lint-agent` | whether a plan is verifiable at all |
| `Tools/gates/test-gate.sh` | `test-gate-agent` | suite pass/fail against the base-commit delta, plus the coverage gap |
| `Tools/gates/doc-trigger.sh` | `doc-trigger-agent` | whether documentation is owed, and which paths |
| `Tools/gates/commit-gate.sh` | `commit-agent` | readiness, review scope, message shape and staleness, hygiene, the commit itself |

Two repository-level conventions keep them honest:

- **Every command has a timeout ceiling.** A killed command is reported as a failure naming the timeout, never as a pass.
- **A worktree without its bootstrap is `BLOCKED`, not failing.** A fresh worktree may be missing dependencies; the formatter gate reports that as an environment problem naming the fix, because no file can be blamed for it.

`plan-lint` refuses the roadmap index. The plan file must be a real plan file, not `00-roadmap.md`: linting an index's checklist would pass on entry lines and prove nothing. The plan file is a plan file — the roadmap feature file or one the architect wrote in the worktree — the roadmap index is carried separately, and inline plan text is never a path.

## Roadmap Convention

- Roadmap indexes live at `docs/roadmaps/<version>/<track>/00-roadmap.md`.
- Each checklist entry points to one feature file in the same directory and identifies whether it is complete.
- The orchestrator passes the exact roadmap index and feature-file paths to every agent that needs product or acceptance context.
- Only the architect may edit a roadmap feature file, and only for a large feature when the orchestrator explicitly assigns the detailed-plan task.

## Work Types and Routes

- **Small fix:** localized, low-risk work with explicit behavior and no architectural or product decision. Route build → doc-trigger → formatter → commit, all inside one route worktree on `route/<taskId>`. `doc-trigger` answers the documentation question; a real obligation means the change was not a small fix.
- **Normal feature:** contained feature work using established patterns. Route architect → plan-lint → build → doc-trigger → formatter → code review → commit, all inside one route worktree on `route/<taskId>`. The plan is not user-gated: it carries no user-owned decision by definition.
- **Large feature:** cross-cutting, high-risk, migration-heavy, contract-changing, or genuinely ambiguous work. Route architect-large → plan-lint → plan approved → build → test-gate → doc-trigger → document when owed → formatter → code review → commit, all inside one route worktree on `route/<taskId>`. The user is asked to approve the plan only after plan-lint accepts it. The large-feature architect runs the user interview and stores a full detailed plan in the assigned roadmap feature file. The documentation stage may justify non-applicability; it is not silently omitted.
- **Wave:** two or more independent large roadmap items run concurrently as a worker pool of N = 8, each worker owning one item inside its own worktree for one round, with the next round picking the next ready items until the scope is empty. The authoritative scheduler, readiness predicate, per-stage rules, dependency taxonomy, failure routing, and follow-up route live in `WAVE.md`; the list below is orientation, not the contract. Shape: wave-planner (`WAVE_READY` gate) → one scope-level plan approval → repeat { pick up to N = 8 ready items → one parallel dispatch of item-runner workers, each running architect-large (plan validation) → plan-lint → build → doc-trigger → document when owed → formatter → code-review → commit inside its own worktree → cherry-pick the returned commits in pick order } until the queue drains → test-gate per workspace (delta gate) → integration-review (last content inspection) → readiness report (no commit). There is no item cap and no fixed batch: roadmap size never forces sequential waves. Every edge is `contract`, `runtime`, `collision`, or `evidence`. An item is quarantined after the third failed repair round; a committed item is never reverted and its repair is a follow-up commit.

A long description or detailed user-authored plan does not by itself make a task large. The orchestrator classifies by uncertainty, risk, breadth, and contract impact, and reclassifies when implementation reveals broader scope.

A plan is confirmed by the user only when it carries a user-owned decision: every large-feature plan, and a wave's scope plus planner output. The orchestrator presents it and waits for an explicit decision. A normal-feature plan is reported, not gated — it has no unresolved decision, and plan-lint already refuses one that cannot be verified. Every merge and rebase is gated separately and unconditionally, under the *Merge Approval Gate*: it is asked at the moment the operation is ready, is never bundled into a plan approval, and is reported in one line once done. Quarantine, cost and failure reports, follow-up routes, and reclassification are reported without waiting for a reply.

## Agent Responsibilities

- **diagnose-agent:** certifies the root cause of a defect with executed evidence before any fix is planned. Pre-route and repair-side only: it never lands a change, never edits the repo, and creates throwaway repros under `/tmp` only. It returns `SYMPTOM`/`REPRO`/`EVIDENCE`/`ROOT CAUSE`/`FIX BOUNDARY`/`CLASSIFY`, which become the orchestrator's task text. Never a stage in a forward route.
- **orchestrator-agent:** (the main agent, instructed via `AGENTS.md` and `ORCHESTRATOR.md`) classifies the task, selects the route, delegates stages, relays user questions, and tracks evidence. It creates the route's worktree at a recorded base commit, dispatches every stage, asks the user to approve the merge before it runs, merges only on an explicit answer, reports it in one line, and removes the worktree before reporting completion. It never performs a specialist stage itself.
- **architect-agent:** produces a concise plan for a normal feature. It never implements the plan.
- **architect-large-agent:** interviews user-owned decisions and produces the detailed roadmap plan for a large feature. It never implements the plan.
- **architect-large-brisk-agent:** the same role as architect-large, dispatched only for a second plan attempt after a rejection, a second plan-lint refusal, or two repair rounds.
- **build-agent:** implements production changes and owns focused, valuable tests for its work. It never edits roadmaps, performs independent review, or commits.
- **test-agent:** retained only for out-of-route audit work. It is not dispatched inside a route; `build-agent` owns test code, and a coverage gap reported by `test-gate` returns to `build`. It never changes production code.
- **code-review-agent:** independently reviews the complete implementation and tests. It never fixes or commits what it reviews.
- **formatter-agent:** command stage (`Tools/gates/mechanical-gate.sh`). Runs the repository's own format, lint, and build over the changed set, keeping only findings that name a changed file. Never changes behavior.
- **plan-lint-agent:** command stage (`Tools/gates/plan-lint.sh`). Refuses a plan with no acceptance criteria, no owning paths, or mostly vague outcomes. Runs before build; a FAIL returns to the architect that owns the plan.
- **test-gate-agent:** command stage (`Tools/gates/test-gate.sh`). Runs the suites, applies the delta rule against the base commit, and reports the changed files no test refers to. Never writes code or tests.
- **doc-trigger-agent:** command stage (`Tools/gates/doc-trigger.sh`). Decides whether documentation is owed and names the paths and identifiers, so the documenter does not have to hunt.
- **document-agent:** updates user and maintainer documentation when implemented behavior creates a documentation obligation. `docs/` pages are onboarding material: general concepts, headings, tables, bullets, short paragraphs — never implementation detail. It never changes production code or roadmap plans.
- **commit-agent:** command stage (`Tools/gates/commit-gate.sh`). Verifies required stage evidence, refuses content newer than the review, validates the builder's message (shape, specificity, staleness), scans for secrets and artifacts, stages only in-scope paths, and creates the focused commit or commits the route allows: one item commit in a wave, or one follow-up commit on `followup/<itemId>` or `assembly-fix/<itemId>` when repairing committed wave content. It never repairs earlier-stage work and never assembles or cherry-picks.
- **item-runner-agent:** owns exactly one roadmap item for one round: dispatches its architect, build, document, formatter, review, and commit serially inside its own worktree, repairs within the allowed rounds, and returns one commit for the orchestrator to assemble. It is the only nested orchestrator, it shares the wave `taskId` with every stage it dispatches, and it never cherry-picks, merges, or writes state.
- **wave-planner-agent:** builds and prunes the inter-item dependency DAG, classifies every edge, and emits the ready-queue order, interface freezes, per-item path attribution, per-item blast radius, and mandatory shared artifacts. It writes no roadmap files; its artifact is orchestrator wave state. It never builds, reviews, or commits.
- **integration-review-agent:** reviews only cross-item surfaces of the assembled wave result: shared contracts, overlap zones, independently duplicated helpers, and assembled coherence. It is the last stage that inspects content. It never re-reviews an item and never fixes what it finds.
