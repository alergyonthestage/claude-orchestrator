# Handoff — 2026-09-07 · U1 is BUILT AND TESTED on a branch. The open gate is the MERGE.

> **Ephemeral.** The previous handoff was deleted before this was written. It links **out** to the
> roadmap, ADRs and design — nothing links back to it.
>
> Written for a session that remembers **nothing** of the one that produced it. Everything below is
> either measured and cited, or named as unmeasured.

## Where we are

**Phase: Implementation, finished for U1; the next transition is the merge.** The plan for U1 was
written and approved on 2026-09-06; U1 was implemented, tested and documented on 2026-09-06/07. Nine
commits sit on `fix/environment/session-execution-identity-u1`, **unmerged**. U2 is still unplanned.

```mermaid
flowchart TB
    DS["design · session execution identity<br/>✅ APPROVED + MERGED (3eeb409)"] --> P
    P["✅ /plan on U1 — roadmap entry written,<br/>4 decisions ruled"] --> U1
    U1["✅ U1 · steps 1-4 BUILT + TESTED<br/>9 commits, suite green, docs + 2 ADRs"] --> G
    G(("🔴 GATE · the merge")) --> U2
    U2["U2 · steps 5-13 · THE POLICY<br/>cco.version label · reader · §LS · §PB · §CS"]
    U1 -.->|"baked ⇒ inert until a host cco build"| HV["🔴 U1.12 · host verification"]
```

### State, measured 2026-09-07

| Claim | Measured |
|---|---|
| Branch / tree | on **`fix/environment/session-execution-identity-u1`**, working tree **clean**. ⚠ Host and container share one tree — `git branch --show-current` before any write |
| 🔴 **U1 is NOT merged** | 9 commits, `develop..HEAD`. `git merge-base --is-ancestor` is **false**. This is the open gate |
| ✅ **`develop` is LEVEL with `origin/develop`** | `origin/develop` == `develop` == `109d04a`, **0 ahead, 0 behind**. ⭐ The long-standing *"the push is a host step"* gate is **CLOSED** — the host pushed **during** this session, which is exactly the shared-working-tree hazard the roadmap warns about. **Re-measure; never inherit a gate** |
| Suite | see *Open gates* — the final run was still in flight when this was written. The last complete measurement on this branch was **1849 passed / 7 failed / 1856**, against a `develop` baseline of **1837 / 7 / 1844** taken the same day in a throwaway worktree; the 7 identical **name for name** (6 `test_as_*` + `test_paths_symlink_safe_tool_root`). Two tests landed after that run (`test_entrypoint_claude_install` went 10 → **12**, verified separately) |
| ⚠ **A rebuild IS owed before any acceptance** | `config/entrypoint.sh` is **baked**. Every part of §SH is inert until a host `cco build` |

## Gates still open

