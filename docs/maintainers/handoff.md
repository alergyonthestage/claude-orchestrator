# Handoff — 2026-09-04 · The next unit is the ANALYSIS. Its precondition is met and nothing blocks it but the gate.

> **Ephemeral.** The previous handoff was deleted before this was written. It links **out** to the
> roadmap, ADRs, design and analysis — nothing links back to it.
>
> Written for a session that remembers **nothing** of the one that produced it. Everything below is
> either measured and cited, or named as unmeasured.

## Where we are

**Phase: entering Analysis.** Implementation is closed for now: A10.2 wave 1 and the hooks fix are
merged **and accepted**, the two host steps are done, and [FI-85](improvements.md) is closed. The next
unit of work is the **cross-cutting analysis** — *session execution identity + concurrency* — and
**launching it is the maintainer's gate**, the strongest one in `rules/workflow.md`.

```mermaid
flowchart TB
    W1["A10.2 wave 1 · protection<br/>✅ MERGED + ACCEPTED"] --> AN
    HK["hooks -d→-e<br/>✅ MERGED + ACCEPTED"] --> AN
    FI85["FI-85 probe<br/>✅ CLOSED — precondition met"] --> AN
    AN["🔴 ANALYSIS · execution identity + concurrency<br/>launching it = HUMAN GATE"] --> W2["A10.2 wave 2<br/>§6.2 leads it"]
    W2 --> OV["file-overlay branch<br/>rares' work — verify, then integrate"]
```

### State, measured

| Claim | Measured |
|---|---|
| Branch / tree | on **`develop`** after the handoff merge, working tree **clean**. ⚠ Host and container share one tree — `git branch --show-current` before any write |
| ✅ **Wave 1 + hooks fix ACCEPTED** | on the rebuilt image, by **identity**: `/opt/cco/lib/dev.sh` and `cmd-dev.sh` byte-identical to `develop` and **absent from the previous image** (so presence cannot be inherited); `config/hooks/precompact.sh` and `subagent-context.sh` byte-identical and carrying `[ -e "${dir}.git" ]` — the whole fix being `-d`→`-e`, a stale probe would have shown |
| ⏹ **[FI-85](improvements.md) CLOSED** | *resolved, mechanism not isolable*. Probe in **3 forms**, **no dialog**. ⚠ The `cco start` path falls as a **sole** cause; the old-image × old-launcher **interaction is permanently untestable** |
| ✅ **Image is CURRENT for code** | `cco.build-ref: develop@930918c`. ⭐ **HEAD has moved past it and NO rebuild is owed** — measured, `git diff --name-only 930918c..HEAD` is **documentation only**. Do not read the label≠HEAD divergence as staleness without running that diff |
| 🔴 **`develop` is AHEAD of `origin/develop`, 0 behind — the push is a HOST step** | detected, not assumed (`rules/git-practices.md`): SSH remote, **no** credential helper, **no** `GITHUB_TOKEN`, `gh` not authenticated. ⚠ **No count is written here** — `git rev-list --count origin/develop..develop` is the answer; a stated count is invalidated by the commit that states it |
| 🔴 **git needs an env prefix here** | `dubious ownership` fires **intermittently** even though uid/gid match; `~/.gitconfig` is a read-only host mount so `git config --global` is not a route. Use `GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.directory GIT_CONFIG_VALUE_0='*'` |
| 🔴 **bash 3.2 cover is PARTIAL** | 5 of 14 changed files were never parsed on the real interpreter — the docker proxy's container limit refuses at **rc 125**, which is *docker's* code and reads as a pass |
| Suite baseline | **1837 passed / 7 failed / 1844** on `develop`, `Results:` line present, the 7 verified name for name. Not re-run this session: it changed **documentation only** |

## Gates still open

