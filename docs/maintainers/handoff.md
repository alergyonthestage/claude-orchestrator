# Handoff — 2026-09-07 · U1 is MERGED. The open gates are all on the HOST.

> **Ephemeral.** The previous handoff was deleted before this was written. It links **out** to the
> roadmap, ADRs and design — nothing links back to it.
>
> Written for a session that remembers **nothing** of the one that produced it. Everything below is
> either measured and cited, or named as unmeasured.

## Where we are

**Phase: Implementation, U1 closed. Nothing in-session blocks anything.** U1 was reviewed, corrected
and merged into `develop` on 2026-09-07 as one `--no-ff` merge (`1af0a9b`); its branch is deleted.
Every remaining U1 gate needs a **real host terminal**. U2 is still unplanned.

```mermaid
flowchart TB
    U1["✅ U1 · steps 1-4 · BUILT + TESTED + REVIEWED + MERGED (1af0a9b)"] --> H1
    H1(("🔴 HOST · git push")) --> H2
    H2(("🔴 HOST · cco build")) --> H3
    H3(("🔴 HOST · U1.12 — two terminals racing a re-pin"))
    U1 --> P2["🔴 /plan on U2 · steps 5-13 · THE POLICY<br/>cco.version label · reader · §LS · §PB · §CS"]
    H2 -.->|"unblocks, does not gate"| P2
```

### State, measured 2026-09-07 after the merge

| Claim | Measured |
|---|---|
| Branch / tree | on **`develop`**, working tree **clean**. ⚠ Host and container share one tree — `git branch --show-current` before any write |
| ✅ **U1 is merged** | `git merge-base --is-ancestor` was true before deletion; `git log develop..<branch>` empty; `git branch -d` **did not refuse** |
| ⭐ **The merged tree is byte-identical to the branch tip** | `git diff --stat 7af313d develop` → empty ⇒ the suite figure holds on `develop` **by construction**, which is stronger than a re-run |
| 🔴 **`develop` is AHEAD of `origin/develop`, `0` behind** | ⚠ **the count is deliberately not written** — `git rev-list --count origin/develop..develop`. A stated count is invalidated by the commit that states it |
| ✅ Suite | **1851 passed / 7 failed / 1858**, measured **three times** on the branch (before the review, by the review, after its correction) — identical each time, and the 7 verified **name for name**: 5 `test_as_list_*` + `test_as_llms_show_used_by_hides_out_of_scope_referrers` + `test_paths_symlink_safe_tool_root` |
| ⚠ **A rebuild is owed before any acceptance** | `config/entrypoint.sh` is **baked**. All of §SH is inert until a host `cco build` |
| `feat/claude-view-file-overlays` | rares' branch, `43c2c33`, untouched. Still out of every sweep |

## Gates still open

