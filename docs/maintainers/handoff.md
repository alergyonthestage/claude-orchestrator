# Handoff — 2026-09-04 · The analysis is CLOSED and every gate is ruled. The next unit is the DESIGN.

> **Ephemeral.** The previous handoff was deleted before this was written. It links **out** to the
> roadmap, ADRs, design and analyses — nothing links back to it.
>
> Written for a session that remembers **nothing** of the one that produced it. Everything below is
> either measured and cited, or named as unmeasured.

## Where we are

**Phase: leaving Analysis, entering Design.** The cross-cutting analysis ruled on 2026-09-04 is
finished, and so is the sub-analysis it spawned. **Nine decisions were put to the maintainer and all
nine are ruled.** No analysis work remains on this line. The next unit is **one design**, and
launching it is the phase-transition gate.

```mermaid
flowchart TB
    AN["analysis · session execution identity<br/>✅ APPROVED, GC-1/2/3 ruled"] --> SUB
    AN --> DS
    SUB["sub-analysis · harness update orchestration<br/>✅ APPROVED, GC-4a…d ruled, HV-4 closed"] --> DS
    DS["🔴 DESIGN · one design, not three<br/>launching it = PHASE GATE"] --> W2
    W2["A10.2 wave 2 · the other five items<br/>§6.2's slot is REPLACED by this design"]
    DS -.->|"does not block"| FI86["FI-86 proposal 1<br/>one line, out of scope by ruling"]
```

### State, measured

| Claim | Measured |
|---|---|
| Branch / tree | on **`feat/environment/session-execution-identity`**, working tree **clean**. ⚠ Host and container share one tree — `git branch --show-current` before any write |
| 🔴 **The unit branch is NOT merged** | `git merge-base --is-ancestor feat/environment/session-execution-identity develop` → false. **5 commits**, documentation only. The merge is an open gate |
| 🔴 **`develop` is ahead of `origin/develop`; the push is a HOST step** | detected, not assumed (`rules/git-practices.md`): SSH remote, **no** credential helper, **no** `GITHUB_TOKEN`, `gh` not authenticated. ⚠ **No count is written here** — `git rev-list --count origin/develop..develop` is the answer; a count is invalidated by the commit that states it |
| 🔴 **git needs an env prefix here** | `dubious ownership` fires **intermittently** even though uid/gid match; `~/.gitconfig` is a read-only host mount so `git config --global` is not a route. Use `GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.directory GIT_CONFIG_VALUE_0='*'` |
| ✅ **Image is CURRENT for code** | label `cco.build-ref: develop@930918c`. ⭐ HEAD has moved past it and **no rebuild is owed** — `git diff --name-only 930918c..HEAD` is **documentation only**. Do not read a label≠HEAD divergence as staleness without running that diff |
| Suite | **not run this session** — it changed documentation only. Baseline on `develop` was 1837/7/1844 with the `Results:` line present |

## Gates still open