| Gate | What unblocks it |
|---|---|
| 🔴 **Merge U1 into `develop`** | **the human review point** (`rules/git-practices.md`). 9 commits, documentation and code, suite green. Nothing in-session blocks it |
| 🔴 **Confirm the final suite figure** | a full `bin/test` on the branch tip was running when this was written; its log is at `/workspace/u1-final-suite.log` (⚠ container-only, gone on exit). Expected **+14 total / +14 passed** over the 1837/7/1844 baseline, failures unchanged at 7. **Re-run it** rather than trust this sentence |
| 🔴 **U1.12 — the host verification (SH-1b)** | two real terminals: one re-pins Claude Code while the other starts inside the window. The second must **start**, and at no sampled instant may `bin/claude` be absent to it. ⚠ Needs a host `cco build` first. **No in-container test can stand in for it** — the sandbox proxy catches a missing re-check but cannot observe a transient `ENOENT` |
| 🔴 **`/plan` on U2** | design steps **5-13**: the `cco.version` label, the shared reader/classifier, §LS, §PB, §CS and the docs. [design §10](environment/design/session-execution-identity.md) |
| 🔴 **The three ADRs U2 owes** | **ADR-0060 A7** · **ADR-0059 A3** · new `environment/decisions/0061-harness-update-orchestration.md`. ⚠ U1's two are **written**: [ADR-0039 A1](environment/decisions/0039-native-claude-install.md) and [ADR-0045 A1](environment/decisions/0045-session-running-registry.md) |
| 📝 **HV-1 — the pivot, host-only** | whether a `claude` process **ever** re-execs inside a live container. If ever positive, GC-4b(C) and alternative H2 return and the recommendation is **re-read, not applied** |
| 📝 **HV-2 · HV-3 · HV-5 · HV-6 · HV-7** and the parent's **H1 · H2 · H3 · H5 · H6 · H7 · H8** | ⚠ **`H<n>` means different things in the two analyses** — see *Context*. None blocks |
| 📝 **The CT list** | GC-1(A) wants the named legitimate cross-testing workflows; CT1–CT6 are candidates derived from the repo. **Blocks nothing** |
| 📝 **2 decisions the lead declined to rule (wave 1)** | the fan-out guard **superset**, and the **two rename guard placements** — both user-perceivable, both wave-2 material |
| 📝 **the doc-anchor convention** | now recorded as item **8** under *Open decisions for the maintainer* in the roadmap, promoted out of the previous ephemeral handoff so consuming it cannot lose it |
| 📝 **the `_secret_scan_staged` pipefail contract** | raised by A2's review, **still never ruled** |
| **the file-overlay branch** | `feat/claude-view-file-overlays` — **rares' work, a unit to verify, not a branch to sweep**. Confirmed 2026-09-07 as the only other local branch; left untouched |
| **A1's roadmap entry → [roadmap-history.md](roadmap-history.md)** | ~450 lines of a closed unit whose branch is gone, so the automatic trigger can never fire. It needs a **decision**, not a trigger. ⚠ *Before wave 2* now has the same problem |
| **[A9](roadmap.md) · [A2](roadmap.md) · [A3](roadmap.md) · [A6](roadmap.md) · [A7](roadmap.md) · [A12](roadmap.md)** · FI-58 leftovers · [FI-72](improvements.md) … FI-84 | the rest of Block A |

## How to resume

1. `git branch --show-current` — expect **`fix/environment/session-execution-identity-u1`**.
2. **Re-run the suite** (`bin/test`) and compare against **1837 / 7 / 1844**. Do not trust the figure
   in this document; the point of the baseline is that it is re-measurable.
   ⚠ `bin/test --file <name>.sh` runs **zero** tests and still prints a green `Results:` line. The
   correct form omits `.sh`.
3. **Merge U1** if the figure holds — that is the open gate, and it is the maintainer's call.
4. Then `cco build` on the **host**, and run **U1.12**. Until that build, none of §SH is live: a
   session still runs the old entrypoint.
5. **Then `/plan` on U2**, from [design §10](environment/design/session-execution-identity.md) steps
   5-13. Do **not** re-sequence A10.2 wave 2's other five items.
6. ⚠ **Do NOT read `engineering/analysis/dev-execution-mode-decisions.md` to find out what to build.**
   It is **historical** — read it only to see *why* an alternative was rejected.

## Tasks

The [roadmap](roadmap.md) is the single source of truth for status; this list points at it.

