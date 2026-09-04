# Session execution identity & concurrency — analysis

**Domain**: `environment` · **Status**: **APPROVED** — direction gate ruled 2026-09-04 · **Date**: 2026-09-04
**Precondition**: FI-85 closed 2026-09-04 (attribution resolved, mechanism not isolable)
**Scope in**: FI-86 proposal 2 · FI-87 (whole) · design [§6.2](../../engineering/design/dev-execution-mode.md) · FI-88 (question 2) · FI-89 *as input only*
**Scope out**: FI-86 proposal 1 (`cco build` announcing its ref and `REPO_ROOT`) — one line, independent of every decision here

## § Criteria — ratified at the launch gate, 2026-09-04

Recorded here because the criteria gate is closed and must not be re-opened.

1. **Depth = "facts + proposed matrix."** Measure the three identity axes and the concurrency mechanisms; **enumerate** the CLI↔image↔harness combinations and **propose** a classification (legitimate / illegitimate / deliberate-only) plus **a remedy shape for each boundary** — production (`cco build`), launch (`cco start`), consumption (in-session). Classification and remedies are **labelled SUGGESTIONS**; the maintainer chooses or corrects at the direction gate. A proposal is never presented as a decision taken.
2. **Evidence = "in-session + host gaps named."** Everything measurable from inside the container is measured. Every claim **not** measurable from here is **marked as such** and carries the **exact host command**. The analysis does **not** stop to wait for host measurements; it closes with a separate **§ Host verifications owed**.

### The maintainer's requirement — verbatim

> *a system that stops working is wrong; a system that requires a restart, says so explicitly and keeps working on the stale version — or forces the restart when divergence is dangerous — is correct, if explicit and designed.*

Auto-propagating updates without a rebuild are a **real benefit**. The goal is to **keep them** and simultaneously stop one session pulling the binary out from under another.

---

## § Direction gate — ruled by the maintainer, 2026-09-04

Recorded as a dated addition; the options below are left readable exactly as they were put.

| Gate | Ruling | What it means |
|---|---|---|
| **GC-1** | **option (A)** — two-tier by audience | Divergence keys on `_cco_install_provenance`. End user (`npm` / `brew`, and **`unknown` fail-safe**) ⇒ `die` + `--force` when the diff is **code**. Developer (`clone`) ⇒ `warn`, gating via ADR-0059 D1 |
| **GC-2** | **option (A)** — extend ADR-0059's gate to `cco build` | Scoped by the **property**, never by a verb list: *"this invocation writes tag T, and T is not the tag this CLI's environment owns"* |
| **GC-3** | **option (B)** — path-class diff with an explicit `unknown` | `git diff --name-only <build-ref>..HEAD` classified by path; `unknown` (never silence) when the build-ref commit is unreachable or the label is absent |
| **GC-4** | **split** — awareness taken, orchestration **expanded** | The **awareness** half is **taken**: record the harness version at start, report it in `cco whoami` with the comparison against the starting version, announce a mid-session change while keeping the stale version running. The **orchestration** half is **not ruled**: it goes to a correlated sub-analysis (below) |
| **GC-5** | not ruled here — **FI-89's**, rulable in parallel | The analysis's suggestion stands unchanged: (B) the registry marker as the record, (C) a container label as the in-session read path, and never `REPO_ROOT` in the environment |

### GC-4 is expanded, not pushed forward

The maintainer judged the findings on the harness axis too thin to rule and asked for a
**correlated sub-analysis** — the recursive-scope response to a scope that turns out to
contain more than one decision. Its subject, in the maintainer's own terms:

- does a runtime update **add** the new version rather than overwrite the previous one?
- do already-running sessions pick the new one up **at restart, or at the next prompt**?
- how does Claude Code's auto-update actually work?
- when one session triggers an update, must the others **follow or ignore** — and **when is
  it safe** to update them?
- does the first session that triggers it update **immediately or ask for a restart**? ⭐ That
  answer constrains every other one.
- is a **configuration lever** needed — instant sync across instances · on restart only ·
  never, because Claude is pinned?

⇒ **Sub-analysis**: `harness-update-orchestration.md`, this directory. Until it is ruled, the
harness half of FI-88 is **out** of the design that GC-1/GC-2/GC-3 unblock.

---

## § Identity axes — measured

Three axes decide "what is actually executing". They are independent, they diverge routinely, and **only one of them is announced today**.

```mermaid
flowchart LR
  subgraph HOST["host"]
    CLI["cco CLI<br/>REPO_ROOT (bin/cco:27)<br/>provenance (paths.sh:580)"]
    TREE["working tree<br/>/workspace/&lt;repo&gt;"]
    CACHE["~/.cache/cco/claude-install<br/>bin/ + share/"]
    CFG["~/.cco (CONFIG)<br/>claude-version knob"]
  end
  subgraph IMG["image"]
    LBL["LABEL cco.build-ref<br/>(Dockerfile:232)"]
    OPT["/opt/cco (baked cco)<br/>+ /opt/cco/BUILD"]
  end
  subgraph SESS["live session (container)"]
    CCO["in-session cco = /opt/cco"]
    HARN["claude = ~/.local/bin/claude<br/>→ share/claude/versions/&lt;v&gt;"]
    WT["/workspace/&lt;repo&gt; (bind)"]
  end
  CLI -->|"cco build -t IMAGE_NAME REPO_ROOT<br/>(cmd-build.sh:172)"| IMG
  CLI -->|"cco start<br/>identity NOT recorded"| SESS
  IMG --> CCO
  CACHE -->|"rw bind, shared by every session"| HARN
  CFG -->|"forwarded only when the file exists<br/>(cmd-start.sh:2024-2026)"| HARN
  TREE -->|"single tree, host + all sessions"| WT
```

### Axis 1 — the **launcher** (which cco ran `cco start`)

| Fact | Evidence |
|---|---|
| `REPO_ROOT` is derived from the script location by a `readlink` loop | `bin/cco:20-27` |
| `IMAGE_NAME` defaults to `claude-orchestrator:latest`, with `CCO_IMAGE_NAME` as the explicit seam | `bin/cco:44`, `bin/cco:279` |
| Provenance classifier (`npm` / `brew` / `clone` / `unknown`); `-e` probe, so a worktree classifies `clone` (ADR-0060 A5) | `lib/paths.sh:580-589`, existence probe at `:587` |
| The identity block (`version` · `provenance` · `REPO_ROOT`) is **host-branch only** — it sits inside `if ! _cco_container_operator` | `lib/cmd-whoami.sh:54`, fields at `:74-76` |
| **Measured in-session**: no `CCO_*` variable carries the launcher's version, provenance or `REPO_ROOT`. The set is access, paths, session context and store totals only | `env \| grep '^CCO_'` in this session |
| 🔴 **New measurement — the slot exists and is always empty.** The running-registry marker writes `version=%s` from `${CCO_VERSION:-}`, and **`CCO_VERSION` is assigned nowhere in the repository**: a repo-wide grep returns exactly one hit, the consumer itself | `lib/utils.sh:318`; `grep -rn CCO_VERSION` → 1 hit, no assignment |

