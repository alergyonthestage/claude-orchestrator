# Handoff — 2026-09-06 · The design is APPROVED and MERGED. The next unit is the PLAN, on U1.

> **Ephemeral.** The previous handoff was deleted before this was written. It links **out** to the
> roadmap, ADRs, design and analyses — nothing links back to it.
>
> Written for a session that remembers **nothing** of the one that produced it. Everything below is
> either measured and cited, or named as unmeasured.

## Where we are

**Phase: leaving Design, entering Plan.** The analysis line closed on 2026-09-04; the one design it
called for was written, verified against the code, approved, and **merged into `develop`** on
2026-09-06. Eleven decisions are ruled. **Nothing is implemented** — not one line of code changed.

```mermaid
flowchart TB
    AN["analysis + sub-analysis<br/>✅ APPROVED, 9 gates ruled"] --> DS
    DS["design · session execution identity<br/>✅ APPROVED + MERGED (3eeb409)<br/>GC-5 ruled here, +2 gate rulings"] --> U1
    DS --> U2
    U1["🔴 U1 · steps 1-4 · THE DEFECTS<br/>FI-89 record · P0 announce · SH-1/SH-2<br/>two LIVE breakages"] --> U2
    U2["U2 · steps 5-13 · THE POLICY<br/>cco.version label · reader · §LS · §PB · §CS · docs+ADRs"]
    U1 -.->|"launching /plan on U1 = PHASE GATE"| G(("🔴 GATE"))
```

### State, measured 2026-09-06

| Claim | Measured |
|---|---|
| Branch / tree | on **`develop`**, working tree **clean**. ⚠ Host and container share one tree — `git branch --show-current` before any write |
| ✅ **The unit branch IS merged** | `git merge-base --is-ancestor feat/environment/session-execution-identity develop` → **true**. Merge commit **`3eeb409`**, `--no-ff` per the repo's convention (`ff32d88`, `f44a747` are merge commits even where ff was possible). Documentation only: 6 files, +2638/−106 |
| 🔴 **`develop` is ahead of `origin/develop`; the push is a HOST step** | **detected, not assumed** (`rules/git-practices.md`): SSH remote, `credential.helper` **NONE**, `GITHUB_TOKEN`/`GH_TOKEN` **unset**, `gh` **not logged in**, **`~/.ssh` empty**. ⚠ **No count is written here** — `git rev-list --count origin/develop..develop` is the answer; a count is invalidated by the commit that states it |
| ✅ **No rebuild is owed** | measured with **GC-3's own predicate**, on this tree: label `cco.build-ref: develop@930918c`; `git diff --name-only 930918c..HEAD` → **6 paths, all under `docs/maintainers/`**, zero baked paths. ⭐ §6.2's *currently specified* predicate (ref equality) would have cried "stale" on the very tree that defines the correct one — this is the design's own worked example LS-4a, running on itself |
| Suite | **not run** — this session changed documentation only. Baseline on `develop` was 1837/7/1844 with the `Results:` line present |
| Branch cleanup | `feat/environment/session-execution-identity` **deleted** after this handoff was committed (`git branch -d`, per `rules/git-practices.md`) |

## Gates still open