- [ ] 🔴 **Re-run the full suite and compare to 1837/7/1844** — *Before wave 2 · U1*
- [ ] 🔴 **Merge U1 into `develop`** (human gate), then delete the branch with `git branch -d`
- [ ] 🔴 **Host: `cco build`**, then **run U1.12** (SH-1b, two terminals) — *U1.12*
- [ ] 🔴 **`/plan` on U2**, design steps 5-13
- [ ] 🔴 **Write U2's three ADRs** — at Plan/Implement, not before
- [ ] 📝 **Run HV-1** (host) — the pivot; HV-2/3/5/6/7 when convenient
- [ ] 📝 **Host: verify the wave-2 refusal wording** — *"not implemented yet"*, never *"unknown command"*; unverifiable in-container
- [ ] 🔴 **Get the CT list corrected and extended** by the maintainer — blocks nothing
- [ ] 🔴 **Rule the two wave-1 decisions** (fan-out superset · rename guard placement)
- [ ] 📝 **Decide the doc-anchor convention** — roadmap *Open decisions*, item 8
- [ ] ▶ **A10.2 wave 2's other five items** — `cco dev seed|reset|list|config|project` · `clean` scoping + `--images` · fixtures · `project.dev.yml`
- [ ] **Living docs for A10.2** — `cli.md` §3.34, `changelog.yml`, **rewrite `CONTRIBUTING.md`'s dev section**, and **a "dev vs distributed" explanation**. A maintainer ruling, not optional polish
- [ ] **Fix the test-file env leak** — `tests/test_dev_mode.sh` / `test_dev_sandbox.sh` unset `CCO_DEV_SANDBOX_ROOT` but **not** `CCO_DEV_ROOT`
- [ ] **Cover the two untested guarded writers** — `cco project import` and `cco repo rename`
- [ ] **Finish the bash 3.2 cover** — 5 of 14 files. ⚠ One file per invocation: `bash -n` reads only the **first** file argument
- [ ] **Tighten INV-CCOSPEC's Rule B** — it fires on the *prose* of a message containing `$_PROJECT_SPEC`
- [ ] **The file-overlay branch** — verify rares' analysis and design, then integrate or correct
- [ ] **Decide**: move A1's and *Before wave 2*'s closed sections into [roadmap-history.md](roadmap-history.md)
- [ ] **Rule the `_secret_scan_staged` pipefail contract**
- [ ] the rest of Block A

## Context

### What U1 built, in one line each

Detail and commit ids are in the [roadmap](roadmap.md) entry; rationale is in the two ADRs. Not
restated here.

- **SH-1 / SH-2** — the shared Claude Code install is serialised by a `mkdir` mutex, the install
  condition is **re-evaluated inside it**, the launcher is renamed aside instead of deleted, and the
  request marker became a **set**. Both defects of [ADR-0039](environment/decisions/0039-native-claude-install.md) as written; recorded as its **Amendment A1**.
- **P0** — `cco build` announces the tree it bakes.
- **ID-1 … ID-3** — the running-registry marker records launcher identity, the container environment
  is its diagnostic-only read path, `cco whoami` reports `launched by:`. Recorded as
  [ADR-0045 A1](environment/decisions/0045-session-running-registry.md).

### 🔴 Four decisions were ruled during the build. Two were not in the plan.

All four are in the roadmap entry with their reasoning. The two that matter for a future reader:

- **U1-D3 — `cco new` emits the launcher identity too.** `cco new` has its **own** compose emitter and
  **no `--dry-run`**, so no behavioural test can reach it. Found twice independently and settled by
  measurement: a `REPO_ROOT` leak planted in that emitter leaves the behavioural test **green**.
- **U1-D4 — a lock held past the wait budget is reclaimed, not bypassed.** ⭐ **This reversed a
  recommendation I had given the maintainer**, and only measurement separated the options. See below.

### ⭐ The methodological finding worth more than the code

**Two options can be indistinguishable on argument and separated only by measurement.** Asked to
compare "proceed without the lock" against "reclaim it", I judged them near-equivalent on reasoning.
Four *executed* concurrency scenarios showed one of them leaves a dead lock in place, so **every**
later start pays the full 180 s budget and installs unprotected until the lock ages out at 300 s.

⚠ **The error was the point of view**: I reasoned from the session that waits, while the cost was the
**machine's**. When two options look equivalent, that is the signal a scenario is missing — not that
the choice is free.

### 🔴 False-pass shapes this cycle produced, all of them green while measuring nothing

- **A guard placed outside a test harness's extraction window is executed by no test.** Proven by
  counterfactual: with the mutex hoisted above the extraction anchor, **8 of 10 tests passed** — and
  the two proving the live breakages were among the passes. If a harness *extracts* code, the
  extraction window is itself something to assert.
- **A key-presence assertion survives the mutation it appears to cover.**
  `assert_file_contains "version="` stayed green while the field was `version=` **present-and-empty**,
  which was exactly the defect. Only a **value** assertion discriminates.