| Gate | What unblocks it |
|---|---|
| 🔴 **launching the DESIGN** | **the phase-transition gate.** One design — *"session execution identity: the same divergence policy at production, launch and consumption"* — covering FI-86 p2 + FI-87 + §6.2 + FI-88. Scope and ordering: [roadmap](roadmap.md#before-wave-2--session-execution-identity--concurrency-analysis) |
| 🔴 **merge the unit branch** | the merge **is** the human gate (`rules/git-practices.md`). 5 documentation-only commits into `develop`. ⚠ Check whether the diff touches `.cco/` — a merge whose diff does is **host-only** (FI-20) |
| 🔴 **push `develop`** | **host only** — measured above. `git push origin develop` from the Mac |
| 🔴 **the CT list — a contribution, never a certification** | GC-1's ruling (A) needs the named legitimate cross-testing workflows: **CT1–CT6 are candidates derived from the repo**, and the maintainer corrects and extends them. A named list is a lower bound — §5.2 proved it in one session (6 named, 113 found, 2 invisible to the prescribed command). See [analysis §Combination table](environment/analysis/session-execution-identity.md) |
| 🔴 **2 decisions the lead declined to rule (wave 1)** | the fan-out guard **superset**, and the **two rename guard placements** — both user-perceivable, both wave-2 material. Detail in *Context* |
| 📝 **HV-1 — the pivot, host-only** | whether a `claude` process **ever** re-execs inside a live container. If it comes back positive, **GC-4b option (C) and alternative H2 return to the table and the recommendation is re-read, not applied**. Command in [sub-analysis §Host verifications owed](environment/analysis/harness-update-orchestration.md) |
| 📝 **HV-2 · HV-3 · HV-5 · HV-6 · HV-7** | the sub-analysis's remaining host verifications. None blocks the design |
| 📝 **the parent analysis's H1 · H2 · H3 · H5 · H6 · H7 · H8** | ⚠ **read the naming warning in *Context* before touching these** |
| 📝 **host: the wave-2 refusal wording** | *"not implemented yet"*, never *"unknown command"* — **unverifiable in-container**: the operator shim answers `cco dev <sub>` with the host-only refusal first, for an invented subcommand too (measured) |
| 📝 **FI-86 proposal 1** | announce the build's ref + `REPO_ROOT`, one line at `lib/cmd-build.sh:106`. **Out of scope by ruling and independent of the design** — takeable at any moment, and every GC-2 option assumes it exists |
| 📝 **the doc-anchor convention** | headings carrying mutable status break their own anchors. ⭐ **Applied but not decided**: this session left the roadmap heading without a status suffix *deliberately* (4 references point at its anchor). Making it a convention — explicit anchors, or a suite lint — is the maintainer's |
| **the file-overlay branch** | `feat/claude-view-file-overlays` — **rares' work, a unit to verify, not a branch to sweep**. ⚠ **out of every cleanup sweep**, local and remote. It is 144 commits behind `develop` |
| 📝 **the `_secret_scan_staged` pipefail contract** | raised by A2's review, **still never ruled** |
| **A1's roadmap entry → [roadmap-history.md](roadmap-history.md)** | ~450 lines of a closed unit; its branch is gone, so the automatic trigger can never fire again — it needs a decision, not a trigger |
| **[A9](roadmap.md) · [A2](roadmap.md) · [A3](roadmap.md) · [A6](roadmap.md) · [A7](roadmap.md) · [A12](roadmap.md)** · FI-58 leftovers · [FI-72](improvements.md) · FI-73 · FI-74 · FI-76 · FI-78 · FI-81 · FI-82 · FI-83 · FI-84 | the rest of Block A |

## How to resume

1. `git branch --show-current` — expect **`feat/environment/session-execution-identity`**; host and
   container share one working tree.
2. **Read the two analyses' `§ Direction gate` sections first** — they carry the nine rulings, and
   they are the only place the *reasoning behind each option* survives:
   [session-execution-identity.md](environment/analysis/session-execution-identity.md) then
   [harness-update-orchestration.md](environment/analysis/harness-update-orchestration.md).
   The [roadmap entry](roadmap.md#before-wave-2--session-execution-identity--concurrency-analysis)
   carries the same rulings as the SSOT — if the two ever disagree, **the roadmap wins on status**
   and the analysis wins on rationale.
3. **Launch one design, not three.** Splitting it reproduces the failure FI-87 names — *"one subject
   with a gap at each end"* — and would specify the same rule three times.
4. **Do not re-sequence wave 2's other five items.** This design **replaces §6.2's slot** inside
   wave 2; the rest is unaffected.
5. ⚠ **Do NOT read `engineering/analysis/dev-execution-mode-decisions.md` to find out what to build.**
   It is **historical** — read it only to see *why* an alternative was rejected.

## Tasks

The [roadmap](roadmap.md) is the single source of truth for status; this list points at it.

- [ ] 🔴 **Launch the design** (phase gate) — one design covering FI-86 p2 + FI-87 + §6.2 + FI-88, [roadmap](roadmap.md#before-wave-2--session-execution-identity--concurrency-analysis); home `environment/design/`
- [ ] 🔴 **Write the ADRs the design triggers** — the two analyses' `§ Proposed ADRs` tables name them: an **ADR-0060 Amendment A7**, an **ADR-0059 amendment** (GC-2 = A extends its gate to `cco build`), a **new `environment/decisions/` ADR** for harness update orchestration as an **extension of ADR-0039, never a reversal**, and GC-5's home. ⚠ Deliberately **not** written this session: their object is the policy the design specifies, so writing them first would pre-empt the design
- [ ] 🔴 **Merge the unit branch**, then push `develop` (**host**)
- [ ] 🔴 **Get the CT list corrected and extended** by the maintainer — GC-1(A) needs it
- [ ] 🔴 **Rule the two wave-1 decisions** (fan-out superset · rename guard placement) — see *Context*
- [ ] 📝 **Run HV-1** (host) — the pivot; and HV-2/3/5/6/7 when convenient
- [ ] 📝 **Ship FI-86 proposal 1** — one line, independent of everything
- [ ] 📝 **Host: verify the wave-2 refusal wording**
- [ ] 📝 **Decide the doc-anchor convention** — and consider a suite lint for internal anchors. ⚠ If built, it **must skip code spans**: a throwaway linter flagged a document for the anchor syntax quoted inside backticks. Same class as INV-CCOSPEC's Rule B
- [ ] ▶ **A10.2 wave 2** — `cco dev seed|reset|list|config|project` · `clean` scoping + `--images` · fixtures · `project.dev.yml`. **§6.2's slot is this design's**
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

### The nine rulings, and where they live

All nine are recorded in **two** places on purpose: the roadmap (status, SSOT) and each analysis's
`§ Direction gate` (rationale, with every option left readable exactly as it was put). No ADR carries
them yet — see the Tasks note on why that is deliberate.

| Gate | Ruling, in one line |
|---|---|
| GC-1 | **(A)** two-tier by audience, keyed on `_cco_install_provenance`. End user (`npm`/`brew`, **`unknown` fail-safe**) ⇒ `die` + `--force` on a **code** divergence; developer (`clone`) ⇒ `warn` |
| GC-2 | **(A)** ADR-0059's gate extends to `cco build`, scoped by the **property** *"this invocation writes tag T, and T is not the tag this CLI's environment owns"* — never by a verb list |
| GC-3 | **(B)** path-class diff, `git diff --name-only <build-ref>..HEAD`, with an explicit **`unknown`** — never silence — when the build-ref commit is unreachable or the label is absent |
| GC-4a | **(B)** apply immediately, **announce and offer** the restart |
| GC-4b | **(A)** repair the destructive window and stop there (alternative **H1**) |
| GC-4c | **(B)** two positions `follow`/`pinned`, announcement **always on**, scope **project → session → global** |
| GC-4d | **(B)** hard-link the running version at start — **unconditional**, HV-4 passed |
| GC-5 | **not ruled** — it is [FI-89](improvements.md)'s, rulable in parallel. The suggestion on the table: (B) the registry marker as the record + (C) a container label as the in-session read path, and **never** `REPO_ROOT` in the environment |

⚠ **One classification constraint the design must not lose**: GC-4a's message is a **`note`**, never a
`warn`. ADR-0059 **D1 makes every `warn` gate the launch**, and this divergence appears *mid-session* —
the wrong place. The corollary to quote in the design: *"if a message must not stop the launch, it
must not be a `warn`."*

### 🔴 A NAMING COLLISION that will mislead the next session

The two analyses both use `H<n>`, for **different things**:

| Document | `H1`…`H8` means | Host verifications are called |
|---|---|---|
| [session-execution-identity.md](environment/analysis/session-execution-identity.md) (parent) | **host verifications** | `H1`…`H8` |
| [harness-update-orchestration.md](environment/analysis/harness-update-orchestration.md) (sub) | **alternatives** (H0 baseline … H8 protect-the-prune) | `HV-1`…`HV-7` |

⇒ *"H2"* means **a host verification about dangling images** in one document and **the per-session
pinned install root** in the other. And the parent's **H4 ≡ the sub-analysis's HV-5** (the concurrent
`CLAUDE_CODE_VERSION` race), restated with the marker livelock now named. **Always say which document
before quoting an H-number.**

### 🔴 A measurement was RETRACTED — the class is new for this project

*"The harness process restarted mid-session"* — recorded in [FI-88](improvements.md) **and** repeated
in the parent analysis — is a **`ps lstart` artifact**. `ps lstart` is an arithmetic reconstruction
(`btime + starttime/HZ`) and on this host it is off by **+3110 s on every PID**, which no real re-exec
can produce.

⭐ **The oracle that discriminates needs no clock at all**: the **difference** between two processes'
`starttime` tick counts (field 22 of `/proc/<pid>/stat`). PID 1 → `claude` reads **45 ticks (0.45 s)**
where a re-exec 52 minutes in would read ~311 000. Corroborated independently by `docker inspect`
(`StartedAt`) and by `/proc/<pid>` mtime.

⚠ **The cause of the skew is NOT determined and must not be attributed.** `btime + /proc/uptime`
equals wall-clock now **exactly**, and `CLOCK_BOOTTIME − CLOCK_MONOTONIC` is `0.000 s` — so neither a
wrong `btime` nor unaccounted VM-suspend time explains it. Record the skew, not a cause.

⭐ **Why this class is new here**: the earlier lessons of this kind were about generalising from too
little evidence. Here the evidence was **ample** and the **instrument** was wrong — it looked like a
direct reading and was a calculation.

### What the mechanism turned out to be — this is what makes the design smaller than expected

- An update **ADDS** `versions/<v>` (one executable *file* per version) and **REPOINTS** the symlink
  `~/.local/bin/claude`; the prune is a **separate event hours later**.
- A live process holds the **inode** (`/proc/<pid>/exe` and `maps` both measured) ⇒ *"keeps working on
  the stale version"* is **already structural and free**. Only *"says so explicitly"* was missing.
- The propagation boundary is the **next `claude` process start** — under cco, `exit` → `cco start`.
  **Not** the next prompt, and not a container restart *per se*.
- ⇒ **cco already implements the maintainer's middle position** (*"only at restart"*). It has never
  been named, announced, or tested.
- ⇒ Of the three lever positions originally named, **"instant sync between instances" is not
  achievable** for an interactive TUI without killing the session — which the verbatim requirement
  forbids — and **"only at restart" is already the default**. The lever degenerates to two positions.

**The three hazards that are real, and none of them is the update**: the **prune** (Claude Code's own
`cleanupOldVersions`, established positively *and* by elimination of cco's three write sites) · the
entrypoint's **`rm -rf` of the shared launcher** (a **~30 s machine-wide ENOENT window**) · the
**single shared re-pin marker**, which is a **livelock**, not a one-shot race.

### 🔴 Two decisions the lead deliberately did NOT rule (wave 1, still open)

- **The fan-out guard is a superset.** `_cco_dev_project_guard_fanout` guards the unit dir **and** the
  members, over-covering `cco llms rename` (which touches only the primary `project.yml`). The
  implementer's argument — *a guard that under-covers a fan-out is the failure that actually loses
  work* — is sound, but the declared cost is a **refusal a user can hit** on a member repo the rename
  would never have touched.
- **The two rename guards sit in different places** — `pack rename` in Phase 0 (before the confirm),
  `repo rename` after it. The lead's view is uniformity (*never ask someone to confirm an action you
  are then going to refuse*); one line per file, user-perceivable.

### Decisions already taken — do not re-open them

1. **[ADR-0060 Amendment A6](engineering/decisions/0060-developer-execution-mode.md)** — dev mode
   cannot bootstrap a machine. ⭐ The intuitive reading was **measured wrong**: the schema marker lives
   in **STATE** (sandboxed) while the config it describes lives in **CONFIG** (shared).
2. **`cco dev seed` on a populated dev root says so and does nothing** — exit 0 naming `cco dev
   reset`, **no `--force`**. Design §8.1.
3. **The documentation scope of A10.2 is widened** — see Tasks.
4. **Wave 1 stands alone**: refusals name wave-2 verbs with *"not implemented yet"* rather than
   *"unknown command"*. ⚠ Not verifiable in-container — see the gates table.
5. **FI-86 proposal 1 is out of scope** of the divergence policy, by ruling — one line, independent.

### Non-obvious things the next session would otherwise rediscover

- 🔴 **The forked `analyst` subagent could NOT write its own artifact** — twice, in both analyses,
  despite `Write` being listed in the skill's `allowed-tools`. Both documents were persisted by the
  lead from the agent's returned text. **Expect this and plan for it**: ask the agent to return the
  full verbatim document, never only a summary.
- ⭐ **Corrections in the two analyses and in FI-88 are dated additions that leave the original
  readable**, as `rules/documentation.md` requires for historical artifacts. **Do not "tidy" them into
  substitutions** — the retraction's value is that the original claim and its refutation sit together.
- ⭐ **HV-4 was closed by measurement rather than left owed**: `ln` on the shared bind succeeds,
  `nlink=2`, identical inode, same `dev` as the version files, **and the discrimination check failed
  as it must**. ⚠ It measures *this* mount — the implementation must **check and degrade** to
  GC-4d(A), never assume.
- ⭐ **A label≠HEAD divergence is not staleness by itself.** Measure with
  `git diff --name-only <build-ref>..HEAD`: documentation-only means **no rebuild is owed**. GC-3's
  ruling is exactly this reasoning, systematised.
- ⭐ **`claude doctor` is a machine-readable per-session update-state oracle that cco consults
  nowhere.** It reports version, install path, whether auto-update is on, **and the env var that
  disabled it, by name**. Open question 1 of the sub-analysis is whether cco may depend on it — it is
  a stable-looking but **unversioned** text surface.
- ⭐ **`--dev` already forks the Claude Code install dir** — `lib/paths.sh:773` re-points
  `CCO_CACHE_HOME` and `:76-78` hangs the install dir off it. A per-session install root is
  **implemented and shipped**, to be **priced** (~215 MB per version per root) rather than invented.
- 🔴 **In-session `docker run` returns rc 0 with EMPTY stdout** — read image labels with
  `docker image inspect`, never `docker run`. And `docker run <img> <cmd>` does **not** replace an
  ENTRYPOINT without `--entrypoint`: it launches Claude Code and *looks* successful.
- 🔴 **A session cannot enumerate its peers**: `docker ps` in-session returns **one line**, and
  `ls /var/lib/cco-internal/state/cco/` is **Permission denied** (the ADR-0047 boundary, by design).
  Any cross-session coordination must go through the host, through `cco __store`, or through the
  shared install dir itself.
- 🔴 **`lib/utils.sh:318` writes `version=${CCO_VERSION:-}` and `CCO_VERSION` is assigned nowhere in
  the repository** — one hit repo-wide, the consumer itself. The slot FI-89 needs **exists and has
  always written empty**. Repairing it is a measured defect fix with value independent of every gate.
- 🔴 **Nothing anywhere compares the image label to the CLI**: the repo's only `docker image inspect`
  is an existence check (`lib/utils.sh:389`). §6.2 is specified and **unimplemented**, and its tests
  say so (`tests/test_dev_protection.sh:18`, `tests/test_dev_mode.sh:19`).
- ⭐ **This project's sessions mount ~30 individual per-file binds** under `/workspace/.claude/`. That
  is the live subject of the file-overlay branch.
- `isolation: worktree` on the Agent tool is **refused** in this repo — create the worktree by hand.

## Reference documents

- [roadmap.md](roadmap.md) — the SSOT. **[Before wave 2](roadmap.md#before-wave-2--session-execution-identity--concurrency-analysis)** carries all nine rulings and the next step
- [environment/analysis/session-execution-identity.md](environment/analysis/session-execution-identity.md) — **approved**; the three identity axes, the 16-row combination table, the mutation windows, GC-1…GC-5, host verifications H1–H8
- [environment/analysis/harness-update-orchestration.md](environment/analysis/harness-update-orchestration.md) — **approved**; the measured update mechanism, alternatives H0–H8, GC-4a…GC-4d, host verifications HV-1–HV-7
- [improvements.md](improvements.md) — **FI-88 property 2 retracted**; FI-86 · FI-87 · FI-89 open, FI-85 closed
- [engineering/decisions/0060-developer-execution-mode.md](engineering/decisions/0060-developer-execution-mode.md) — the dev-mode contract, six amendments; **D7** is what GC-1/GC-2 amend
- [environment/decisions/0039-native-claude-install.md](environment/decisions/0039-native-claude-install.md) — the territory every GC-4 remedy **extends, never reverses**
- [cli/decisions/0059-message-classification-and-the-start-warning-gate.md](cli/decisions/0059-message-classification-and-the-start-warning-gate.md) — D1/D2, the taxonomy every message here is classified under
- [environment/decisions/0045-session-running-registry.md](environment/decisions/0045-session-running-registry.md) — who knows which sessions are live, and why a session cannot ask
- [engineering/design/dev-execution-mode.md](engineering/design/dev-execution-mode.md) — **§6.2** is the slot this design replaces
- [engineering/analysis/dev-execution-mode-decisions.md](engineering/analysis/dev-execution-mode-decisions.md) — the clinic, **historical**; read it only for *why* an alternative was rejected