| Gate | What unblocks it |
|---|---|
| 🔴 **HOST: `git push`** | SSH remote, **no** credential helper, **no** `GITHUB_TOKEN`, `gh` not authenticated — detected, not assumed. `git push origin develop` from the Mac |
| 🔴 **HOST: `cco build`**, then **U1.12 (SH-1b)** | two real terminals: one re-pins Claude Code while the other starts inside the window. The second must **start**, and at no sampled instant may `bin/claude` be absent to it. **No in-container test can stand in for it** — the sandbox proxy catches a missing re-check but cannot observe a transient `ENOENT` |
| 🔴 **HOST: A10.1's owed gate** | a real `cco build --dev` producing `claude-orchestrator-dev:latest` while leaving `claude-orchestrator:latest` untouched, verified with **`docker image inspect` on both tags** — never `docker run` (FI-82), never `cco --version` (non-discriminating, ADR-0060 M3). ⚠ Use **`./bin/cco build`** from the checkout and verify with the **label**, never `Created` (FI-86) |
| 🔴 **`/plan` on U2** | design steps **5-13**: the `cco.version` label, the shared reader/classifier, §LS, §PB, §CS and the docs. [design §10](environment/design/session-execution-identity.md). Does **not** need the rebuild |
| 🔴 **The three ADRs U2 owes** | **ADR-0060 A7** · **ADR-0059 A3** · new `environment/decisions/0061-harness-update-orchestration.md`. ⚠ U1's two are **written and merged** |
| 📝 **The 8 findings U1's review left open** | 4 minor + 4 nit, tabled in the [roadmap](roadmap.md) U1 entry. **Four of the minors want a RULING, not a fix** |
| 📝 **HV-1 — the pivot, host-only** | whether a `claude` process **ever** re-execs inside a live container. If ever positive, GC-4b(C) and alternative H2 return and the recommendation is **re-read, not applied** |
| 📝 **HV-2 · HV-3 · HV-5 · HV-6 · HV-7** and the parent's **H1 · H2 · H3 · H5 · H6 · H7 · H8** | ⚠ **`H<n>` means different things in the two analyses** — see *Context*. None blocks |
| 📝 **The CT list** | GC-1(A) wants the named legitimate cross-testing workflows; CT1–CT6 are candidates derived from the repo. **Blocks nothing** |
| 📝 **2 decisions the lead declined to rule (A10.2 wave 1)** | the fan-out guard **superset**, and the **two rename guard placements** — both user-perceivable, both wave-2 material |
| 📝 **the doc-anchor convention** | item **8** under *Open decisions for the maintainer* in the roadmap |
| 📝 **the `_secret_scan_staged` pipefail contract** | raised by A2's review, **still never ruled** |
| **A1's roadmap entry → [roadmap-history.md](roadmap-history.md)** | ~450 lines of a closed unit whose branch is gone, so the automatic trigger can never fire. It needs a **decision**, not a trigger. ⚠ *Before wave 2* now has the same problem, and U1's merge did not change that: the **entry** is not done while U2 is unbuilt |
| **[A9](roadmap.md) · [A2](roadmap.md) · [A3](roadmap.md) · [A6](roadmap.md) · [A7](roadmap.md) · [A12](roadmap.md)** · FI-58 leftovers · [FI-72](improvements.md) … FI-89 | the rest of Block A |

## How to resume

1. `git branch --show-current` — expect **`develop`**. ⚠ The host may have moved it: **re-measure**
   `git rev-list --left-right --count develop...origin/develop` rather than trusting the row above.
2. If the host has done the push and the rebuild, the next in-session work is **`/plan` on U2**, from
   [design §10](environment/design/session-execution-identity.md) steps 5-13. Do **not** re-sequence
   A10.2 wave 2's other five items.
3. If the rebuild has happened, **`cco whoami`** now reports the working tree's cco rather than a
   stale image's — that is U1's own effect and the first cheap confirmation it is live.
4. Re-run the suite (`bin/test`) against **1851 / 7 / 1858** before trusting any figure here.
   ⚠ `bin/test --file <name>.sh` runs **zero** tests and still prints a green `Results:` line. The
   correct form omits `.sh`.
5. ⚠ **Do NOT read `engineering/analysis/dev-execution-mode-decisions.md` to find out what to build.**
   It is **historical** — read it only to see *why* an alternative was rejected.

## Tasks

The [roadmap](roadmap.md) is the single source of truth for status; this list points at it.

- [ ] 🔴 **Host: `git push origin develop`**
- [ ] 🔴 **Host: `cco build`**, then **run U1.12** (SH-1b, two terminals) — *U1.12*
- [ ] 🔴 **Host: A10.1's owed `--dev` image gate** — `docker image inspect` on both tags
- [ ] 🔴 **`/plan` on U2**, design steps 5-13
- [ ] 🔴 **Write U2's three ADRs** — at Plan/Implement, not before
- [ ] 🔴 **Rule the 4 minors from U1's review** — the reclaim log asymmetry · the `180s` message after a reclaim · the extraction guard's late failure · `_claude_lock_release`'s over-strong comment
- [ ] 📝 **Run HV-1** (host) — the pivot; HV-2/3/5/6/7 when convenient
- [ ] 📝 **Host: verify the wave-2 refusal wording** — *"not implemented yet"*, never *"unknown command"*; unverifiable in-container
- [ ] 🔴 **Get the CT list corrected and extended** by the maintainer — blocks nothing
- [ ] 🔴 **Rule the two A10.2 wave-1 decisions** (fan-out superset · rename guard placement)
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