⇒ FI-89's prerequisite is **already 90% built and silently writing nothing**. The host-side marker written at `lib/cmd-start.sh:2932` is the natural home for launcher identity, and it currently records a start timestamp and an empty version field.

**The accidental era channel, re-measured in this session and confirmed non-contractual:**

| Signal | This session | Meaning | Test coverage |
|---|---|---|---|
| mount `/etc/cco/agents-report` (ADR-0058) | **present** | launcher postdates ADR-0058 | `grep -rn agents-report tests/` → **0** |
| `CCO_CLAUDE_ENTRIES` (ADR-0057) | `rw,rw,rw,rw` | launcher postdates ADR-0057 | `grep -rln CCO_CLAUDE_ENTRIES tests/` → **0 files** |

⚠ It reports an **era**, never a version; it **decays** once every launcher postdates those ADRs; and **zero tests assert it**, so any refactor removes it silently. It is not an answer.

### Axis 2 — the **image** (which cco code runs *inside* the session)

| Fact | Evidence |
|---|---|
| The image is the code identity of the in-session cco; `/opt/cco` is baked and no host `lib/` is mounted | `bin/cco:36-44` (comment), **measured**: `grep -c /opt/cco /proc/self/mountinfo` → **0** |
| The ref is baked twice: file `/opt/cco/BUILD` and `LABEL cco.build-ref` | `Dockerfile:215`, `Dockerfile:232` |
| `_cco_build_ref` is fail-safe, never fail-closed (`unknown` on no-git / detached) | `lib/cmd-build.sh:25-37`, consumed at `:117` |
| `cco build` builds **the tree of the cco that runs it** | `bin/cco:27` + `lib/cmd-build.sh:172` (`docker build … -t "$IMAGE_NAME" "$REPO_ROOT"`) |
| The act is mute: it prints only the image name and a success line | `lib/cmd-build.sh:106`, `:173` — neither the ref nor `$REPO_ROOT` |
| 🔴 **Nothing anywhere compares the label to the CLI.** The **only** `docker image inspect` call site in the repository is the existence check | `grep -rn "image inspect" lib/ bin/` → **1 hit**, `lib/utils.sh:389` |
| §6.2 is therefore **specified but unimplemented**, and the tests say so explicitly | `tests/test_dev_protection.sh:18`, `tests/test_dev_mode.sh:19` |
| In-session `whoami` reads `/opt/cco/BUILD`, not the label | `lib/cmd-whoami.sh:120-128` |

**Measured state of this machine, 2026-09-04:**

| Artefact | Value |
|---|---|
| branch / HEAD | `develop` / `ff32d88`, working tree clean |
| `claude-orchestrator:latest` | id `sha256:0115899d…`, created `2026-09-04T10:03:43Z`, label `cco.build-ref: develop@930918c` |
| `/opt/cco/BUILD` (in this session) | `develop@930918c` — agrees with the label |
| this container | `claude-orchestrator-claude-run-26d43cff26c8`, `.Image = sha256:0115899d…`, started `2026-09-04T10:14:43Z` |
| `claude-orchestrator-dev:latest` | `cco.build-ref: develop@1766f5b`, created `2026-09-03T07:14:25Z` — **coexists** |
| `claude-orchestrator-ytdl:latest` | labels **`null`**, created `2026-08-26T10:49:50Z` (a `FROM`-derived image; see host verification H1) |
| `docker images -a` | **no dangling entries** — a retag left nothing behind, matching FI-86's host observation |
| `package.json` version | `0.6.0` in the checkout **and** `0.6.0` in `/opt/cco` ⇒ `cco --version` is a non-discriminating oracle (ADR-0060 M3), re-measured |

⭐ **Divergence is not staleness, and this machine proves it.** `git diff --name-only 930918c..HEAD` returns exactly three paths — `docs/maintainers/handoff.md`, `docs/maintainers/improvements.md`, `docs/maintainers/roadmap.md` — across 8 commits. **No rebuild is owed.** A policy that compares label to HEAD and stops there would fire a false alarm on the very machine it is written on. This is the reasoning the analysis has to systematise (see GC-3).

### Axis 3 — the **harness** (which Claude Code the session executes)

| Fact | Evidence |
|---|---|
| Not baked; installed at first start into CACHE and left auto-updating in place | ADR-0039 D1/D2 |
| Install dir = `$(_cco_cache_dir)/claude-install` | `lib/paths.sh:76-77` |
| Bind-mounted `rw` into the session | **measured** in `mountinfo`: `/home/claude/.local/bin`, `/home/claude/.local/share/claude`, both `rw` |
| Re-pin logic compares a **marker**, not `claude --version`; on any reinstall it first `rm -rf`s the shared launcher path | `config/entrypoint.sh:259-320` |
| The channel/version knob is **CONFIG**, i.e. one global value for the whole machine | `lib/paths.sh:98-100`, forwarded at `lib/cmd-start.sh:2024-2026` only when the file exists |
| 🔴 `cco whoami` reports the harness **zero** times — re-measured | `grep -c 'claude --version\|CLAUDE_CODE_VERSION\|claude_version' lib/cmd-whoami.sh` → **0** |

**Measured in this session:**

```
claude --version                    2.1.260
~/.local/bin/claude -> …/versions/2.1.260     (symlink mtime Sep 4 04:44)
~/.local/bin/.cco-claude-channel    "latest"  (mtime Jul 26 12:08)
versions/  2.1.258 (Sep 2 08:55) · 2.1.259 (Sep 2 22:58) · 2.1.260 (Sep 4 04:44)
versions/  directory mtime          Sep 4 07:31
```

⇒ **2.1.257 is gone** (FI-88 measured it present on 09-03). The `versions/` directory mtime of **07:31 today** dates the prune. And the container started at **10:14:43** while the `claude` process (pid 98) started at **11:06:34** — **the harness process restarted ~52 minutes into a live container**, which is exactly FI-88's mechanism observed again, in a second independent instance.