| Gate | What unblocks it |
|---|---|
| 🔴 **launching the analysis** | **the maintainer's gate.** Scope, the two questions and the requirement to carry **verbatim** are in the [roadmap entry](roadmap.md#before-wave-2--session-execution-identity--concurrency-analysis). Home: `environment/analysis/` |
| 🔴 **push `develop`** | **host only** — measured above. `git push origin develop` from the Mac |
| 🔴 **2 decisions the lead declined to rule** | the fan-out guard **superset**, and the **two rename guard placements** — both in *Context*, both user-perceivable, both wave-2 material |
| 📝 **host-side: the wave-2 refusal wording** | decision 4 (*"not implemented yet"*, never *"unknown command"*) is **unverifiable in-container** — the operator shim answers `cco dev <sub>` with the host-only refusal first, for an invented subcommand too (measured). Run it on the host |
| 📝 **the doc-anchor convention** | headings carrying mutable status make their anchors break on the edit that changes the status — **demonstrated twice in two commits** this session. Making anchors stable is a convention change, so it is the maintainer's. See *Context* |
| 📝 **[FI-86](improvements.md) proposal 1** | announce the build's ref + `REPO_ROOT`. One line, **independent** of the analysis. Everything else in FI-86/87 is downstream of it |
| 📝 **[FI-89](improvements.md) proposals 1–2** | *recording* which cco launched a session is a **prerequisite** of the analysis and independent of its ruling; *acting* on divergence is the analysis's. Do not merge the two |
| **the file-overlay branch** | `feat/claude-view-file-overlays` — **rares' work, the unit after A10.2**. Verify his analysis and design, then integrate or correct. ⚠ **out of every cleanup sweep**, local and remote — it is the only unmerged branch |
| 📝 **the `_secret_scan_staged` pipefail contract** | raised by A2's review, **still never ruled** |
| **A1's roadmap entry → [roadmap-history.md](roadmap-history.md)** | ~450 lines of a closed unit; its branch is gone, so the automatic trigger can never fire again — it needs a decision, not a trigger |
| **[A9](roadmap.md) · [A2](roadmap.md) · [A3](roadmap.md) · [A6](roadmap.md) · [A7](roadmap.md) · [A12](roadmap.md)** · FI-58 leftovers · [FI-72](improvements.md) · FI-73 · FI-74 · FI-76 · FI-78 · FI-81 · FI-82 · FI-83 · FI-84 | the rest of Block A |

## How to resume