Detail and commit ids are in the [roadmap](roadmap.md) entry; rationale is in the two ADRs.

- **SH-1 / SH-2** — the shared Claude Code install is serialised by a `mkdir` mutex, the install
  condition is **re-evaluated inside it**, the launcher is renamed aside instead of deleted, and the
  request marker became a **set**. Both defects of [ADR-0039](environment/decisions/0039-native-claude-install.md) as written; recorded as its **Amendment A1**.
- **P0** — `cco build` announces the tree it bakes.
- **ID-1 … ID-3** — the running-registry marker records launcher identity, the container environment
  is its diagnostic-only read path, `cco whoami` reports `launched by:`. Recorded as
  [ADR-0045 A1](environment/decisions/0045-session-running-registry.md).

### 🔴 What the implementation review found — and what it is worth

The review returned **clean on the code**: no defect, no fix in place, no REVIEW NEEDED on behaviour.
Its value was that it **re-executed eight of §7's neutralisations** independently, all red where the
design says they must be.

**Its one finding was a number.** `A(2.1.259) → B(latest) → A` performs **two** installs, not one —
the condition is `launcher absent OR no marker for this request`, and the shipped test asserts `2`.
**Five** prose sites said *one*, four written by U1 itself, and one of the five was the **header of
that same test file, 689 lines above its own assertion**. Corrected in `9873c3a`.

⭐ **The class**: the **normative rule was right everywhere and its illustration was wrong
everywhere.** Nobody had derived the example from the rule it illustrates. What the count is *for*
was never wrong — the alternation used to reinstall **forever** and now stops; the gain is `3 → 2`.
⇒ **an example is not a measurement**, and this repo has now paid for that at both ends: a prose
*branch position* that disagreed with the refs, and now a prose *count* that disagreed with a test.

⚠ ADR-0039 keeps its original sentence with a **dated correction beneath it** — a number in a
historical document is corrected by **addition**, never substitution (`rules/documentation.md`).

### 🔴 Four decisions were ruled during U1's build. Two were not in the plan.

All four are in the roadmap entry with their reasoning. The two that matter for a future reader:

- **U1-D3 — `cco new` emits the launcher identity too.** `cco new` has its **own** compose emitter and
  **no `--dry-run`**, so no behavioural test can reach it. Found twice independently and settled by
  measurement: a `REPO_ROOT` leak planted in that emitter leaves the behavioural test **green**.
- **U1-D4 — a lock held past the wait budget is reclaimed, not bypassed.** ⭐ **This reversed a
  recommendation given to the maintainer**, and only measurement separated the options. See below.

### ⭐ The methodological finding worth more than the code

**Two options can be indistinguishable on argument and separated only by measurement.** Asked to
compare "proceed without the lock" against "reclaim it", the lead judged them near-equivalent on
reasoning. Four *executed* concurrency scenarios showed one of them leaves a dead lock in place, so
**every** later start pays the full 180 s budget and installs unprotected until the lock ages out.

⚠ **The error was the point of view**: reasoning from the session that waits, while the cost was the
**machine's**. When two options look equivalent, that is the signal a scenario is missing — not that
the choice is free.

### 🔴 False-pass shapes this cycle produced, all of them green while measuring nothing

- **A guard placed outside a test harness's extraction window is executed by no test.** Proven by
  counterfactual: with the mutex hoisted above the extraction anchor, **8 of 10 tests passed** — and
  the two proving the live breakages were among the passes.
- **A key-presence assertion survives the mutation it appears to cover.**
  `assert_file_contains "version="` stayed green while the field was `version=` **present-and-empty**,
  which was exactly the defect. Only a **value** assertion discriminates. **Re-proven at the review.**