🔴 **CORRECTION — 2026-09-04, same day, by the sub-analysis this GC-4 split spawned.** The sentence
above is **retracted**. `ps lstart` is **not a valid process-age oracle in this environment**: it is
an arithmetic reconstruction (`btime + starttime/HZ`) and here it is off by a constant **+3110 s on
every PID**, which no real re-exec can produce. The oracle that discriminates needs no clock at all —
the **difference** between two processes' `starttime` tick counts — and it reads **45 ticks (0.45 s)**
between PID 1 and `claude`, where a re-exec 52 minutes in would read ~311 000. `docker inspect`
(`StartedAt 10:14:43.052Z`) and `/proc/1` mtime (`10:14:43.101`) independently place both at container
start. ⇒ **no mid-session re-exec occurred**, and this project holds **no measurement** that one ever
does — nor any that it cannot (owed: HV-1). What survives of the paragraph is the **prune** (2.1.257
gone, `versions/` mtime 07:31), which is a different mechanism on a different object. Evidence:
[harness-update-orchestration.md](harness-update-orchestration.md) §Block 1.4. ⚠ The cause of the
`ps` skew is **not** determined — `btime + /proc/uptime` equals wall-clock now exactly, and
`CLOCK_BOOTTIME − CLOCK_MONOTONIC` is `0.000 s`, so neither explanation holds.

⭐ **A precedent already in the tree, and nobody has named it**: `--dev` redirects `CCO_CACHE_HOME` (`lib/paths.sh:773`), and the install dir hangs off `_cco_cache_dir` (`lib/paths.sh:76-77`). ⇒ **a dev session already gets its own Claude Code install directory.** Forking the harness install per environment is not a new mechanism to invent; it is implemented, shipped, and untested for this purpose.

---

## § Combination table — CLI ↔ image ↔ harness

**Everything in the "proposed" column is a SUGGESTION.** The maintainer chooses or corrects at the direction gate. "Deliberate-only" means: reachable, but only through an explicit act (a prompt answered, or `--force`), never as a default.

| # | CLI | image | harness | **proposed** | why | who depends on it |
|---|---|---|---|---|---|---|
| 1 | npm-installed | `latest`, ref == CLI tree | shared, auto-update | **legitimate** | the end-user default | every end user |
| 2 | npm-installed | `latest`, ref ≠ HEAD, **diff is docs-only** | shared | **legitimate** | measured on this machine: 3 doc files, no code delta ⇒ nothing is stale | every self-dev session between rebuilds |
| 3 | npm-installed | `latest`, ref ≠ HEAD, **code diff** | shared | **deliberate-only** | FI-86's incident: the session silently ran an orchestrator three feature units behind its checkout | nobody by intent; this is the failure to gate |
| 4 | **clone**, no `--dev` | `latest` built from that clone | shared | **legitimate, and it is the workflow that stops the refusal being absolute** | `CONTRIBUTING.md:52-56` — *"building the real, published image from your working tree"* is documented and endorsed; ADR-0060 D7 ruled it `note`, not refusal | the maintainer, every release build |
| 5 | **clone**, no `--dev` | `latest` built by a *different* tree (npm package, another branch) | shared | **deliberate-only** | FI-87's shape at the consumption end: clone CLI over a foreign image; `bin/cco:300`'s note fires but the image mismatch is not mentioned | nobody named yet — a candidate for the maintainer to add |
| 6 | clone `--dev` | `…-dev:latest` from the same tree | **forked install dir** (`paths.sh:773`) | **legitimate** | the sandbox's designed shape (ADR-0060 D2/D3) | every dev iteration |
| 7 | clone `--dev` (worktree A) | `…-dev:latest` built from worktree B | forked | **deliberate-only — candidate cross-testing workflow** | `rules/git-practices.md` mandates one worktree per agent, so two worktrees on one machine is the normal state, and one dev image tag serves both | agents working concurrently in worktrees |
| 8 | npm 0.7.0 → `--dev` dispatch into the clone | `…-dev:latest` | forked | **legitimate** | ADR-0060 D1's forward-compat contract; not yet shippable (`package.json` = `0.6.0`) | post-0.7.0 developers |
| 9 | any | `CCO_IMAGE_NAME=<arbitrary>` | shared | **deliberate-only, already deliberate** | explicit-wins seam, documented at `docs/users/reference/cli.md:2630`; the user typed the name, and `bin/cco:279` deliberately does not map it under `--dev` | custom-image users |
| 10 | any | project-pinned `docker.image` (typically `FROM claude-orchestrator:latest`) | shared | **legitimate — but currently unclassifiable** | ADR-0060 D7 calls §6.2 *"the only cover for a project that pins `docker.image`"*, yet a derived image's label semantics are unverified (H1) | users of `docs/users/environment/guides/custom-environment.md:227` |
| 11 | clone in a **worktree**, no `--dev` | `latest` | shared | **legitimate**, same as #4 | ADR-0060 A5 made `_cco_install_provenance` return `clone` for a worktree (`paths.sh:587`) | the mandated worktree workflow |
| 12 | any | image with **no** `cco.build-ref` label | shared | **deliberate-only, and it must say "unknown", never "ok"** | measured: `claude-orchestrator-ytdl:latest` labels = `null`; FI-86's incident image was unlabelled. A policy that reads a missing label as agreement is a false success | pre-A11 images, derived images |
| 13 | any | any | **binary swapped mid-session** (N → N+1) | **legitimate only if announced** | the maintainer's verbatim requirement lands exactly here: keep working on the stale version, say so explicitly | everyone — auto-update is a real benefit (ADR-0039) |
| 14 | any | any | **the running version pruned from `versions/`** | **illegitimate** | measured twice: 2.1.257 present 09-03, absent 09-04, `versions/` mtime 07:31. A session's interpreter can be deleted underneath it | nobody |
| 15 | two sessions, different `claude-version` intents | any | one global CONFIG knob | **structurally impossible today — a named gap** | `lib/paths.sh:98-100`: the knob is a single machine-global value. There is no per-project harness pin, so "pin this long session" cannot be expressed without freezing every session | — |
| 16 | any | any | **concurrent entrypoint re-pin** | **illegitimate** | `config/entrypoint.sh` `rm -rf "$CLAUDE_BIN"` before install, against one shared marker and one shared launcher path. Two containers starting with different `CLAUDE_CODE_VERSION` requests race on both. Not reproducible from inside (H4) | nobody |

🔴 **CORRECTION — 2026-09-04**: **row 13 is not a measured state.** A binary swap under a live
process is documented as impossible for the TUI (*"applies on the next launch, never mid-session"*)
and is prevented structurally by inode binding. The row that survives as a real hazard is **row 14**,
the prune. See the correction in §Identity axis 3.

### Candidate cross-testing workflows, derived from the repo — for the maintainer to **correct and extend**