1. `git branch --show-current` — expect **`develop`**; host and container share one working tree.
2. **Read the roadmap entry first**:
   [*Before wave 2 — session execution identity & concurrency*](roadmap.md#before-wave-2--session-execution-identity--concurrency-analysis).
   It carries the **two questions**, what is in and out of scope, and **the maintainer's requirement,
   which must be carried into the analysis verbatim**.
3. **Do not start wave 2.** §6.2 *is* the divergence policy applied at `cco start`; specifying it
   before deciding which combinations are legitimate builds the wrong thing.
4. Background, in this order:
   [ADR-0060](engineering/decisions/0060-developer-execution-mode.md) ·
   [design §6.2](engineering/design/dev-execution-mode.md) ·
   [FI-88](improvements.md) (the harness identity — the analysis's question 2) ·
   [FI-89](improvements.md) (the launcher identity — its prerequisite) ·
   [FI-86](improvements.md) · [FI-87](improvements.md).
5. ⚠ **Do NOT read the decision clinic to find out what to build.**
   [`engineering/analysis/dev-execution-mode-decisions.md`](engineering/analysis/dev-execution-mode-decisions.md)
   is **historical** — read it only to see *why* an alternative was rejected.

## Tasks

The [roadmap](roadmap.md) is the single source of truth for status; this list points at it.

- [ ] 🔴 **Launch the analysis** (human gate) — execution identity + concurrency, [roadmap](roadmap.md#before-wave-2--session-execution-identity--concurrency-analysis); write it under `environment/analysis/`
- [ ] 🔴 **Host: push `develop`** — this session cannot (measure the count, never quote one)
- [ ] 🔴 **Rule the two wave-1 decisions** (fan-out superset · rename guard placement) — see *Context*
- [ ] 📝 **Host: verify the wave-2 refusal wording** — *"not implemented yet"*, not *"unknown command"*; in-container the shim answers first
- [ ] 📝 **Ship [FI-86](improvements.md) proposal 1** — `cco build` prints its ref and `REPO_ROOT`. One line, independent of the analysis
- [ ] 📝 **Decide the doc-anchor convention** — and consider a suite lint for internal anchors (see *Context*)
- [ ] ▶ **A10.2 wave 2**, respecified by the analysis — §6.2 leads it, then `cco dev seed|reset|list|config|project` · `clean` scoping + `--images` · fixtures · `project.dev.yml`
- [ ] **Tests for wave 2** by an independent role, derived from the design. Each new guard shown to **fail when neutralised** before its pass is believed
- [ ] **Living docs for A10.2** — `docs/users/reference/cli.md` §3.34, `changelog.yml`, **rewrite `CONTRIBUTING.md`'s dev section**, and **a "dev vs distributed" explanation**. ⭐ A maintainer ruling, not optional polish
- [ ] **Fix the test-file env leak** — `tests/test_dev_mode.sh` and `tests/test_dev_sandbox.sh` unset `CCO_DEV_SANDBOX_ROOT` but **not** `CCO_DEV_ROOT`
- [ ] **Cover the two untested guarded writers** — `cco project import` and `cco repo rename`, named in design §5.2's table and driven by **no test**
- [ ] **Finish the bash 3.2 cover** — 5 of 14 files. ⚠ One file per invocation: `bash -n` reads only the **first** file argument
- [ ] **Tighten INV-CCOSPEC's Rule B** — it keys on the token `git ` and fires on the *prose* of a message containing `$_PROJECT_SPEC`
- [ ] **The file-overlay branch** — verify rares' analysis and design, then integrate or correct
- [ ] **Decide**: move A1's ~450-line closed entry into [roadmap-history.md](roadmap-history.md)
- [ ] **Rule the `_secret_scan_staged` pipefail contract**
- [ ] the rest of Block A

## Context

### What FI-85's closure hands the analysis — this is why it was a precondition

The roadmap entry said the analysis was *"preceded by closing FI-85's attribution, so it opens on a
fact rather than three candidates."* That is now true, and the fact it opens on is **specific**: of
the three candidates the only survivor is *a `claude` binary swapped under a live session* — which is
**already the analysis's question 2** and [FI-88](improvements.md)'s subject. The analysis does not
merely lose a blocker; it inherits a measured starting point.

⚠ **Two limits on the word "eliminated"**, both in [FI-85](improvements.md) and both easy to over-read:
the `cco start` path falls as a **sole** cause, not as an interaction with the old image — and that
interaction is now **permanently untestable**, the symptomatic image being gone. And *"the old image
is gone"* is true only of the **symptomatic** one; `claude-orchestrator-dev:latest` still exists under
a different tag, which no plain `cco start` selects.

### 🔴 Two decisions the lead deliberately did NOT rule

- **The fan-out guard is a superset.** `_cco_dev_project_guard_fanout` guards the unit dir **and** the
  members, over-covering `cco llms rename` (which touches only the primary `project.yml`). The
  implementer's argument — *a guard that under-covers a fan-out is the failure that actually loses
  work* — is sound, but the declared cost is a **refusal a user can hit** on a member repo the rename
  would never have touched.
- **The two rename guards sit in different places** — `pack rename` in Phase 0 (before the confirm),
  `repo rename` after it. The lead's view is uniformity (*never ask someone to confirm an action you
  are then going to refuse*); one line per file, user-perceivable.

### Decisions already taken — do not re-open them

1. **[ADR-0060 Amendment A6](engineering/decisions/0060-developer-execution-mode.md#amendments)** —
   **dev mode cannot bootstrap a machine**. ⭐ The intuitive reading was **measured wrong**: the schema
   marker lives in **STATE** (sandboxed) while the config it describes lives in **CONFIG** (shared).
2. **`cco dev seed` on a populated dev root says so and does nothing** — exit 0 naming `cco dev
   reset`, **no `--force`**. Design §8.1.
3. **The documentation scope of A10.2 is widened** — see Tasks.
4. **Wave 1 stands alone**: refusals name wave-2 verbs with *"not implemented yet"* rather than
   *"unknown command"*. ⭐ This is what made merging wave 1 without wave 2 anticipated rather than a
   shortcut. ⚠ **Not verifiable in-container** — see the gates table.

### The doc-anchor fragility — measured twice, and the decision is open

Eleven internal `](#…)` anchors in `improvements.md` and `roadmap.md` pointed at no heading; all
predated the session and were repaired. **Two causes**: a heading that gained a status suffix after
the link was written (`✅ fixed`, `— CLOSED 2026-08-27`), and two bare ids (`#fi-32`, `#fi-61`) that
were never valid. One, FI-42's, named a title **no revision of the file ever had** (`git log -S`) — it
was repaired to what its visible label already promised, not reinterpreted.

⭐ **The fragility then demonstrated itself**: retitling A10.2 to carry *ACCEPTED* broke the `#a102--…`
anchor **one commit after it was repaired**. An anchor that embeds a unit's status breaks on the edit
that changes the status. ▶ Two candidate remedies, **neither taken** — a convention change is the
maintainer's: give headings stable explicit anchors, or add a **suite lint** for internal anchors
(the throwaway linter used here is described below).

### Non-obvious things the next session would otherwise rediscover

- ⭐ **A label≠HEAD divergence is not staleness by itself.** Measure with
  `git diff --name-only <build-ref>..HEAD`: documentation-only means **no rebuild is owed**. This is
  the very reasoning the analysis has to systematise.
- ⭐ **A session can be asked which cco *launched* it, but only by accident** — two artefacts the host
  writes and the image does not: the `/etc/cco/agents-report` mount (ADR-0058) and
  `CCO_CLAUDE_ENTRIES` (ADR-0057), both absent in `v0.6.0`. That inference **decays** as launchers age
  out, which is exactly why [FI-89](improvements.md) exists.
- ⭐ **A measuring instrument can manufacture false FAILURES, not only false passes.** The anchor
  linter reported **5, then 19, then 8** broken links on an unchanged file — a wrong slugifier, twice,
  in opposite directions (it must strip `[label](url)` inside headings, and must **not** collapse
  runs of spaces — the doubled hyphen in `fi-88--…` comes from exactly that). The remedy that worked
  is a **self-test inside the tool**: slugify two headings whose anchor is known to work and refuse to
  run if it cannot reproduce them. And **pre-existence is measured**, by re-running the tool against
  `git show <sha>:<file>`, never inferred from "I did not touch it".
  ⚠ **If that lint is ever built into the suite, it must skip code spans**: the throwaway one flagged
  *this document*, matching the anchor syntax quoted inside backticks two paragraphs above. Same class
  as the open task on INV-CCOSPEC's Rule B, which fires on the prose of a message.
- ⭐ **In a git worktree `.git` is a FILE, not a directory** (116 bytes, `gitdir: …`) — `-d` is FALSE,
  `-e` TRUE. That is the whole content of the hooks fix, and its correctness rests on that git fact.
- ⭐ **This project's sessions mount ~30 individual per-file binds** under `/workspace/.claude/`. That
  is the live subject of the file-overlay branch.
- `isolation: worktree` on the Agent tool is **refused** in this repo — create the worktree by hand.
- 📝 Minor surface note, not a defect claim: in-container, `cco dev <nonexistent-subcommand>` answers
  *"is host-only"*. That is the shim's **verb-level** gating showing through.

## Reference documents

- [roadmap.md](roadmap.md) — the SSOT. **[Before wave 2](roadmap.md#before-wave-2--session-execution-identity--concurrency-analysis)** is the open entry
- [improvements.md](improvements.md) — **FI-85 closed**, **FI-89 new**; FI-86 · FI-87 · FI-88 open
- [engineering/decisions/0060-developer-execution-mode.md](engineering/decisions/0060-developer-execution-mode.md) — the contract, six amendments
- [engineering/design/dev-execution-mode.md](engineering/design/dev-execution-mode.md) — the *how*; **§6.2** is wave 2's first item and the analysis's subject
- [engineering/analysis/dev-execution-mode.md](engineering/analysis/dev-execution-mode.md) — the approved analysis
- [engineering/analysis/dev-execution-mode-decisions.md](engineering/analysis/dev-execution-mode-decisions.md) — the clinic, **historical**