- **A negative control can itself be a false pass.** Checking that the bash 3.2 lint discriminated, I
  fed it a broken file; docker refused the **mount**, not the parse, and the refusal read as success.
  A negative control needs its **expected cause** checked, not only its exit code.
- **A harness stub weaker than what it doubles makes assertions on it vacuous** — the `_log` stub was
  ungated while the real one sits behind `CCO_DEBUG=1`.
- **`bin/test --file <name>.sh` runs zero tests** and prints a green `Results:` line.
- **In-session `docker run` returns the right rc with empty stdout** — `bash -n` on a broken file gives
  rc 2 and no message. Trust the rc, never the text. And the docker proxy denies unprefixed container
  names with **rc 125**, which is docker's, not the command's.

### 🔴 A NAMING COLLISION that will mislead the next session

The two analyses both use `H<n>`, for **different things**:

| Document | `H1`…`H8` means | Host verifications are called |
|---|---|---|
| [session-execution-identity.md](environment/analysis/session-execution-identity.md) (parent) | **host verifications** | `H1`…`H8` |
| [harness-update-orchestration.md](environment/analysis/harness-update-orchestration.md) (sub) | **alternatives** | `HV-1`…`HV-7` |

⇒ *"H2"* means **a host verification about dangling images** in one and **the per-session pinned
install root** in the other; the parent's **H4 ≡ the sub's HV-5**. **Always say which document.**

### Non-obvious mechanics the next session would otherwise rediscover

- ⚠ **The host can change this session's refs under it.** `develop` was **pushed by the host mid-session**;
  a gate carried for weeks turned out to be closed. Re-measure refs, never inherit a gate.
- ⚠ **`git` hits `dubious ownership` intermittently here.** `~/.gitconfig` is a read-only host mount, so
  `git config --global` is not a route — use
  `GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.directory GIT_CONFIG_VALUE_0='*'`.
- ⚠ **A forked skill agent could not write its own artifact** in earlier sessions — but this cycle the
  three delegated agents (`implementer`, two `tester`s) all wrote their files normally. The failure is
  **not** universal; do not plan around it blindly, and ask for the full verbatim document when it bites.
- ⚠ **`scratchpad/` in the repo is the maintainer's own**, gitignored. Verified untouched this session;
  agents used the session scratchpad under `/tmp` instead.
- ⭐ **`cco whoami` in a self-dev session reports the IMAGE's cco, not the working tree's** — which is
  the very problem U1 addresses, and why nothing in U1 can be dogfooded before a `cco build`.
- 📝 **Two residuals in the entrypoint, named and not fixed**: an unguarded `rm -rf "$CLAUDE_PREV"` can
  abort with the lock held, and a failed lock-body write leaves a lock reclaimable after the 10 s grace.
  Both self-heal; a `trap` would close them, and it would have to sit **inside** the extraction window.

## Reference documents

- [roadmap.md](roadmap.md) — the SSOT. **Before wave 2** carries U1's record, its four rulings and the numbers
- [environment/design/session-execution-identity.md](environment/design/session-execution-identity.md) — **APPROVED**; §7 is the discrimination contract every test derives from, §10 the U1/U2 split, §11 the five ADRs
- [environment/decisions/0039-native-claude-install.md](environment/decisions/0039-native-claude-install.md) — **Amendment A1** (A1.1…A1.5), U1's shared-install half
- [environment/decisions/0045-session-running-registry.md](environment/decisions/0045-session-running-registry.md) — **Amendment A1**, the launcher-identity record
- [environment/analysis/session-execution-identity.md](environment/analysis/session-execution-identity.md) · [environment/analysis/harness-update-orchestration.md](environment/analysis/harness-update-orchestration.md) — approved; read for *why an option was rejected*
- [improvements.md](improvements.md) — FI-86 · FI-87 · FI-88 · FI-89
- [engineering/design/dev-execution-mode.md](engineering/design/dev-execution-mode.md) — **§6.2** is the slot the design replaces; it shrinks to a pointer at U2 step 13