Named because a named workflow is the only thing that stops the refusal being absolute. This list is a **lower bound** and is offered for contribution, not for certification.

| # | Workflow | Source in the repo |
|---|---|---|
| CT1 | Build the real published image from the working tree | `CONTRIBUTING.md:52-56`, ADR-0060 D7 |
| CT2 | Verify a CLI change against an image built from a different branch (row 7) | `rules/git-practices.md` worktree-per-agent + one `…-dev:latest` tag |
| CT3 | Reproduce a user's reported combination (old image + current CLI) | FI-85's own separating experiment, run 2026-09-04 — it *required* CLI-old × image-new |
| CT4 | Pin a harness version to bisect a Claude Code regression | `cco build --claude-version` (`lib/cmd-build.sh:120`), FI-85's E4 |
| CT5 | Run a custom derived image against the current CLI | `docs/users/environment/guides/custom-environment.md:227` |
| CT6 | Run an explicitly named image via `CCO_IMAGE_NAME` | `docs/users/reference/cli.md:2630`, `tests/test_dev_mode.sh:625-667` |

⭐ **CT3 is decisive for the ruling.** FI-85's own closure was only possible because a mixed CLI↔image combination was runnable. A policy that blocks mixed combinations absolutely would have made that investigation impossible — and it is the investigation whose closure is this analysis's precondition.

---

## § Concurrent mutation windows

The question "what protects a live session from another session's update" has **different answers per resource**, and the differences are the whole design.

| Resource | Shared by | Mutable while a session is live? | Propagation to a live session | Evidence |
|---|---|---|---|---|
| image **content** | every session on that tag | **no** — a container pins the image by ID | none | measured: container `.Image = sha256:0115899d…`, a content address |
| image **tag** | every *future* start | **yes** — any `cco build` moves it | next start only | `lib/cmd-build.sh:172` |
| old image bytes after a retag | — | **removed, not dangling** | none for a running container (it holds a reference) | measured: `docker images -a` shows no dangling entries; FI-86 observed the same host-side |
| `/opt/cco` (in-session cco) | — | **no** — baked, zero mounts | none | measured: 0 `/opt/cco` mounts |
| **Claude Code install dir** | **every non-dev session on the machine** | 🔴 **yes** — written by the installer, pruned by the updater | **immediate** (rw bind) | ADR-0039 D1; measured mounts; 2.1.257 pruned; process restart 11:06:34 inside a container started 10:14:43 |
| `~/.cco` CONFIG (incl. `claude-version`) | every session + the host | yes | next start (read at start) | `lib/cmd-start.sh:2024-2026` |
| working tree `/workspace/<repo>` | host + every session mounting it | yes | **immediate** | measured: one tree, host and container |
| running registry `<state>/cco/running/` | host writers only | yes | near-live (dir bind) | ADR-0045 §2; `lib/utils.sh:312-345` |

```mermaid
sequenceDiagram
    participant S1 as session A (live)
    participant HOST as host
    participant IMG as image tag
    participant CACHE as ~/.cache/cco/claude-install
    participant S2 as session B (starting)

    Note over S1: pinned to image sha256:0115899d…
    HOST->>IMG: cco build (retag)
    Note over S1: UNAFFECTED — content-addressed
    S2->>IMG: cco start → resolves the NEW image
    Note over S2: divergence appears only here
    CACHE-->>S1: auto-update writes 2.1.260 (04:44)
    CACHE-->>CACHE: prune removes 2.1.257 (07:31)
    Note over S1: harness process re-execs 11:06:34<br/>onto a binary installed 6h22m earlier
```

🔴 **CORRECTION — 2026-09-04**: in the table above, the **Claude Code install dir** row's
*"Propagation to a live session: **immediate**"* is **wrong**, and the diagram's *"harness process
re-execs 11:06:34"* note with it. Propagation is **not** immediate: a live process holds the inode,
and the boundary is the **next `claude` process start** — under cco, `exit` → `cco start`. The row's
*"mutable while a session is live"* stays **yes** for the directory, but what mutates is the *symlink*
and the *file set*, never the running process's binary. See §Identity axis 3's correction.

**The asymmetry is the finding.** The image is safe by construction — Docker's content addressing already gives the property the maintainer's requirement asks for: a live session *keeps working on the stale version*, silently. What it does **not** do is *say so explicitly*. The harness has the opposite problem: it is neither stable **nor** explicit.

**A concurrency fact that bounds the whole problem**: two sessions of the *same* project cannot coexist — `lib/cmd-start.sh:1576-1578` dies on `Project '<name>' already has a running session`. So "*n* containers share one image" always means *n distinct projects*, each with its own `cco.project` label (`lib/cmd-start.sh:2001`) and container name `cc-<project>` (`:1999`). ⇒ **the shared mutable surface between concurrent sessions is exactly: the image tag, the harness install dir, CONFIG, and any co-mounted working tree.** Nothing else is shared and writable.

**Registry limitations, measured**: the marker is keyed by project name, one file per project (`lib/utils.sh:312-321`). It is *not* readable by the claude user — `ls /var/lib/cco-internal/state/cco/` → **Permission denied**, exactly as ADR-0047's reconciliation requires. And `docker ps` in-session returns **only this container** (measured), so a session cannot count its peers by any route it owns. ⇒ **any "how many sessions share this?" answer must come from the host, or through `cco __store` under the cco-svc elevation.**

---

## § Proposed remedy per boundary — SUGGESTIONS

### Boundary 1 — production: `cco build`

**Measured gap**: there is **no pause mechanism on `cco build` at all**. ADR-0059's gate is armed in `cmd_start` (`lib/cmd-start.sh:2905-2917`) and covers `start`/`new` (D7, D9). `cmd_build` (`lib/cmd-build.sh:38-174`) never arms a capture and never calls `_cco_warn_gate`. So on the verb that actually rewrites the shared tag, FI-87's notice is pure text with zero friction — and in FI-87's observed run the prompt only escalated because of **two unrelated config-hygiene warnings**. A gate that fires only when something *else* is wrong is not a gate.

**Suggested shape** (choice belongs to GC-2):
- announce first — FI-86 proposal 1, out of scope and free: `Building '<image>' from <build-ref> (<REPO_ROOT>)`;
- then a **decision point on the target tag**, keyed on `_cco_install_provenance` × the tag being written. Writing `claude-orchestrator:latest` from a `clone`/`unknown` provenance is exactly CT1 — legitimate, so the remedy must be a *confirmation*, not a refusal;
- ADR-0059 A2/D20's rule classifies it: this message **must** ask the user to decide, therefore **it must not be a `note`** (which is what `bin/cco:300` emits today).

### Boundary 2 — launch: `cco start` (design §6.2)