- **A negative control can itself be a false pass.** A broken file fed to the bash 3.2 lint made
  docker refuse the **mount**, not the parse, and the refusal read as success. A negative control
  needs its **expected cause** checked, not only its exit code.
- **A harness stub weaker than what it doubles makes assertions on it vacuous** — the `_log` stub was
  ungated while the real one sits behind `CCO_DEBUG=1`.
- **`bin/test --file <name>.sh` runs zero tests** and prints a green `Results:` line.
- **In-session `docker run` returns the right rc with empty stdout** — trust the rc, never the text.
  The docker proxy denies unprefixed container names with **rc 125**, which is docker's, not the
  command's.

### 🔴 A NAMING COLLISION that will mislead the next session

The two analyses both use `H<n>`, for **different things**:

| Document | `H1`…`H8` means | Host verifications are called |
|---|---|---|
| [session-execution-identity.md](environment/analysis/session-execution-identity.md) (parent) | **host verifications** | `H1`…`H8` |
| [harness-update-orchestration.md](environment/analysis/harness-update-orchestration.md) (sub) | **alternatives** | `HV-1`…`HV-7` |

⇒ *"H2"* means **a host verification about dangling images** in one and **the per-session pinned
install root** in the other; the parent's **H4 ≡ the sub's HV-5**. **Always say which document.**

### Non-obvious mechanics the next session would otherwise rediscover

- ⚠ **The host can change this session's refs under it.** `develop` was **pushed by the host
  mid-session** on 2026-09-04; a gate carried for weeks turned out to be closed. Re-measure refs.
- ⚠ **`git` hits `dubious ownership` intermittently here.** `~/.gitconfig` is a read-only host mount,
  so `git config --global` is not a route — use
  `GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.directory GIT_CONFIG_VALUE_0='*'`.
- ⚠ **`git merge -F -` does not read stdin** (`error: could not read file '-'`). Write the message to
  a file. The failed attempt still leaves you on the checked-out branch.
- ⚠ **A merge is host-only when its diff touches `.cco/`** (FI-20), not because of the branch. U1's
  did not — measured with `git diff --name-only develop..HEAD` before merging.
- ⚠ **`scratchpad/` in the repo is the maintainer's own**, gitignored. Agents use the session
  scratchpad under `/tmp` instead.
- ⭐ **`cco whoami` in a self-dev session reports the IMAGE's cco, not the working tree's** — which is
  the very problem U1 addresses, and why nothing in U1 could be dogfooded before the rebuild.
- 📝 **Two residuals in the entrypoint, named and not fixed**: an unguarded `rm -rf "$CLAUDE_PREV"` can
  abort with the lock held, and a failed lock-body write leaves a lock reclaimable after the 10 s grace.
  Both self-heal; a `trap` would close them, and it would have to sit **inside** the extraction window.

## Reference documents

- [roadmap.md](roadmap.md) — the SSOT. **Before wave 2** carries U1's record, its four rulings, the review's 8 open findings and the numbers
- [environment/design/session-execution-identity.md](environment/design/session-execution-identity.md) — **APPROVED**; §7 is the discrimination contract every test derives from, §10 the U1/U2 split, §11 the five ADRs
- [environment/decisions/0039-native-claude-install.md](environment/decisions/0039-native-claude-install.md) — **Amendment A1** (A1.1…A1.5) + the dated correction to A1.2
- [environment/decisions/0045-session-running-registry.md](environment/decisions/0045-session-running-registry.md) — **Amendment A1**, the launcher-identity record
- [environment/analysis/session-execution-identity.md](environment/analysis/session-execution-identity.md) · [environment/analysis/harness-update-orchestration.md](environment/analysis/harness-update-orchestration.md) — approved; read for *why an option was rejected*
- [improvements.md](improvements.md) — FI-86 · FI-87 · FI-88 · FI-89
- [engineering/design/dev-execution-mode.md](engineering/design/dev-execution-mode.md) — **§6.2** is the slot the design replaces; it shrinks to a pointer at U2 step 13