| Gate | What unblocks it |
|---|---|
| 🔴 **launching `/plan` on U1** | **the phase-transition gate.** U1 = design steps **1-4**: the launcher-identity record (FI-89), the `cco build` announcement (P0), and the entrypoint repair (SH-1 + SH-2). [design §10](environment/design/session-execution-identity.md) · [roadmap](roadmap.md#before-wave-2--session-execution-identity--concurrency-analysis) |
| 🔴 **push `develop`** | **host only** — measured above. `git push origin develop` from the Mac. ⚠ It is **not** a precondition of anything in-session |
| 🔴 **the five ADRs the design triggers** | named with object and home in [design §11](environment/design/session-execution-identity.md): **ADR-0060 A7** · **ADR-0059 A3** · **new `environment/decisions/0061-harness-update-orchestration.md`** · **ADR-0039 A1** · **ADR-0045 amendment** (GC-5's home). Written at Plan/Implement, **not before** — their object is the policy the design specifies |
| 🔴 **the CT list — a contribution, never a certification** | GC-1(A) needs the named legitimate cross-testing workflows: **CT1–CT6 are candidates derived from the repo**; the maintainer corrects and extends them. ⚠ **Does not block anything** — GC-1(A) keys on `_cco_install_provenance`, not on a list. See [analysis §Combination table](environment/analysis/session-execution-identity.md) |
| 🔴 **2 decisions the lead declined to rule (wave 1)** | the fan-out guard **superset**, and the **two rename guard placements** — both user-perceivable, both wave-2 material. Detail in *Context* |
| 📝 **HV-1 — the pivot, host-only** | whether a `claude` process **ever** re-execs inside a live container. ⭐ The design **bounds the re-read**: [§9](environment/design/session-execution-identity.md) names the exactly four parts that would be **re-read, not applied**, and states what needs no re-reading and why |
| 📝 **HV-2 · HV-3 · HV-5 · HV-6 · HV-7** and the parent's **H1 · H2 · H3 · H5 · H6 · H7 · H8** | ⚠ **read the naming warning in *Context*** — `H<n>` means different things in the two analyses. Design §9 maps each verification to the rule that leans on it; none blocks |
| 📝 **host: the wave-2 refusal wording** | *"not implemented yet"*, never *"unknown command"* — **unverifiable in-container**: the operator shim answers `cco dev <sub>` with the host-only refusal first, for an invented subcommand too (measured) |
| 📝 **the doc-anchor convention** | headings carrying mutable status break their own anchors. ⭐ **Applied but not decided** — the roadmap heading deliberately carries no status suffix. Making it a convention (explicit anchors, or a suite lint) is the maintainer's |
| **the file-overlay branch** | `feat/claude-view-file-overlays` — **rares' work, a unit to verify, not a branch to sweep**. ⚠ **out of every cleanup sweep**, local and remote. Confirmed 2026-09-06 as the only unmerged local branch; left untouched |
| 📝 **the `_secret_scan_staged` pipefail contract** | raised by A2's review, **still never ruled** |
| **A1's roadmap entry → [roadmap-history.md](roadmap-history.md)** | ~450 lines of a closed unit; its branch is gone, so the automatic trigger can never fire again — it needs a decision, not a trigger. ⚠ **See *Context* — this pattern just recurred** |
| **[A9](roadmap.md) · [A2](roadmap.md) · [A3](roadmap.md) · [A6](roadmap.md) · [A7](roadmap.md) · [A12](roadmap.md)** · FI-58 leftovers · [FI-72](improvements.md) · FI-73 · FI-74 · FI-76 · FI-78 · FI-81 · FI-82 · FI-83 · FI-84 | the rest of Block A |

## How to resume

1. `git branch --show-current` — expect **`develop`**; host and container share one working tree.
2. **Read the design, not the analyses**, to find out what to build:
   [`environment/design/session-execution-identity.md`](environment/design/session-execution-identity.md).
   Start at **§ Criteria** (the two rulings that shaped it), then **§10 Implementation steps** (the
   U1/U2 split), then **§7** (the per-rule discrimination contract — this is what the tester derives
   from). The analyses are for *why an option was rejected*, not for what to build.
3. **`/plan` on U1 only.** U1 is steps 1-4 and is mergeable and verifiable **without any part of the
   policy existing**. Do not fold U2 into it.
4. **Do not re-sequence A10.2 wave 2's other five items.** This design replaces §6.2's slot; the rest
   is unaffected.
5. ⚠ **Do NOT read `engineering/analysis/dev-execution-mode-decisions.md` to find out what to build.**
   It is **historical** — read it only to see *why* an alternative was rejected.

## Tasks

The [roadmap](roadmap.md) is the single source of truth for status; this list points at it.

- [ ] 🔴 **`/plan` on U1** (phase gate) — design steps 1-4, [roadmap](roadmap.md#before-wave-2--session-execution-identity--concurrency-analysis)
- [ ] 🔴 **Implement U1**, with tests by an independent role derived from [design §7](environment/design/session-execution-identity.md). Each guard shown to **fail when neutralised** before its pass is believed
- [ ] 🔴 **`git push origin develop`** (**host**)
- [ ] 🔴 **Write the five ADRs** — named in [design §11](environment/design/session-execution-identity.md); at Plan/Implement, not before
- [ ] 🔴 **Get the CT list corrected and extended** by the maintainer — GC-1(A)'s contribution, blocks nothing
- [ ] 🔴 **Rule the two wave-1 decisions** (fan-out superset · rename guard placement) — see *Context*
- [ ] ▶ **Plan and implement U2** — design steps 5-13
- [ ] 📝 **Run HV-1** (host) — the pivot; and HV-2/3/5/6/7 when convenient. [Design §9](environment/design/session-execution-identity.md) says what each one would change
- [ ] 📝 **Host: verify the wave-2 refusal wording**
- [ ] 📝 **Decide the doc-anchor convention** — and consider a suite lint for internal anchors. ⚠ If built, it **must skip code spans**: a throwaway linter flagged a document for the anchor syntax quoted inside backticks. Same class as INV-CCOSPEC's Rule B
- [ ] ▶ **A10.2 wave 2's other five items** — `cco dev seed|reset|list|config|project` · `clean` scoping + `--images` · fixtures · `project.dev.yml`. **§6.2's slot is this design's**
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

### What this session decided, and where it lives

Four rulings, all recorded twice on purpose — the [roadmap](roadmap.md) for **status**, the
[design](environment/design/session-execution-identity.md) for **rationale**. No ADR carries them yet;
that is deliberate (see the gates table).

| Gate | Ruling, in one line |
|---|---|
| **C1 — GC-5** | **ABSORBED.** The design **rules GC-5** instead of leaving it to FI-89: the **running-registry marker** is the record, the **per-container environment** is the in-session read path — **diagnostic-only, never a gate input, never carrying `REPO_ROOT`** — and the **container label is declined**, with the one condition that would bring it back recorded. Home: an **ADR-0045 amendment**. FI-89 becomes **U1 steps 1-2** |
| **C2 — acceptance** | **policy + a per-rule discrimination contract**: every rule names the observation a test makes *and* what must fail when the guard is neutralised (design §7, 38 rows) |
| **Sequencing** | **SPLIT into U1 + U2.** U1 = steps 1-4, the measured defects; U2 = steps 5-13, the policy. U1 plans and merges alone because SH-1's ~30 s machine-wide ENOENT window and SH-2's livelock are **live breakages**, and the design itself says SH must not wait on a gate nor be traded against one |
| **`~/.cco` "machine floor"** | **DEFAULT, not clamp.** A project or session may lift a machine `pinned`. The clamp was put and **not taken**: it needs an ordering over two positions of which neither is unambiguously safer (`pinned` protects peers, `follow` protects the security-fix stream ADR-0039 opted into), and it would break the precedence shape used everywhere else (ADR-0036 D3) |

### 🔴 Two things the design found that the analyses did not contain

Both change *what gets built*, and both are the same shape: **an oracle that would have made a guard
unreachable**.

1. **The image must gain a `cco.version` LABEL** (never a tag). An npm/brew `REPO_ROOT` **has no
   `.git`**, so `_cco_build_ref` returns `unknown` and **GC-3's path-class diff is structurally
   uncomputable for an end user**. Without a second field, GC-1(A)'s `die` tier could **never fire**.
   ⇒ GC-1(A)'s two-tier structure is **mechanically necessary**, not a policy preference: two
   audiences, two oracles, each the one that discriminates for its audience. ⚠ A **label**, never a
   tag — `packaging-distribution.md` §4's orthogonality sentence and B1/B2's reserved
   `:<package.version>` refinement are untouched.
2. **`claude --version` is NOT an oracle for "which version is this session running".** It execs the
   **symlink**, so it reports what is *installed*. Under divergence it answers the wrong question
   while looking authoritative, and a guard built on it is **unreachable by construction**
   (`installed == running` always). The design sources `running` from `/proc/<ancestor>/exe`.

### 🔴 A claim carried by BOTH analyses was measured FALSE

*"`config/entrypoint.sh:334` is the only place cco execs `claude`"* — **there are two**: `:334`
(`tmux new-session`, which runs tmux as a **child** and waits on its exit code — **not** an `exec`)
and `:340` (`exec gosu claude claude …`). They are the two arms of one `if`/`else` opened at `:331`.

The design's first draft placed **CS-1 and CS-6** *"before `:334`"*, which lands **inside the tmux
arm** and would have made both guards unreachable on the other path. Corrected to `:331`, with two
new discrimination rows (**CS-1b, CS-6e**) that assert **both** launch modes.

⭐ **The multiplier, and why C2 exists**: *a test written for one mode passes either way.* Nothing
would have failed. Same class as *"a named list is a lower bound"*, but on an `if` rather than a list.

### 🔴 The forked skill agent could NOT write its own artifact — THIRD occurrence

`/design` runs forked; the agent reported *"I am running in read-only planning mode — no Write/Edit
tool is present in my toolset"* and the **lead persisted the document from the returned text**. This
happened twice with `/analyze` in the previous sessions.

⇒ **Expect it and plan for it**: ask the forked agent to return the **full verbatim document**, never
only a summary. ⚠ **And unescape**: the text arrives HTML-escaped (`&lt;` `&gt;` `&amp;`), so
`sed -e 's/&lt;/</g' -e 's/&gt;/>/g' -e 's/&amp;/\&/g'` **in that order** — `&amp;lt;` must survive as
`&lt;`, which is the correct spelling of a literal `<` inside a **mermaid** node label.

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
5. **FI-86 proposal 1 is out of scope of the divergence policy, by ruling** — but it is **U1 step 3**,
   so it is no longer a loose item.

### 🔴 A NAMING COLLISION that will mislead the next session

The two analyses both use `H<n>`, for **different things**:

| Document | `H1`…`H8` means | Host verifications are called |
|---|---|---|
| [session-execution-identity.md](environment/analysis/session-execution-identity.md) (parent) | **host verifications** | `H1`…`H8` |
| [harness-update-orchestration.md](environment/analysis/harness-update-orchestration.md) (sub) | **alternatives** (H0 baseline … H8 protect-the-prune) | `HV-1`…`HV-7` |

⇒ *"H2"* means **a host verification about dangling images** in one document and **the per-session
pinned install root** in the other. And the parent's **H4 ≡ the sub-analysis's HV-5**. **Always say
which document before quoting an H-number.** The design's §5 opens by restating this, and namespaces
its own rule IDs (`ID-`, `P0`, `PB-`, `LS-`, `CS-`, `SH-`) precisely to stay out of the collision.

### A measurement was RETRACTED in the previous session — the class is still worth knowing

*"The harness process restarted mid-session"* — recorded in [FI-88](improvements.md) **and** in the
parent analysis — is a **`ps lstart` artifact**: an arithmetic reconstruction (`btime + starttime/HZ`)
off by a constant **+3110 s on every PID**. ⭐ The clock-free oracle is the **difference** between two
processes' `starttime` tick counts (field 22 of `/proc/<pid>/stat`): **45 ticks** where a re-exec
52 minutes in would read ~311 000. ⚠ **The cause of the skew is NOT determined and must not be
attributed.**

### Non-obvious mechanics the next session would otherwise rediscover

- ⭐ **Line numbers in the analyses were stale and the design re-measured them**: the `cco build`
  announcement is **`lib/cmd-build.sh:107`** (the analysis said `:106`) and the build call is
  **`:163`** (it said `:172`); `Dockerfile` ARG/ENV is **`:88-89`** and `/opt/cco/BUILD` is **`:222`**.
  ⇒ **re-measure a cited line before editing at it.**
- 🔴 **`git merge -F -` does NOT read from stdin**, unlike `git commit -F -`: it fails with
  `error: could not read file '-'`. Write the message to a file. ⚠ It failed **silently enough to
  look done** — the shell reported the error but the subsequent `git log` showed the *old* tip. Verify
  a merge with `git merge-base --is-ancestor <branch> develop`, never with the command's exit path.
- ⚠ **`git` hits `dubious ownership` intermittently here, and the mechanism is now measured**: the
  repo root **transiently stats as `0:0`** on this virtiofs mount (observed once; `1001:1001` twelve
  times in a row), with the real uid 1001. `git status` returned rc `0,128,128,128,128` and then went
  green. ⚠ **The cause of the flap is NOT determined.** `~/.gitconfig` is a **read-only** host mount,
  so `git config --global` is not a route — use
  `GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=safe.directory GIT_CONFIG_VALUE_0='*'`.
- ⚠ **The `roadmap-history` consolidation trigger just became unfireable for this entry — the second
  instance of a known pattern.** The trigger is *"the branch appears among the merged **and** its
  roadmap entry is `done`"*. Here only the first held (the entry is **not** done: U1 and U2 are
  unimplemented), so it correctly did not fire — but the branch is now deleted, so when the entry
  *does* become done the trigger can never fire. **A1's entry has exactly this problem already.**
  ⇒ this is a **decision owed**, not a trigger that will fire; and the coupling of a
  documentation-consolidation trigger to a git ref's lifetime is worth the maintainer's attention.
- 🔴 **In-session `docker run` returns rc 0 with EMPTY stdout** — read image labels with
  `docker image inspect`, never `docker run`. And `docker run <img> <cmd>` does **not** replace an
  ENTRYPOINT without `--entrypoint`: it launches Claude Code and *looks* successful.
- 🔴 **A session cannot enumerate its peers**: `docker ps` in-session returns **one line**, and
  `ls /var/lib/cco-internal/state/cco/` is **Permission denied** (the ADR-0047 boundary, by design).
  This **bounds the solution space** and is part of why GC-4b was ruled (A).
- ⭐ **`--dev` already forks the Claude Code install dir** — `lib/paths.sh:773` re-points
  `CCO_CACHE_HOME` and `:76-78` hangs the install dir off it. A per-session install root is
  **implemented and shipped**, to be **priced** (~215 MB per version per root) rather than invented.
  The design names it as reachable and **does not** make it the default.
- `isolation: worktree` on the Agent tool is **refused** in this repo — create the worktree by hand.

## Reference documents

- [roadmap.md](roadmap.md) — the SSOT. **[Before wave 2](roadmap.md#before-wave-2--session-execution-identity--concurrency-analysis)** carries every ruling and the next step
- [environment/design/session-execution-identity.md](environment/design/session-execution-identity.md) — **APPROVED**; the artifact to build from. §Criteria · §5 the rules · §6 the message table · §7 the discrimination contract · §9 what HV-1 would change · §10 the U1/U2 split · §11 the five ADRs
- [environment/analysis/session-execution-identity.md](environment/analysis/session-execution-identity.md) — **approved**; the three identity axes, the 16-row combination table, the mutation windows, GC-1…GC-5, host verifications H1–H8
- [environment/analysis/harness-update-orchestration.md](environment/analysis/harness-update-orchestration.md) — **approved**; the measured update mechanism, alternatives H0–H8, GC-4a…GC-4d, host verifications HV-1–HV-7
- [improvements.md](improvements.md) — FI-86 · FI-87 · FI-88 · FI-89 all now carry the design's ruling in their `Status`; FI-88 property 2 retracted; FI-85 closed
- [engineering/decisions/0060-developer-execution-mode.md](engineering/decisions/0060-developer-execution-mode.md) — **D7** is what GC-1/GC-2 amend
- [environment/decisions/0039-native-claude-install.md](environment/decisions/0039-native-claude-install.md) — the territory every GC-4 remedy **extends, never reverses**
- [cli/decisions/0059-message-classification-and-the-start-warning-gate.md](cli/decisions/0059-message-classification-and-the-start-warning-gate.md) — D1/D2, the taxonomy every message is classified under
- [environment/decisions/0045-session-running-registry.md](environment/decisions/0045-session-running-registry.md) — GC-5's home
- [engineering/design/dev-execution-mode.md](engineering/design/dev-execution-mode.md) — **§6.2** is the slot the new design replaces; it shrinks to a pointer at U2 step 13