**Measured gap**: unimplemented (one `docker image inspect` call site, existence only).

**Suggested shape**:
- read the label with `docker image inspect` — **never `docker run`** (FI-82: rc 0, empty stdout; and `docker run <img> <cmd>` without `--entrypoint` launches Claude Code and *looks* successful);
- three-way classification, not two: `agree` · `diverge` · **`unknown`** (row 12 — a missing label must never read as agreement);
- **the staleness test is a path-class diff, not a ref comparison** (GC-3): `git diff --name-only <build-ref>..HEAD`, classified by path. Docs-only ⇒ no message at all. This machine is the proof.
- if a message fires, its level follows ADR-0059 D2: a divergence the user should act on before working inside the session is a **`warn`**, which gates via D1; a divergence that is *dangerous* is a **`die`** with a named escape.

### Boundary 3 — consumption: in-session (harness)

**Suggested shape, in the maintainer's own terms** — *keep the auto-update, make it explicit*:
1. **Record** the resolved harness version at session start (it is already resolved to install it — `config/entrypoint.sh:266`), alongside the launcher identity;
2. **Report** it: a `Claude Code` block in the in-session `cco whoami` branch — version, install dir, **and whether it differs from the version this session started with**. That comparison turns an FI-85-class investigation into a lookup;
3. **Detect and say so**, per the verbatim requirement: on a mid-session change, keep running the stale version and announce it. On a *prune of the running version*, that is row 14 and the requirement's *"forces the restart when divergence is dangerous"* clause;
4. **The stability option already exists in the tree and should be priced, not invented**: `--dev` forks the install dir via `CCO_CACHE_HOME` (`lib/paths.sh:773` + `:76-77`). A per-session or per-project install root is the same mechanism with a different key. ⚠ Cost: **N × ~215 MB per version** (measured: 2.1.260 = 214,228,392 bytes), and it takes a session out of the security-fix stream ADR-0039 deliberately opted into.

⚠ **Every option in boundary 3 is ADR-0039 territory.** Nothing here proposes disabling auto-update.

---

## § Open decisions — in gate-contract form

All five follow the pack's canonical gate contract (`review-implementation/references/checklist-core.md`). Evidence path for all: **this document**.

---

### GC-1 — Is a mixed CLI ↔ image combination ever legitimate, and what is the remedy shape?

| Element | Content |
|---|---|
| **What is suspended** | A10.2 wave 2's §6.2 specification, and any FI-87 fix to `bin/cco`'s dev-mode preamble |
| **Evidence under judgment** | this document, §Combination table rows 1-12 |
| **What unblocks it** | one option chosen below, plus the CT-list corrected/extended |

- **What changed** — `cco start` and `cco build` currently permit every CLI↔image pair with at most a `note`, and §6.2 is specified as a bare `warn`.
- **Why it's a new decision** — ADR-0060 D7 ruled `warn` before FI-86 and FI-87 existed; FI-87 states the classification question was never ruled; and the remedy shape (`block` · `--force` · prompt) has never been chosen.
- **Options**
  - **(A) Two-tier by audience.** End user (provenance `npm`/`brew`) ⇒ **`die` + `--force`** on a code-diverging image. Developer (provenance `clone`) ⇒ **`warn`**, which already gates interactively via ADR-0059 D1. *Pro*: matches the roadmap's own framing ("for an end user, probably none"); costs the developer nothing; `_cco_install_provenance` already exists and is already a user-visible field. *Con*: behaviour now depends on install provenance, a new coupling; the `unknown` provenance class (tarball installs, `/opt/cco`) must be assigned a side; a false `clone` positive silently downgrades the protection.
  - **(B) One rule for everyone: `warn` + gate, `--force`/`CCO_ASSUME_YES` to pass.** *Pro*: one policy, one message, no provenance coupling; reuses ADR-0059's shipped gate verbatim (`lib/utils.sh:121-156`) with zero new mechanism; CT1-CT6 all stay reachable by answering a prompt. *Con*: a non-interactive end-user start (`CCO_ASSUME_YES`, CI) passes silently — the exact case the roadmap says should be blocked; and it leaves `cco build` uncovered, since the gate is `start`-only.
  - **(C) Refuse on divergence at both verbs; `--force` is the only escape; no audience distinction.** *Pro*: the sandbox becomes a boundary rather than an announcement (FI-87's own first candidate); one flag documents every legitimate workflow explicitly; trivially testable. *Con*: CT1 (`CONTRIBUTING.md`-documented) becomes a `--force` workflow, which ADR-0060 D7 explicitly declined to do; and CT3 — the shape FI-85's closure needed — becomes friction on the exact activity this analysis exists to support.
- **Recommendation (labelled as a suggestion, not a decision)** — **(A)**, with `unknown` provenance treated as end-user (fail-safe), because it is the only option that honours *both* halves of the roadmap's framing: block the end user, keep the named developer workflows a keystroke away.
- **The exact question** — **Which of (A) two-tier by provenance, (B) one warn+gate rule for everyone, or (C) refuse-plus-`--force` at both verbs, governs CLI↔image divergence?**


✅ **RULED 2026-09-04: option (A)**, with `unknown` provenance treated as end-user (fail-safe). See *§ Direction gate*.

---

### GC-2 — Does `cco build` grow a decision point, and of what kind?

| Element | Content |
|---|---|
| **What is suspended** | FI-87's `cco build` half; any ADR-0060 amendment covering the production boundary |
| **Evidence under judgment** | this document, §Remedy boundary 1 |
| **What unblocks it** | one option chosen |

- **What changed** — `cco build` has no pause mechanism; the clone-without-`--dev` message is a `note` (`bin/cco:300`) on the verb that rewrites the tag every real session uses.
- **Why it's a new decision** — ADR-0059 scoped its gate to `start`/`new` (D7/D9) and never considered `build`; ADR-0060 D7 ruled the message's *level* but not the *verb's friction*.
- **Options**
  - **(A) Extend ADR-0059's gate to `cco build`** — arm the warn capture in `cmd_build` and call `_cco_warn_gate` before `docker build`; reclassify `bin/cco:300` from `note` to `warn`. *Pro*: no new mechanism (precedent: D9 extended the same gate to `cco new` by amendment); `CCO_ASSUME_YES` and `_cco_have_tty` semantics come for free; one taxonomy. *Con*: `bin/cco:300` fires on **every** invocation of a clone CLI, so promoting it to `warn` would gate every verb, not just `build` — the promotion must be verb-scoped, which reintroduces the "list is a lower bound" hazard ADR-0060 D7 deliberately avoided.
  - **(B) A build-local confirmation, independent of the gate** — a targeted prompt keyed on (provenance, target tag), leaving `bin/cco:300` a `note`. *Pro*: no coupling to the warn taxonomy, no risk of gating unrelated verbs; the message can name the exact tag being overwritten and its current build-ref. *Con*: a second interactive-prompt mechanism next to ADR-0059's, which D2's rationale argues against; needs its own TTY/`CCO_ASSUME_YES` contract, duplicating `lib/utils.sh:121-156`.
  - **(C) No prompt; make the act loud and reversible instead** — FI-86 proposal 1's announcement plus printing the tag's **current** build-ref before overwriting it, so the operator sees what is about to be replaced. *Pro*: cheapest; zero new refusal surface; measured to address FI-86's actual incident shape (the maintainer would have seen `0.6.0` as the source). *Con*: it is the `predict, never gate` class FI-86 itself names as the lesson worth more than the fix — a louder notice is still a notice.
- **Recommendation (suggestion)** — **(A)**, verb-scoped by *what the build is about to overwrite* rather than by a verb list: the condition is "this invocation writes tag T, and T is not the tag this CLI's environment owns", which is a property, not an enumeration.
- **The exact question** — **Does `cco build` gate via (A) ADR-0059's existing warn gate, (B) its own build-local confirmation, or (C) no gate plus a louder announcement?**


✅ **RULED 2026-09-04: option (A)**, scoped by the tag-ownership property rather than by a verb list. See *§ Direction gate*.

---

### GC-3 — What counts as a divergence worth reporting?

| Element | Content |
|---|---|
| **What is suspended** | §6.2's comparison logic, and every message text that depends on it |
| **Evidence under judgment** | this document, §Identity axis 2 (the measured 3-file docs-only diff) |
| **What unblocks it** | one option chosen |

- **What changed** — design §6.2 says *"compare the label with `_cco_build_ref "$REPO_ROOT"`; differ ⇒ warn"*. On this machine that predicate is **true right now** and the correct answer is **silence**.
- **Why it's a new decision** — §6.2's predicate was written before anyone measured a divergence; the roadmap's own ⭐ note raises the path-class refinement but does not rule it.
- **Options**
  - **(A) Ref equality** — label ≠ `_cco_build_ref` ⇒ report. *Pro*: one string compare, no git call at start, works when the checkout is unavailable or the ref is `unknown`. *Con*: measured false positive on the current machine; and it fires after **every** commit, which trains the operator to ignore it — the failure mode that makes gates worthless.
  - **(B) Path-class diff** — `git diff --name-only <build-ref>..HEAD`, report only when a path outside a declared docs/no-bake set is touched. *Pro*: eliminates the measured false positive; expresses the real question ("is the baked code stale?"); the classifier can reuse `.dockerignore`, which already declares what does **not** enter the build context. *Con*: needs the build-ref commit to be **present** in the local repo — it will not be after a rebase, a shallow clone, or on a machine that fetched a published image; needs a fallback for `unknown`/`detached`; and `.dockerignore` as the oracle is a list, hence a lower bound.
  - **(C) Content digest of the build context** — bake a hash of what actually entered the image and compare against a recomputation. *Pro*: exact; immune to rebases and to ref availability; answers the question directly rather than by proxy. *Con*: a new baked artefact and a host-side hashing step on every `cco start` over the whole context; and it is a strictly larger change than either alternative, for a gain over (B) that only appears in the rebase/shallow cases.
- **Recommendation (suggestion)** — **(B)**, with an explicit **`unknown`** outcome (not silence) whenever the build-ref commit is unreachable or the label is absent, so row 12 never reads as agreement.
- **The exact question** — **Is the staleness predicate (A) ref inequality, (B) a path-class diff with an explicit `unknown`, or (C) a build-context digest?**


✅ **RULED 2026-09-04: option (B)**, with the explicit `unknown` outcome. See *§ Direction gate*.

---

### GC-4 — Awareness vs stability for the harness (FI-88 proposal 3)

| Element | Content |
|---|---|
| **What is suspended** | any change to the Claude Code install topology; FI-88's proposals 1-3 |
| **Evidence under judgment** | this document, §Identity axis 3 and §Concurrent mutation windows |
| **What unblocks it** | one option chosen |

- **What changed** — a live session's interpreter can be replaced (measured twice) and its own version can be deleted (measured: 2.1.257).
- **Why it's a new decision** — ADR-0039 decided *to auto-update*; it never decided what a **concurrent** session is owed while that happens. The question is *awareness vs stability*, not *update vs no update*.
- **Options**
  - **(A) Awareness only.** Record the version at start; report it in `cco whoami`; announce a mid-session change; leave the shared install exactly as ADR-0039 built it. *Pro*: smallest change; zero storage cost; keeps every session in the security-fix stream; directly satisfies the requirement's *"says so explicitly and keeps working on the stale version"*. *Con*: does nothing about row 14 — a pruned running version stays a live hazard, and the requirement's *"forces the restart when divergence is dangerous"* clause goes unimplemented.
  - **(B) Awareness + a per-session pin.** As (A), plus the session resolves and holds its own version for its lifetime — the same `CCO_CACHE_HOME` re-pointing `--dev` already performs (`lib/paths.sh:773`). *Pro*: a session's interpreter provably cannot change or vanish; the mechanism is already written and shipped for the dev axis; it makes row 14 impossible rather than reportable. *Con*: ~215 MB per pinned version (measured); a long-lived session drifts out of the security-fix stream, which ADR-0039 lists as a real cost; and it needs a reaper, or it becomes the orphan class ADR-0060's consequences section warns about.
  - **(C) Awareness + a hard stop on the dangerous case.** As (A), plus: if the version the session started on is **gone** from `versions/`, the session says so and requires a restart. *Pro*: implements both halves of the verbatim requirement literally, with no storage cost and no unpinning; the dangerous case is measured and narrow. *Con*: it is a *runtime* refusal inside a live session, a surface cco does not have today; and detecting it requires an in-session watcher, since nothing re-reads `versions/` after start.
- **Recommendation (suggestion)** — **(A) now, (C) as the second step**, keeping (B) explicitly available for the long-session case via the mechanism that already exists. This ordering makes the invisible visible before deciding what to do about it — and (A) alone would already have collapsed FI-85's two-session investigation into a lookup.
- **The exact question** — **Does the harness policy become (A) awareness only, (B) awareness plus a per-session pinned install root, or (C) awareness plus a forced restart when the running version is pruned?**


✅ **RULED 2026-09-04: SPLIT.** The awareness half is **taken**; the orchestration half is **expanded** into `harness-update-orchestration.md`. See *§ Direction gate*.

---

### GC-5 — Where the launcher identity is recorded ⚠ *prerequisite, ruled independently of GC-1*

⚠ **This gate is FI-89's, not this analysis's.** It appears here only because every remedy above reads the field. Its outcome does not depend on, and must not pre-empt, GC-1.

| Element | Content |
|---|---|
| **What is suspended** | nothing in this analysis — but §6.2 cannot be *tested* until one option lands |
| **Evidence under judgment** | this document, §Identity axis 1 |
| **What unblocks it** | one channel chosen |

- **What changed** — a session cannot say which cco started it; the only available signal is an accidental, untested, decaying mount-list coincidence.
- **Why it's a new decision** — FI-89 proposals 1-2 name the *what*, never the *where*; and the measurement below changes the option space.
- **Options**
  - **(A) The session context / env, beside `CCO_CLAUDE_ENTRIES`.** *Pro*: readable by the session itself with no privilege; same emitter ADR-0043/0057 already write through. *Con*: adds host-path-shaped data to the container environment, which ADR-0059 D6 was careful to keep out (`_CCO_WARN_LOG`), and `REPO_ROOT` is a host path.
  - **(B) The running-registry marker.** 🔴 **Measured: the field already exists and is dead** — `lib/utils.sh:318` writes `version=${CCO_VERSION:-}` and **`CCO_VERSION` is assigned nowhere in the repository**. *Pro*: the write point exists (`lib/cmd-start.sh:2932`), it is host-side by construction, and it is already reaped; fixing a field that silently writes empty is a defect repair with independent value. *Con*: the marker is behind the ADR-0047 privilege boundary — measured: `ls /var/lib/cco-internal/state/cco/` → Permission denied — so the session reads it only through `cco __store`, and it is keyed per project, not per container.
  - **(C) A container label, beside `cco.project`.** *Pro*: `lib/cmd-start.sh:2001` already writes labels; readable via `docker inspect` from host **and** from inside (measured: the proxy allows inspect of this container); survives without any new file. *Con*: the docker channel is absent when `mount_socket: false` — the exact hole ADR-0045 exists to fill.
- **Recommendation (suggestion)** — **(B) as the record** (it repairs a measured dead field and is host-authoritative) **plus (C) as the in-session read path**, with (A) reserved for the version string alone, never `REPO_ROOT`.
- **The exact question** — **Is the launcher identity recorded in (A) the session context/env, (B) the running-registry marker, or (C) a container label — and is the in-session read path the same channel or a second one?**

---

## § Proposed ADRs

| ADR | Object | Home | Trigger |
|---|---|---|---|
| **ADR-0060 Amendment A7** | The CLI↔image divergence policy: D7's `warn` is replaced by GC-1's outcome, and the **production** boundary (`cco build`) is added — D7 covers only `start` today | `engineering/decisions/0060-developer-execution-mode.md` | GC-1 + GC-2 |
| **ADR-0059 Amendment** | The start-time gate's coverage extends to `cco build` (precedent: D9 extended it to `cco new` by amendment) | `cli/decisions/0059-…md` | GC-2 option (A) only |
| **New ADR — `environment/decisions/00XX-harness-execution-identity.md`** | The harness is a shared mutable resource: what a live session is owed while it changes. Explicitly an ADR-0039 **extension**, not a reversal | `environment/decisions/` | GC-4 |
| **New ADR or FI-89 note** | Where launcher identity is recorded and read | `environment/decisions/` or FI-89's own unit | GC-5 |

**Naming-namespace sequencing** — do not discover this late. A10's image axis, **B1** (`cco build` inside `cco update`) and **B2** (`cco attach` container naming) touch one namespace, and ADR-0060 D3's orthogonality sentence is written into `engineering/design/packaging-distribution.md` §4: dev mode forks the **repository name**, never the tag, so the reserved `:<package.version>` refinement applies unchanged to both repositories. ⇒ **the divergence policy must key on the repository axis and must not assume the tag carries a version**, because that axis is reserved and unlanded. B1 additionally means `cco update` will invoke `cco build`, so whatever GC-2 rules becomes a **non-interactive** path inside another verb — the `_cco_have_tty` / `CCO_ASSUME_YES` contract (`lib/utils.sh:121-156`) must be settled at the same time, not after.

---

## § Host verifications owed

None of these blocks the analysis. Each is a claim not measurable from inside a session, with its exact host command.

| # | Claim to settle | Exact host command | Why it matters |
|---|---|---|---|
| **H1** | Does a `FROM claude-orchestrator:latest` image **inherit** `cco.build-ref`? Measured here: `claude-orchestrator-ytdl:latest` has labels `null` — but its base on 2026-08-26 was the *unlabelled* image, so the datum is **ambiguous** and must not be read as evidence of non-inheritance | `printf 'FROM claude-orchestrator:latest\n' \| docker build -t cco-labeltest:probe -` then `docker image inspect cco-labeltest:probe --format '{{index .Config.Labels "cco.build-ref"}}'` | Decides row 10 and ADR-0060 D7's claim that §6.2 is *"the only cover for a project that pins `docker.image`"*. If the label is inherited, a derived image reports its **base's** ref — correct for cco code, misleading for the derivation |
| **H2** | After `cco build` moves the tag, is the previous image **deleted** or left **dangling**? | `docker image inspect <old-id>` ; `docker images -a --filter dangling=true` ; `docker info --format '{{.DriverStatus}}'` | Decides whether "roll back to the previous image" is a reachable remedy at all. In-session evidence (no dangling entries) matches FI-86's host report but cannot distinguish store backends |
| **H3** | How many sessions are live concurrently, and does the registry reflect them? Not readable in-session (measured: Permission denied) | `ls -la "$(cco path state)/cco/running/" ; cat "$(cco path state)"/cco/running/*` | Confirms the marker body's `version=` is empty on a real machine, and shows the true concurrency the policy must handle |
| **H4** | Two containers starting concurrently with **different** `CLAUDE_CODE_VERSION` requests: what happens to the one shared marker and the one shared launcher path? | terminal 1: `printf '2.1.259\n' > ~/.cco/claude-version && cco start <projA>` ; terminal 2 within the install window: `printf 'latest\n' > ~/.cco/claude-version && cco start <projB>` ; then `ls -la ~/.cache/cco/claude-install/bin/ ~/.cache/cco/claude-install/share/claude/versions/` | Row 16. `config/entrypoint.sh` `rm -rf`s the launcher before installing; the race is unobservable from inside a single session |
| **H5** | Who prunes `versions/`, and on what retention? | `ls -la --time-style=full-iso ~/.cache/cco/claude-install/share/claude/versions/` daily; `fs_usage`/`inotifywait` on that dir during an update | GC-4 option (C) needs to know whether the prune is Claude Code's own retention or something cco does |
| **H6** | Which cco is actually on the maintainer's `PATH` today, and what does the A11 host block report? | `cco whoami` (host) ; `which -a cco` ; `cco --version` | The launcher half of every combination in the table; the in-session channel cannot see it (`lib/cmd-whoami.sh:54`) |
| **H7** | Does a rebuild during a live session change anything that session observes? | with a session live: `cco build` on the host, then in-session `cat /opt/cco/BUILD` and `docker inspect <container> --format '{{.Image}}'` | Confirms the content-addressing claim end-to-end rather than by inference. Expected: unchanged — but the expectation is exactly what FI-85 taught this project not to record as measured |
| **H8** | Does `cco build` from a clone print anything a user would read as a gate? | `cd <clone> && ./bin/cco build 2>&1 \| head -5` | Confirms FI-87's transcript against current `develop` (`bin/cco:300` + `lib/cmd-build.sh:106`). Code-read here; not transcript-verified |

---

## § Relevant files

**Decisions and design**
- `../../engineering/decisions/0060-developer-execution-mode.md` — D1-D8 + A1-A6; **D7** is the decision this analysis amends; **A6**: dev mode cannot bootstrap a machine
- `../../engineering/design/dev-execution-mode.md` — §4 image identity, **§6.1/6.2/6.3** the fail-loud points, §6.2 is the unimplemented subject
- `../decisions/0039-native-claude-install.md` — D1-D5; the territory every harness remedy touches
- `../../cli/decisions/0059-message-classification-and-the-start-warning-gate.md` — D1/D2 (level taxonomy, `warn` gates), A2/D20, D7 (gate placement), D9, D11, D23
- `../decisions/0045-session-running-registry.md` — the registry and its ADR-0047 privilege reconciliation
- `../../engineering/design/packaging-distribution.md` §4 — the tag/repository orthogonality sentence B1 and B2 inherit
- `../../improvements.md` — FI-85 (closed), FI-86, FI-87, FI-88, FI-89
- `../../roadmap.md` — the SSOT entry this analysis discharges (*Before wave 2 — session execution identity & concurrency*)

**Code** (repo-relative)
- `bin/cco` — `:20-27` REPO_ROOT · `:44` IMAGE_NAME · `:141-302` the dev block · **`:300` the clone `note`** (FI-87's subject)
- `lib/cmd-build.sh` — `:25-37` `_cco_build_ref` · `:106` the mute announcement · `:117` the build-arg · **`:172` `docker build … "$REPO_ROOT"`** (FI-86's mechanism) · `:173` the mute success
- `lib/cmd-start.sh` — `:1576-1578` one-session-per-project · `:1590-1600` the dev image mapping · `:1999-2001` container name + `cco.project` label · `:2024-2026` the harness knob forward · `:2905-2917` the ADR-0059 gate · `:2931-2935` the registry lifecycle
- `lib/utils.sh` — `:121-156` `_cco_warn_gate` · `:279-345` the running registry · **`:318` the dead `CCO_VERSION` field** · `:388-397` `check_image`, the repo's only `docker image inspect`
- `lib/paths.sh` — `:76-77` `_cco_claude_install_dir` · `:98-100` the `claude-version` knob · `:580-589` `_cco_install_provenance` (A5's `-e` at `:587`) · **`:766-773` `_cco_apply_dev_sandbox`, which already forks CACHE and therefore the harness install**
- `lib/colors.sh` — `:47-48` `note` · `:58-59` `warn` · `:310` `die` · `:316` `refuse`
- `config/entrypoint.sh:259-320` — the install/re-pin block, including the `rm -rf "$CLAUDE_BIN"` that makes concurrent re-pins a race
- `Dockerfile:215`, `:232` — `/opt/cco/BUILD` and `LABEL cco.build-ref`
- `lib/cmd-whoami.sh` — `:54` the host-only branch · `:74-76` the CLI identity block · `:120-128` `image built from`

**Docs and tests** (repo-relative)
- `CONTRIBUTING.md:52-56` — **CT1, the named legitimate mixed workflow**
- `docs/users/reference/cli.md:160-171` (the build-ref oracle), `:2628-2630` (`docker.image` / `CCO_IMAGE_NAME`)
- `docs/users/environment/guides/custom-environment.md:227,247` — the `FROM claude-orchestrator:latest` guidance behind row 10 and H1
- `tests/test_dev_protection.sh:18`, `tests/test_dev_mode.sh:19` — §6.2 explicitly **not** asserted
- `tests/test_dev_mode.sh:610-667` — `CCO_IMAGE_NAME` explicit-wins (CT6's coverage)
- `tests/test_build.sh:220-248` — the label's Dockerfile-shape assertions

⚠ **Deliberately not read as a source of what to build**: `../../engineering/analysis/dev-execution-mode-decisions.md` — historical, useful only for *why* an alternative was rejected.

---

## § How to proceed

1. **Take the direction gate on GC-1, GC-2, GC-3, GC-4** (GC-5 belongs to FI-89 and can be ruled in parallel, in either order). GC-1 and GC-3 together determine every message this policy emits; GC-2 and GC-4 are separable and can be deferred one round without blocking §6.2.
2. **Land GC-5's record first, whatever GC-1 rules.** It is a prerequisite and independent: **§6.2 cannot be acceptance-tested while a session cannot say which CLI started it.** The cheapest first move is repairing `lib/utils.sh:318`'s dead `CCO_VERSION` field — a measured defect with value independent of every gate above.
3. **Then launch one design**, not three: *"Session execution identity — the same divergence policy at production, launch and consumption"*, covering FI-86 p2 + FI-87 + §6.2 + FI-88. Splitting them reproduces the failure FI-87 names — *"one subject, with a gap at each end"* — and would specify the same rule three times.
4. **Order relative to wave 2**: this design **replaces** §6.2's slot inside wave 2 rather than preceding it. The roadmap already ruled that §6.2 leads wave 2 and is *"no longer specifiable on its own"*; once the policy is decided, §6.2 is its `cco start` implementation and the remaining five wave-2 items are unaffected. **Do not re-sequence the other five.**
5. **Take FI-86 proposal 1 now, outside all of it** — one line at `lib/cmd-build.sh:106`, out of scope by ruling, and it is the announcement every option in GC-2 assumes exists.
6. **Ask the maintainer to correct and extend the CT list** (§Combination table, candidates CT1-CT6). The gate's object is the **contribution**, never a certification that six is all of them — a named list is a lower bound, and §5.2 proved it in a single session (6 named, 113 found, 2 invisible to the prescribed command because they reached the path through a resolver).
