# Harness update orchestration across concurrent sessions — analysis

**Domain**: `environment` · **Status**: **APPROVED** — direction gate ruled 2026-09-04 · **Date**: 2026-09-04
**Parent**: [session-execution-identity.md](session-execution-identity.md) — GC-4, expanded on the
maintainer's instruction. **GC-4 half A (awareness) is TAKEN and is not re-argued here.**
**Subject**: [FI-88](../../improvements.md)
**Territory**: [ADR-0039](../decisions/0039-native-claude-install.md) — every option below is an
**extension** of it. Nothing here proposes disabling auto-update.

## § The requirement that governs everything — verbatim

> *a system that stops working is wrong; a system that requires a restart, says so explicitly and
> keeps working on the stale version — or forces the restart when divergence is dangerous — is
> correct, if explicit and designed.*

Auto-propagating updates without a rebuild are a **real benefit**. The goal is to **keep them** and
simultaneously stop one session pulling the binary out from under another.

## § What this analysis found, in one paragraph

The mechanism was measured rather than inferred, and the measurement **overturns the premise the
question was asked on**. An update *adds* a version file and *repoints* a symlink; a running process
is bound to the **inode** and cannot be affected by either. The evidence that a harness process
restarted mid-session — recorded twice, in FI-88 and in the parent analysis — is a **`ps lstart`
artifact**, and official documentation states the opposite explicitly: updates *"take effect the next
time you start Claude Code"* and are *"never mid-session"*. ⇒ **cco's current behaviour already is the
maintainer's middle position** (*"only at restart"*): live sessions ignore the update and inherit it
at their next start. It has simply never been named, announced, or tested. The real hazards are
three, and none of them is the update itself: the **prune** (which deletes files, not pointers), the
entrypoint's **`rm -rf` of the shared launcher**, and the **single shared re-pin marker**.
Correspondingly, the lever the maintainer described needs one of its three positions replaced,
because *"instant sync between instances"* is not achievable for an interactive TUI without killing
the session — which the verbatim requirement forbids.

---

## § Direction gate — ruled by the maintainer, 2026-09-04

Recorded as a dated addition; every option is left readable exactly as it was put.

| Gate | Ruling | What it means |
|---|---|---|
| **GC-4a** | **(B)** update immediately, **announce and offer the restart** | The shared tree moves at once; the session keeps its inode; when the installed version differs from the running one it says so and offers `exit` → `cco start`. ⚠ Classified **`note`** under ADR-0059 D2 — **never `warn`**, because D1 makes every `warn` gate the *launch*, and this divergence appears mid-session |
| **GC-4b** | **(A)** repair the destructive window, and stop there | Atomic rename (or `.update.lock`-style exclusion) instead of `rm -rf` at `config/entrypoint.sh:305-318`, and a marker keyed so two different requests cannot flip it. No new protocol; no host arbitration; no leases |
| **GC-4c** | **(B)** two positions, announcement always on, scope **project → session → global** | `follow` \| `pinned`, carried by the per-container env seam (`lib/cmd-start.sh:2019-2026`); `project.yml` holds the default, `cco start` overrides for one session, `~/.cco` is the machine floor. ⚠ `pinned` means *"does not initiate updates"*, **not** *"keeps version X"* — that distinction must be in the message text |
| **GC-4d** | **(B)** — **and it is now unconditional**: HV-4 passed | Hard-link the running version at session start. See below |

### 🔴 HV-4 is RESOLVED — measured 2026-09-04, in-container, on the live bind

The gate was taken *conditionally on HV-4*. **HV-4 passes**, so the condition is discharged and the
fallback to option (A) is not needed:

| Probe | Result |
|---|---|
| `stat -c %d` on `share/claude` and on `versions/2.1.260` | **`dev=45` for both** — one filesystem, so the probe is on the right mount |
| `ln <src> <dst>` inside `share/claude/` (temp files only; no real file touched) | **succeeded** |
| `stat -c 'nlink=%h ino=%i'` on both names | **`nlink=2`, identical inode** — a real hard link, not a copy |
| discrimination check — the same `ln` into a non-existent directory | **failed**, as it must. The oracle can fail, so its pass means something |

⚠ **What this measures and what it does not.** It measures **this machine's** bind — Docker Desktop /
virtiofs on macOS. A host filesystem that refuses `link(2)` would still need GC-4d option (A) as a
fallback, so the implementation must **check the link and degrade**, never assume it. And the link is
made **in-container**, by the entrypoint, which is exactly where this probe ran.

⇒ **the only confirmed hazard in this analysis is removable for zero extra bytes.**

### What is NOT ruled by any of the four

- **HV-1 remains the pivot and remains owed.** If a real mid-session re-exec is ever measured, GC-4b
  option (C) and alternative H2 return to the table and this document's recommendation must be
  **re-read, not applied**.
- **H1 was not put to a gate** because it is a **defect, not a policy** — the ~30 s machine-wide
  ENOENT window and the marker livelock. GC-4b (A) is exactly H1, so it is now ruled *in* as the
  content of that gate.
- **H7** (Claude Code's own `minimumVersion` floor) stays available as a **machine floor only**, never
  as a substitute for the session lever.

---

## § Block 1 — the mechanism, measured

### 1. How Claude Code's auto-update actually works, and who triggers it

**The `claude` process triggers it, itself.** Not the launcher, not cco, not the entrypoint. The
entrypoint's only involvement is the *first* install and the *re-pin*
(`config/entrypoint.sh:253-322`); after that it explicitly stands aside — `_log "Claude Code present
('$_installed_req'); auto-updater keeps it current"` (`config/entrypoint.sh:321`).

**Official documentation** (`.claude/llms/code-claude/llms-full.txt`, which takes precedence over
training data):

| Claim | Line |
|---|---|
| *"Native installations automatically update in the background."* | `:32754` |
| *"Claude Code checks for updates on startup and periodically while running. Updates download and install in the background, then **take effect the next time you start Claude Code**."* | `:32758-32760` |
| *"Auto-update downloads new versions in the background but **applies them on the next launch, never mid-session**, so you see this as an uncached first turn after restarting rather than a surprise during a session."* | `:28639` |
| The one in-place restart path is the **supervisor**: *"The supervisor watches the installed Claude Code binary on disk and restarts into the new version… An idle **pinned** session is also restarted in place."* | `:1215` |
| `DISABLE_AUTOUPDATER` stops the background check only; `claude update` / `claude install` still work. `DISABLE_UPDATES` blocks every path | `:32826`, `:4813` |
| A **version floor** exists as a first-class setting: `minimumVersion` constrains updates; managed-only `requiredMinimumVersion` / `requiredMaximumVersion` refuse to **start** outside a range | `:79-80`, `:31707`, `:31722-31723` |

⚠ **The supervisor path does not apply to cco.** Measured: the session is launched through
`tmux new-session` (`config/entrypoint.sh:334`), and `tmux list-panes -a` returns exactly one pane,
`claude:1.1 pid=98`. There is no daemon, no supervisor, no `--bg` session. ⇒ **the "restarts into the
new version" behaviour is not reachable from cco's launch shape.**

**Measured inside the binary** (`strings` on `versions/2.1.260`, a Bun single-file executable):

```
var Ge=300000;                                        // auto-update check throttle: 300 s
class xe{lastAutoUpdateCheckAt=0;updateRestoreFailure=null;mintedPreservedInodes=new Set}
var je=1e4; function Ysn(){return Math.max(0, je-process.uptime()*1000)}   // first check at 10 s uptime
function Vbe(){ … if(r-e.lastAutoUpdateCheckAt<Ge) return t("auto-update check throttled …"),!0 … }
```

⇒ **the check cadence is 5 minutes, first check deferred to 10 s of process uptime.** Also present as
string constants, and load-bearing for the concurrency question:

| String | What it establishes |
|---|---|
| `.update.lock`, `update-lock` | **the updater takes a lock file.** Corroborated by the changelog: *"Fixed false 'Another process is currently updating Claude' error when running `claude update` while another instance is already on the latest version"* (`:6945`) and *"Fixed `claude install --force` not bypassing stale lock files"* (`:6949`) |
| `mintedPreservedInodes` (a `Set`) | the updater tracks **inodes it must preserve** — i.e. Anthropic already models the "do not pull the file out from under a running process" problem |
| `tengu_max_version_config`, `external_force_downgrade` | a **remote-config ceiling and a forced downgrade** exist. An update is not necessarily monotonic |
| `below your minimumVersion setting (`, `above your organization's requiredMaximumVersion (`, `Skipping update to ` | the floor/ceiling are enforced in the updater, not only documented |

⚠ **These are internal symbols of a third-party binary, not a contract.** They are cited as evidence
that a mechanism *exists*, never as an interface to build against; anything cco depends on must come
from the documented surface above or from `claude doctor`.

**Measured via a discriminating oracle** — `claude doctor`, run twice to prove the check could fail:

```
$ claude doctor                          $ DISABLE_AUTOUPDATER=1 claude doctor
Running: native (2.1.260)                Running: native (2.1.260)
Path: …/versions/2.1.260                 Path: …/versions/2.1.260
Config install method: native            Config install method: native
Auto-updates: enabled                    Auto-updates: disabled (set by env: DISABLE_AUTOUPDATER)
Auto-update channel: latest              Auto-update channel: latest
Last update attempt: none recorded       Last update attempt: none recorded
```

⭐ **This is a ready-made, machine-readable, per-session update-state oracle that cco does not consult
anywhere** — and it reports the env-var override **by name**, which is exactly what an announcement
needs to say.

### 2. Does an update ADD or OVERWRITE? — three distinct verbs, on three distinct objects

The maintainer's hypothesis is **correct**, and the precise separation is the design's whole
foundation.

| Verb | Object | Measured |
|---|---|---|
| **ADDS** | `versions/<v>` — **one regular executable *file* per version**, not a directory | `2.1.258` 215,014,736 B (Sep 2 08:55) · `2.1.259` 216,194,384 B (Sep 2 22:58) · `2.1.260` 214,228,392 B (Sep 4 04:44) |
| **OVERWRITES** | `~/.local/bin/claude` — **a symlink**, repointed | `lrwxr-xr-x … claude -> …/versions/2.1.260`, mtime `Sep 4 04:44` |
| **DELETES** | the prune of an old version file | `versions/` dir mtime `2026-09-04 07:31:18.490`; `2.1.257` present 09-03, absent 09-04 |

⇒ **install is add-then-swap**, and **the prune is a separate event hours later** — it is *not* part
of the install transaction.

**Why this makes the running process safe, measured:**

```
/proc/98/exe               -> /home/claude/.local/share/claude/versions/2.1.260   (not "(deleted)")
stat -L /proc/98/exe        → dev=45 ino=262907 size=214228392
stat versions/2.1.260       → dev=45 ino=262907 size=214228392
head -3 /proc/98/maps       → 00200000-0177b000 r--p 00000000 00:2d 262907 …/versions/2.1.260
                              0178a000-0531d000 r-xp 0157a000 00:2d 262907 …/versions/2.1.260
```

The kernel resolved the symlink **at exec time** and holds the **inode**. ⇒ repointing
`~/.local/bin/claude` **cannot** affect a live process, by construction. *"Keeps working on the stale
version"* is already true and free; what is missing is only *"says so explicitly"*.

### 3. Who prunes, and with what retention?

**Claude Code prunes it, not cco.** Two independent lines of evidence:

- **Positive**: `cleanupOldVersions` is a symbol in the binary's own module graph.
- **By elimination**: the *complete* set of cco write sites on the install dir is three, and none of
  them enumerates or deletes inside `versions/` — `lib/cmd-start.sh:1782-1783` (`mkdir -p bin share`),
  `lib/cmd-start.sh:2241-2244` (the two bind mounts), `lib/cmd-build.sh:86-95` (`--no-cache` empties
  the **contents**, deliberately preserving the `bin/`/`share/` **nodes** — a macOS VirtioFS
  stale-share workaround, documented in place). A repo-wide grep for any other delete under
  `claude-install` returns nothing.

⚠ **Do not attribute the prune to `~/.claude/.last-cleanup`.** Measured: its value is
`2026-09-04T10:35:53.754Z`, which does **not** match the 07:31 prune; and in the binary's string
table it sits inside the **plugin** autoupdate neighbourhood. It is also **not** a bind mount
(§Block 2.9), so it is per-container and could not throttle a machine-shared prune anyway. The
correlation is a coincidence of the same class FI-85's third lesson names.

🔴 **The retention rule is NOT determinable from here.** Three versions survive today; `2.1.257` was
pruned. Whether the rule is *keep N* or *keep newer than T*, and whether it consults
`mintedPreservedInodes`, is **owed** → **HV-2**.

### 4. How does it propagate to an ALREADY-LIVE session? — 🔴 the parent measurement is an artifact

**RETRACTION, and it is this analysis's most important result.** The parent analysis records:

> *"the container started at **10:14:43** while the `claude` process (pid 98) started at **11:06:34**
> — the harness process restarted ~52 minutes into a live container, which is exactly FI-88's
> mechanism observed again, in a second independent instance."*

That figure came from `ps -o lstart`. **It is wrong — and the refutation needs no clock at all.**

**The clock-free oracle.** `starttime` (field 22 of `/proc/<pid>/stat`) is a tick count on a single
clock, so the *difference* between two processes is anchor-independent — it survives any skew in
`btime`, in `/proc/uptime`, or in the wall clock:

| pid | command | `starttime` (ticks) |
|---|---|---|
| 1 | `entrypoint.sh` | 17 138 476 |
| **98** | **`claude`** | **17 138 521** |

Δ = **45 ticks = 0.45 s** (`CLK_TCK` = 100). A re-exec 52 minutes into the session would show
Δ ≈ **311 000 ticks**. ⇒ **`claude` started 0.45 s after PID 1. No mid-session re-exec occurred.**

**Two independent corroborations of the absolute time**, and the artifact itself:

| Oracle | Value |
|---|---|
| `docker inspect <own container> --format '{{.State.StartedAt}}'` | `2026-09-04T10:14:43.052Z` |
| `/proc/1` directory mtime | `2026-09-04 10:14:43.101` — agrees to 50 ms |
| `/proc/98` directory mtime | `2026-09-04 10:14:43` — the same second |
| `ps -o lstart` for **both** pids | `11:06:33` / `11:06:34` — **+3110 s on both** |

A real re-exec cannot shift **every** PID by the same constant.

⚠ **The cause of the `ps` skew is NOT determined, and this analysis does not claim one.** The two
probes that would have explained it come back negative: `btime + /proc/uptime` equals wall-clock now
**exactly**, and `CLOCK_BOOTTIME − CLOCK_MONOTONIC` is `0.000 s` — so neither a wrong `btime` nor
unaccounted VM-suspend time accounts for it. What is established is narrower and sufficient:
**`ps lstart` is not a valid process-age oracle in this environment**, and *both* recorded
observations — FI-88's *"restart at 04:51"* and the parent's *"restart at 11:06:34"* — were read from
it.

⇒ **FI-88 property 2 ("mutable while sessions are live", i.e. the running binary changed under a live
container) is NOT established by any measurement this project holds.** It is not disproven either —
it was never measured. It is now **owed** → **HV-1**.

**The documented answer to the maintainer's exact question** — *"al riavvio del container, oppure al
prossimo prompt?"* — is **neither**:

> *"applies them on the next launch, **never mid-session**"* — `llms-full.txt:28639`

The propagation boundary is the **next `claude` process start**. Under cco there is exactly one
`claude` process per session, started by the entrypoint, so that boundary is:

**`exit` → `cco start`.** Not the next prompt. Not a container restart *per se* — a container restart
only matters because it re-execs the entrypoint, which re-execs `claude`.

⭐ **Therefore cco already implements the maintainer's middle position — *"solo al riavvio"* — by
construction. It has never been named, never announced, and no test asserts it.**

---

## § Block 2 — the cco architecture, which is what makes this different from a normal machine

### 5. One install dir, shared, rw, by every session

```
/home/claude/.local/bin           <-  <CACHE>/cco/claude-install/bin     rw, virtiofs   (measured)
/home/claude/.local/share/claude  <-  <CACHE>/cco/claude-install/share   rw, virtiofs   (measured)
```

`lib/paths.sh:76-78` defines it; `lib/cmd-start.sh:1782-1783` pre-creates it; `:2241-2244` mounts it.
Two sessions of the *same* project cannot coexist (`lib/cmd-start.sh:1576-1578`) ⇒ **n live sessions
= n distinct projects, one install dir.**

### 6. The pin lever is CONFIG — one per machine. And there are now **two** such levers, not one.

`_cco_claude_version_file` → `~/.cco/claude-version` (`lib/paths.sh:97-101`), forwarded to the
container **only when the file exists** (`lib/cmd-start.sh:2019-2026`). One value, machine-wide.
⇒ *"pin this one long session"* is inexpressible without freezing every session. This is parent row
15.

🔴 **New measurement that widens row 15.** `~/.claude/settings.json` is **also a shared bind mount**,
and its content already carries `"autoUpdatesChannel": "latest"`. ⇒ **every Claude-Code-native update
lever — `autoUpdatesChannel`, `minimumVersion`, `env.DISABLE_AUTOUPDATER` — is machine-global for the
same structural reason the cco knob is.** Two independent global levers; zero per-session expression
through either.

⭐ **But the environment is per-container by construction, and cco already writes it.**
`lib/cmd-start.sh:2019-2026` emits `CLAUDE_CODE_VERSION` per session; `:2028-2036` emits arbitrary
per-project env from `project.yml`. And `claude doctor` proves the env var wins over the shared
settings file, naming itself: `Auto-updates: disabled (set by env: DISABLE_AUTOUPDATER)`.
⇒ **a per-session harness update policy is expressible today, through a channel cco already owns,
with no new mechanism, no new file, and zero storage cost.** This is the alternative nobody had
named, and it exists because the mechanism was measured before the alternatives were enumerated.

### 7. The entrypoint's install/re-pin block is a shared-resource race

`config/entrypoint.sh:264-322`:

- the trigger is a **marker compare**, not `claude --version` (deliberate, ADR-0039 D4) —
  `CLAUDE_MARKER="/home/claude/.local/bin/.cco-claude-channel"` (`:265`), measured content `latest`,
  mtime Jul 26 12:08. **One file, in the shared `bin/` mount.**
- on any reinstall it first `rm -rf "$CLAUDE_BIN"` (`:305-307`) — **deleting the launcher symlink that
  every other live session shares** — and only then runs the network install (`:309-310`), which
  ADR-0039's own consequences section prices at **~30 s**.

Two consequences, both real, both host-only to reproduce (parent H4 / **HV-5**):

1. **A ~30 s window in which `~/.local/bin/claude` does not exist, machine-wide.** Live
   *conversations* survive it — measured, cco execs `claude` by PATH exactly once
   (`config/entrypoint.sh:334`) and thereafter `/proc/98/exe` is the version file — but any
   concurrent `cco start` and any process that resolves `claude` through `PATH` during the window
   fails.
2. **Two containers with different `CLAUDE_CODE_VERSION` requests flip one single-valued marker
   against each other.** Each start reads the other's value, sees "differs", and reinstalls —
   **forever**, on every start of both. This is parent row 16 and it is a livelock, not a one-shot
   race.

### 8. `--dev` already forks the install root — price it, do not invent it

`_cco_apply_dev_sandbox` re-points `CCO_CACHE_HOME` (`lib/paths.sh:766-773`) and
`_cco_claude_install_dir` hangs off `_cco_cache_dir` (`:76-78`). ⇒ **a dev session already gets its
own Claude Code install tree, in production, today.**

**Price, measured**: ~215 MB **per version per root** (`2.1.260` = 214,228,392 B; the tree currently
holds three ⇒ ~645 MB), plus a fresh root pays the ~30 s network install on first use, plus it loses
the dedupe that makes one shared tree cheap, plus it needs a reaper or it becomes the orphan class
ADR-0060's consequences warn about.

### 9. ⚠ The coordination constraint — measured, and it bounds the solution space

| Probe | Result |
|---|---|
| `ls /var/lib/cco-internal/state/cco/` | **Permission denied** (ADR-0047 boundary, as designed) |
| `docker ps --format '{{.Names}} {{.Image}}'` | **exactly one line** — this container only |
| `cco __store` | surface exists but is a *probe-by-name* channel, not an enumeration — ADR-0045's marker filenames are project names, the S1 confidential class |
| registry writers | **host-only** — `_cco_running_mark` / `_cco_running_unmark` (`lib/utils.sh:312-328`), called from `lib/cmd-start.sh:2932` / `:2935` |

⇒ **No live session can enumerate its peers.** Any cross-session coordination must go through the
**host**, through `cco __store`, **or** through a resource every container can already see.

⭐ **There is exactly one such resource, and it is the contended one itself.** The install dir is
rw-bind-mounted into every session — measured with `test -w`: writable at `~/.local/bin`,
`~/.local/share/claude`, **and** `~/.local/share/claude/versions`. A lease/heartbeat file there is
readable and writable by every live session **without crossing the ADR-0047 boundary and without host
cooperation**. Claude Code already uses precisely this trick in the same tree — `.update.lock`.
⚠ It stays inside the confidentiality boundary **only** if the key is the container id
(`/etc/hostname`, measured) and never `PROJECT_NAME`.

---

## § The flows

### F0 — the current state, with n live sessions

```mermaid
sequenceDiagram
    autonumber
    participant A as session A (live)
    participant SH as shared install dir
    participant B as session B (live)
    participant H as host / cco start
    participant C as session C (starts later)

    Note over A: exec'd versions/2.1.259 at start<br/>/proc/exe holds the INODE
    Note over B: exec'd versions/2.1.259 at start

    A->>A: internal check every 300 s
    A->>SH: download + write versions/2.1.260  (ADD)
    A->>SH: repoint bin/claude -> 2.1.260      (OVERWRITE)
    Note over A,B: NEITHER process is affected — both hold inode(2.1.259)
    Note over A,B: NEITHER says anything. Silence is the defect.

    SH-->>SH: cleanupOldVersions unlinks 2.1.257 (DELETE, hours later)
    Note over A,B: if either were RUNNING a pruned version:<br/>hazard, unmeasured on virtiofs (HV-3)

    H->>C: cco start
    C->>SH: entrypoint marker compare
    Note over C: marker unchanged -> no reinstall
    C->>SH: exec bin/claude -> 2.1.260
    Note over C: C runs a DIFFERENT harness than A and B.<br/>Nothing anywhere records or reports this.
```

### F1 — the entrypoint re-pin window (the outage that already exists)

```mermaid
sequenceDiagram
    autonumber
    participant A as session A (live)
    participant SH as shared bin/ + share/
    participant B as session B (starting, different version request)
    participant D as session D (cco start, same instant)

    Note over SH: marker .cco-claude-channel = "latest"
    B->>SH: read marker -> "latest" != requested "2.1.259"
    B->>SH: rm -rf bin/claude          (entrypoint.sh:305-307)
    rect rgba(255,0,0,0.10)
    Note over SH: ~30 s: bin/claude DOES NOT EXIST, machine-wide
    D->>SH: exec claude -> ENOENT — start fails
    Note over A: survives: holds inode, never re-execs
    end
    B->>SH: network install -> writes versions/2.1.259 + symlink
    B->>SH: marker := "2.1.259"
    Note over SH: next start of ANY session requesting "latest"<br/>sees "differs" and reinstalls again — livelock
```

### F2 — alternative H3, a per-session env policy (no new file, no new storage)

```mermaid
sequenceDiagram
    autonumber
    participant H as host cco start
    participant A as session A  policy=pinned
    participant B as session B  policy=follow
    participant SH as shared install dir

    H->>A: run with DISABLE_AUTOUPDATER=1 + recorded start version
    H->>B: run with auto-update enabled
    Note over A: claude doctor -> "disabled (set by env)"<br/>A can NEVER move the shared pointer
    B->>SH: ADD versions/N+1 ; repoint symlink
    Note over A: unaffected. whoami announces:<br/>"running 2.1.259; installed is 2.1.260; pinned for this session"
    Note over B: unaffected while live. Inherits N+1 at its next start.
```

### F3 — alternative H6, self-coordinating leases inside the shared tree

```mermaid
flowchart TB
    subgraph SHARED["shared install dir — rw in every container (measured writable)"]
      V["versions/&lt;v&gt; — add-only"]
      L["bin/claude — the one shared pointer"]
      LE["leases/&lt;container-id&gt;<br/>version + heartbeat<br/>NEW, key is container id, never project name"]
    end
    A["session A (live)"] -->|"writes its own lease at start<br/>refreshes on a timer"| LE
    B["session B (live)"] -->|"same"| LE
    C["session C (entrypoint, wants a re-pin)"] -->|"reads leases FIRST"| LE
    C --> DEC{"any live lease on a version<br/>it would delete?"}
    DEC -->|"no"| OK["proceed: rm -rf + install"]
    DEC -->|"yes"| REF["refuse the destructive re-pin;<br/>die with the named escape (--force)"]
    A -.->|"reads leases to answer<br/>'am I alone?' without the host"| LE
```

---

## § The alternatives

Every option below **keeps auto-update on**. Baseline for all costs: today's shared tree holds three
versions at ~215 MB each (~645 MB measured).

### H0 — baseline: exactly today, plus GC-4 half A (awareness), which is already taken

- **What changes**: record the version at start, report it in `cco whoami` against the start value,
  announce a mid-session change while keeping the stale version running.
- **Cost**: none beyond the awareness work already ruled.
- **Live session**: unaffected — and now *provably* unaffected (inode binding, §1.2).
- **Requirement**: satisfies *"says so explicitly and keeps working on the stale version"*.
- **Does NOT cover**: the prune hazard; the entrypoint `rm -rf` window; the marker livelock; and it
  gives the maintainer no lever at all.

### H1 — repair the entrypoint window and the marker (a defect fix, not a policy)

- **What changes**: (a) install into a temporary name and **rename** onto `bin/claude` instead of
  `rm -rf` then create — `rename(2)` is atomic and there is no window; or, if the installer insists on
  owning the path, take `.update.lock`-style exclusion around the whole block. (b) Make the marker
  **per-request-and-per-installed-version** rather than one shared single-valued string, so two
  different requests stop flipping it.
- **Cost**: small, contained in `config/entrypoint.sh:264-322`; one new test file's worth of
  coverage; no user-facing surface.
- **Live session**: strictly improved — the ~30 s machine-wide ENOENT window disappears.
- **Requirement**: this is the *"a system that stops working is wrong"* clause, literally. A
  concurrent `cco start` failing with ENOENT because an unrelated project re-pinned is a system that
  stopped working.
- **Does NOT cover**: anything about update policy. **It is orthogonal to every option below and
  should not be traded against them.**

### H2 — per-session pinned install root, via the existing `CCO_CACHE_HOME` seam

- **What changes**: key `_cco_claude_install_dir` on the session as well as the sandbox, reusing
  `lib/paths.sh:766-773` + `:76-78`. The parent's GC-4 option (B).
- **Cost**: **~215 MB per version per root**, measured; ~30 s network install per fresh root; loss of
  the shared-cache dedupe; needs a reaper.
- **Live session**: its interpreter provably cannot change *or vanish* — it makes parent row 14
  impossible rather than reportable.
- **Requirement**: satisfies it, but by removing the benefit the requirement says to keep — a pinned
  root leaves the security-fix stream ADR-0039 deliberately opted into.
- **Does NOT cover**: the shared-tree problems for every *unpinned* session; and it is now known to be
  **over-engineered for the stated problem**, because the inode measurement shows the live process was
  never at risk from the *update* — only from the *prune*.

### H3 — ⭐ per-session update policy through the environment (**the one the measurement revealed**)

- **What changes**: cco emits, per container, one of `DISABLE_AUTOUPDATER=1` / nothing / a
  `CLAUDE_CODE_VERSION` pin — through the emitter it already uses at `lib/cmd-start.sh:2019-2026`.
  Nothing new is invented: the variable is Claude Code's own documented contract
  (`llms-full.txt:32814-32826`), it is per-process by definition, and `claude doctor` reports it by
  name so the announcement writes itself.
- **Cost**: **zero storage.** A few lines in the compose emitter, one knob, one message. No new file,
  no new mount, no new lock, no reaper.
- **Live session**: a session with `DISABLE_AUTOUPDATER=1` **cannot move the shared pointer**, so it
  cannot pull the binary out from under anyone; and it still executes the current binary, so it is not
  frozen on stale code the way H2 freezes it — it simply stops being an *updater*.
- **Requirement**: fully compatible. Explicit, designed, announced; nothing stops working.
- **Does NOT cover**: the prune (a *pinned* session does not stop *another* session's Claude Code from
  pruning); and it cannot express *"this session must keep running version X specifically"* — only
  *"this session must not initiate updates"*. For the stronger guarantee, H2 remains the only answer.

### H4 — a configuration lever with named positions

The maintainer named three: *sync istantaneo fra istanze* · *solo al riavvio* · *mai, Claude è
pinnato*. **Measured, one of them is not achievable and one is already the default:**

| Named position | Verdict from the measurement |
|---|---|
| *instant sync between instances* | 🔴 **Not achievable** for an interactive TUI. The update *"applies on the next launch, never mid-session"* (`llms-full.txt:28639`), and the only documented in-place restart is the **supervisor** path cco does not use (`:1215`). Forcing it would mean killing a live session's process — which the verbatim requirement forbids outright |
| *only at restart* | ✅ **Already the shipped behaviour**, by construction (§1.4). Not a position to add — a default to **name, announce and test** |
| *never, Claude is pinned* | ✅ Achievable, two ways: cheap via H3 (`DISABLE_AUTOUPDATER`), strong via H2 (own install root) |

⇒ **the three-position lever, as named, degenerates to a two-position one.** The honest replacements:

| Position | Meaning | Mechanism |
|---|---|---|
| **`follow`** (default) | update the shared tree freely; live sessions keep their inode; each session inherits at its next start; **the change is announced** | today + awareness |
| **`announce-and-offer`** | as `follow`, plus: when the running version differs from the installed one, the session says so and **offers the restart** (`exit` → `cco start`). This is what *"instant sync"* actually wanted, reshaped to something the requirement permits | awareness + one ADR-0059-classified message |
| **`pinned`** | this session never initiates an update | H3 env, or H2 for the strong form |

- **Scope**: 🔴 **the lever must NOT be global-only.** Global-only is the exact gap of parent row 15,
  and both existing levers (`~/.cco/claude-version`, the shared `settings.json`) already are global.
  The lever's natural home is **per project** (`project.yml`, which already flows to per-container env
  via `lib/cmd-start.sh:2028-2036`) with a **per-session** CLI override on `cco start`, and the global
  CONFIG knob as the floor. That gives *"pin this one long session"* a spelling for the first time.

### H5 — a coordination model through the host running registry (ADR-0045)

- **What changes**: `cco start` reads `<state>/cco/running/` (host-side, where it already writes at
  `lib/cmd-start.sh:2932`) and refuses or defers a destructive re-pin while peers are live.
- **Cost**: moderate; host-side only; repairs the measured-dead `version=${CCO_VERSION:-}` field
  (`lib/utils.sh:318`) as a by-product, which GC-5 already wants.
- **Live session**: protected at the moment that matters — another project's `cco start` can no longer
  `rm -rf` the launcher under it.
- **Requirement**: good fit; the refusal is explicit and carries a named escape.
- **Does NOT cover**: anything a **running** Claude Code does. The registry is host-side and the
  auto-updater is in-container: `docker ps` in-session returns one line and the registry is
  `Permission denied` (both measured). The host cannot mediate an update it never observes.

### H6 — self-coordinating leases inside the shared install tree

- **What changes**: each session writes `share/claude/leases/<container-id>` at start (version +
  heartbeat) and refreshes it; the entrypoint reads leases before any destructive re-pin; the session
  reads them to answer *"am I alone?"*. Keyed by container id (`/etc/hostname`, measured), never by
  project name.
- **Cost**: a new protocol in a directory Claude Code also owns — the one genuinely new surface in
  this list. Needs a stale-lease reaper (Claude Code's own changelog shows this is where lock designs
  bite: *"`claude install --force` not bypassing stale lock files"*, `:6949`).
- **Live session**: the only option that lets **the session itself** know how many peers exist and on
  what versions, without host cooperation and without touching ADR-0047's boundary.
- **Requirement**: strong fit for *"forces the restart when divergence is dangerous"*, because the
  danger (prune of a version some peer is running) is only knowable from inside.
- **Does NOT cover**: Claude Code's own `cleanupOldVersions`, which will not consult a cco lease file.
  It can only make **cco's** destructive acts lease-aware.

### H7 — use Claude Code's own version-floor settings instead of inventing one

- **What changes**: cco writes `minimumVersion` (and, where a ceiling is wanted,
  `requiredMaximumVersion`) into the settings it already manages — `llms-full.txt:31707`, `:31722`,
  `:32797`.
- **Cost**: near zero. It is Anthropic's supported, documented contract, enforced inside the updater.
- **Live session**: constrains what the shared tree can become, so it protects peers rather than self.
- **Requirement**: compatible; it prevents the *downgrade* case the `external_force_downgrade` /
  `tengu_max_version_config` strings prove is real.
- **Does NOT cover**: 🔴 **it is global**, because `settings.json` is a single shared bind mount
  (measured §Block 2.6). It is a machine floor, not a session lever — useful **with** H3/H4, useless
  as a substitute.

### H8 — protect the prune, not the update

- **What changes**: the narrowest possible intervention aimed at the *only* hazard the measurement
  actually confirms. Either (a) hard-link the running version into a per-session holding path at
  start, so an unlink by any pruner cannot free the inode; or (b) detect at start that the version
  this session runs has been removed and apply parent GC-4 option (C)'s forced restart.
- **Cost**: (a) is one `link(2)` and costs **zero extra bytes** (a hard link shares the inode) —
  ⚠ *if* virtiofs supports it, which is **not measured** → **HV-4**. (b) needs an in-session watcher,
  a surface cco does not have.
- **Live session**: makes the one confirmed hazard structurally impossible, at ~0 cost, without
  unpinning anyone from the security stream.
- **Requirement**: the purest reading of it — nothing stops working, nothing is frozen, nothing is
  announced that need not be.
- **Does NOT cover**: the entrypoint window (H1) or any policy question.

---

## § Recommendation — labelled as a recommendation, not a decision

**Adopt, in this order: H1 + H0, then H3 scoped per H4's positions, then H8(a) if HV-4 permits. Do
not adopt H2 as the default. Keep H5/H6 explicitly deferred, and H7 as a machine floor only.**

The reasoning, and it follows from the measurement rather than from taste:

1. **H1 first, and unconditionally, because it is the only thing here that is a defect rather than a
   policy.** A concurrent `cco start` failing with ENOENT because an unrelated project re-pinned is
   *"a system that stops working"* — the requirement's first clause, violated today. It should not
   wait on any gate below, and it should not be traded against them.

2. **H0 is already ruled and is now cheaper than it looked.** The inode measurement means *"keeps
   working on the stale version"* is free and structural; only *"says so"* is missing.

3. **H3 over H2, because the measurement moved the target.** The parent recommended keeping H2
   available for long sessions on the strength of *"the running binary changed under a live
   container"* — which is now retracted as unmeasured (§1.4). What remains true is that a live session
   should not be an *unwilling updater of a shared resource*, and H3 buys exactly that for **zero
   bytes**, through Claude Code's own documented contract, on a channel cco already writes, with an
   oracle (`claude doctor`) that already reports it by name. H2 buys strictly more — immunity to the
   prune as well — for ~215 MB per version per root plus a reaper. **That is the wrong trade until
   HV-1 shows the mid-session swap is real.** Keep H2 named and reachable for the deliberate long-run
   case; do not make it the shape of the answer.

4. **H4's positions must be corrected before they are shipped.** *"Instant sync"* is not achievable
   without violating the requirement, and *"only at restart"* is already the default. Shipping the
   lever as three positions would ship one that cannot work and one that changes nothing. The honest
   set is `follow` / `announce-and-offer` / `pinned`, and the **scope must include per-project**, or
   the lever reproduces parent row 15 in a new file.

5. **H8(a) is the highest value-per-byte item on the list** — it removes the only confirmed hazard for
   the cost of one `link(2)` — but it rests entirely on HV-4. Sequence it after the host verification,
   never before.

6. **H5 and H6 are correct and premature.** Both are real answers to *"how do sessions know about each
   other"*, and both cost a new protocol. Neither is needed once H1 removes the destructive window
   that made cross-session knowledge urgent. Revisit if HV-1 comes back positive.

⚠ **What this recommendation deliberately does not do**: it does not add a refusal inside a live
session, and it does not make any session slower to receive a security fix by default. Both are
ADR-0039 territory and both would need their own gate.

---

## § Open decisions — in gate-contract form

Per the pack's canonical gate contract (`review-implementation/references/checklist-core.md`).
**Evidence path for all four: this document.**

### GC-4a — Does the first session that triggers an update apply it immediately, or ask for a restart? *(the cardinal question)*

| Element | Content |
|---|---|
| **What is suspended** | every message text and every lever position below — the maintainer named this as determining the rest |
| **Evidence under judgment** | this document, §Block 1.4 and §F0 |
| **What unblocks it** | one option chosen |

- **What changed** — the question was asked assuming cco could choose. **Measured: it largely
  cannot.** Claude Code downloads and installs into the shared tree *immediately and invisibly*, and
  applies to itself *only at the next process start* (`llms-full.txt:28639`, `:32760`). cco's only
  real choices are whether the session **initiates** updates at all, and what it **says**.
- **Why it's a new decision** — ADR-0039 decided *to auto-update*. It never decided what the
  triggering session owes its peers, nor whether a session may decline to be the updater.
- **Options**
  - **(A) Immediate and silent-to-peers, announced to self.** The shared tree moves at once; the
    triggering session keeps its inode and announces the divergence in `cco whoami` and at the moment
    of change; peers learn nothing until their own next start. *Pro*: it is exactly today's behaviour
    plus the awareness already ruled — no new mechanism, no regression risk, full ADR-0039 fidelity.
    *Con*: a peer that starts 30 s later silently gets a different harness, and nothing anywhere
    records the pair — the FI-85 investigation shape survives intact for the *cross-session* case.
  - **(B) Immediate, plus announce-and-offer-restart to self.** As (A), and when the installed version
    differs from the running one the session says so and offers `exit` → `cco start`. *Pro*: this is
    what *"instant sync"* actually wanted, reshaped into something the verbatim requirement permits —
    explicit, designed, nothing killed; classifiable under ADR-0059 D2 as a **`note`** (an accepted
    divergence, nothing is wrong) and therefore non-gating by D1. *Con*: a new in-session message
    surface; and if it is ever spelled `warn`, D1 makes it gate the *launch*, which is the wrong
    place — the divergence appears mid-session, not at start.
  - **(C) The session declines to be the updater unless told otherwise.** Ship
    `DISABLE_AUTOUPDATER=1` per container by default and advance the shared tree explicitly (a
    designated verb, or `cco start` on the host). *Pro*: no session ever moves a shared resource as a
    side effect; the update becomes an act with an owner and a time. *Con*: it inverts ADR-0039's
    default and puts every user behind security fixes until they run something — a real cost
    ADR-0039 weighed and rejected, and this analysis has no mandate to re-weigh it.
- **Recommendation (suggestion)** — **(B)**. It keeps ADR-0039 intact, it is the only option that
  turns *"instant sync"* into something achievable, and it costs one correctly-classified message.
- **The exact question** — **Does the triggering session (A) update immediately and announce only to
  itself, (B) update immediately and announce-plus-offer-restart, or (C) decline to update by default
  and leave advancement to an explicit act?**

✅ **RULED 2026-09-04 — option (B)**: update immediately, announce and **offer** the restart; classified `note`, never `warn`. See *§ Direction gate*.

### GC-4b — What are the live peers owed, and when is it safe to move them?

| Element | Content |
|---|---|
| **What is suspended** | H5, H6, H8, and the entrypoint's destructive-re-pin behaviour |
| **Evidence under judgment** | this document, §Block 1.2, §Block 2.7, §Block 2.9, §F1 |
| **What unblocks it** | one option chosen |

- **What changed** — measured: peers **cannot** be moved while live (inode binding), and **cannot** be
  enumerated by any session (`docker ps` → 1 line; registry → Permission denied). So *"follow or
  ignore"* is not open: **they ignore, necessarily.** What *is* open is what protects them from the
  two destructive acts — the prune and the entrypoint's `rm -rf`.
- **Why it's a new decision** — ADR-0045 built peer-awareness for `cco list`, never for resource
  arbitration; ADR-0039 never considered a second container starting during an install.
- **Options**
  - **(A) Fix the destructive window and stop there (H1).** Atomic rename or a lock around
    `config/entrypoint.sh:305-318`; marker keyed so two requests cannot flip it. *Pro*: removes the
    only measured way one session breaks another; small, testable, no new surface, no protocol.
    *Con*: leaves Claude Code's own prune unguarded — a peer running a pruned version is still
    exposed, and cco would have no way to know.
  - **(B) (A) plus host-side arbitration via the running registry (H5).** `cco start` consults
    `<state>/cco/running/` before permitting a destructive re-pin. *Pro*: reuses ADR-0045's shipped
    mechanism and repairs the dead `version=` field (`lib/utils.sh:318`) that GC-5 wants anyway; the
    host is the only place that sees all containers. *Con*: the host observes `cco start`, not the
    in-container auto-updater — it can arbitrate cco's destruction but is structurally blind to
    Claude Code's.
  - **(C) (A) plus in-tree leases (H6).** Sessions publish container-id-keyed leases into the shared
    install dir; destructive acts read them first. *Pro*: the only option where a **session** can
    answer *"who else is on my version?"*, which is the question the prune hazard actually poses;
    stays inside ADR-0047's boundary if keyed by container id, never project name; Claude Code
    already uses the same tree for `.update.lock`. *Con*: a genuinely new protocol in a directory cco
    does not own, plus a stale-lease reaper — and Claude Code's pruner will never consult it.
- **Recommendation (suggestion)** — **(A) now**, with (C) held for the case HV-1 or HV-3 comes back
  positive. (B) should be taken **only** as a by-product of GC-5's registry work, never for its own
  sake, because its blind spot is the very actor in question.
- **The exact question** — **Is peer protection (A) the entrypoint fix alone, (B) the entrypoint fix
  plus host-registry arbitration, or (C) the entrypoint fix plus in-tree session leases?**

✅ **RULED 2026-09-04 — option (A)**: repair the destructive window and stop there. This is alternative **H1**. See *§ Direction gate*.

### GC-4c — Does a configuration lever exist, with which positions, at which scope?

| Element | Content |
|---|---|
| **What is suspended** | H3, H4, H7, and any new knob in `project.yml` or `~/.cco` |
| **Evidence under judgment** | this document, §Block 2.6 and §H4 |
| **What unblocks it** | one option chosen, **and** the scope named |

- **What changed** — measured: the two levers that exist (`~/.cco/claude-version`; the shared
  `settings.json`) are **both machine-global**, while the environment cco already writes per container
  is not. And one of the maintainer's three named positions is not achievable.
- **Why it's a new decision** — ADR-0039 D3 chose a *global CONFIG* knob deliberately, for a
  *version* preference. A *concurrency policy* is a different object with a different natural scope,
  and no ADR has ruled it.
- **Options**
  - **(A) No new lever; the policy is fixed and announced.** Ship GC-4a's answer as the single
    behaviour for everyone. *Pro*: nothing to configure, nothing to document, nothing to test across a
    matrix; the smallest surface consistent with the requirement. *Con*: leaves *"pin this one long
    session"* inexpressible — parent row 15 stays open, and it is the concrete need the maintainer
    raised.
  - **(B) A two-value lever (`follow` | `pinned`) implemented as env (H3), scoped project → session
    → global.** `project.yml` carries the default (it already flows to per-container env,
    `lib/cmd-start.sh:2028-2036`); a `cco start` flag overrides for one session; `~/.cco` supplies the
    machine floor. *Pro*: **zero storage**; Claude Code's own documented contract; `claude doctor`
    already reports the resolved state by name, so the announcement is free and verifiable; and it is
    the first spelling of a per-session harness policy. *Con*: `pinned` here means *"does not
    initiate updates"*, **not** *"keeps version X"* — a subtlety that must be in the message text or
    it will be misread; the strong form still needs H2.
  - **(C) A three-value lever (`follow` | `announce-and-offer` | `pinned`) at the same scope.** As (B)
    plus GC-4a option (B)'s message as a selectable position. *Pro*: matches the maintainer's stated
    intent most closely once *"instant sync"* is corrected; lets a noisy default stay quiet for users
    who do not want it. *Con*: three positions × three scopes is a nine-cell precedence matrix to
    document and test, for a middle position that is arguably just *"be polite"* and could simply be
    the default.
- **Recommendation (suggestion)** — **(B)**, with GC-4a option (B)'s announcement made
  **unconditional** rather than a third position. Two positions and one always-on message is a smaller
  object than three positions, and it puts the explicitness the requirement demands outside the user's
  reach — where a requirement of this kind belongs.
- **The exact question** — **Is the lever (A) none, (B) two positions (`follow`/`pinned`) with the
  announcement always on, or (C) three positions including `announce-and-offer` — and is its scope
  project→session→global, or global only as today?**

✅ **RULED 2026-09-04 — option (B)**: two positions (`follow`/`pinned`), announcement unconditional, scope **project → session → global**. See *§ Direction gate*.

### GC-4d — What is a session owed when the version it is *running* is pruned?

| Element | Content |
|---|---|
| **What is suspended** | H8; parent row 14; the *"forces the restart when divergence is dangerous"* clause |
| **Evidence under judgment** | this document, §Block 1.2, §Block 1.3; HV-3, HV-4 |
| **What unblocks it** | one option chosen — **and it may be taken conditionally on HV-4** |

- **What changed** — this is now the **only** confirmed hazard. The update is safe (inode binding);
  the prune is not, and it is performed by Claude Code, on a shared tree, on a schedule cco does not
  control and cannot observe.
- **Why it's a new decision** — parent GC-4 option (C) named the forced restart but was ruled inside a
  split that took only the awareness half. Nothing has decided it.
- **Options**
  - **(A) Detect and announce; require the restart.** At start, and on a mid-session check, compare
    the running version against `versions/`; if absent, say so and require `exit` → `cco start`.
    *Pro*: implements the requirement's second clause literally; no storage; the dangerous case is
    narrow and measured. *Con*: a **runtime refusal inside a live session** — a surface cco does not
    have today, and one that must not be confused with ADR-0059's *start-time* gate.
  - **(B) Make it impossible: hard-link the running version at session start (H8a).** One `link(2)`
    into a per-session path; an unlink by any pruner cannot free the inode. *Pro*: **zero extra
    bytes** (a hard link shares the inode), no new message, no refusal, no watcher — the hazard simply
    ceases to exist. *Con*: **conditional on HV-4** (hard-link support across the virtiofs bind);
    leaves an orphan link if the session dies uncleanly, so it needs the same reaper class H2 needs,
    though at ~0 cost.
  - **(C) Accept it and report it only.** Record the prune in `cco whoami`; take no action. *Pro*:
    nothing new at all; consistent with H0. *Con*: it is the one place the verbatim requirement asks
    for force rather than words, and answering with words is a decision to leave the clause
    unimplemented.
- **Recommendation (suggestion)** — **(B) if HV-4 passes, (A) if it does not.** (B) removes the hazard
  for essentially nothing; (A) is the correct fallback and is the parent's own option (C). (C) is
  named for completeness and is not recommended.
- **The exact question** — **When the running version is pruned, does the session (A) refuse and
  require a restart, (B) prevent the case by hard-linking its version at start, or (C) report it and
  continue?**









✅ **RULED 2026-09-04 — option (B)**, and **unconditional**: HV-4 passed (measured in-container — `nlink=2`, identical inode, discrimination check failed as it must). Hard-link the running version at session start; keep option (A) as the degrade path for a filesystem that refuses `link(2)`. See *§ Direction gate*.

---

## § Proposed ADRs

| ADR | Object | Home | Trigger |
|---|---|---|---|
| **New — `environment/decisions/00XX-harness-update-orchestration.md`** | What a **concurrent** session is owed while the shared harness changes: the propagation boundary (next `claude` process start), the per-session policy lever and its scope, and the prune guarantee. **Explicitly an extension of [ADR-0039](../decisions/0039-native-claude-install.md), never a reversal** — ADR-0039 decided *to auto-update* and nothing here disables it | `environment/decisions/` | GC-4a + GC-4c + GC-4d |
| **ADR-0039 Amendment** | D4's marker is single-valued and shared; the install block's `rm -rf` of the shared launcher is a machine-wide outage window. Both are defects **of the ADR as written**, so the amendment belongs on it rather than on a new ADR | `environment/decisions/0039-native-claude-install.md` | GC-4b option (A) |
| **ADR-0045 Amendment** *(only if GC-4b = B)* | The registry becomes an arbitration input to `cco start`, not only a reporting cache; the dead `version=` field (`lib/utils.sh:318`) is filled | `environment/decisions/0045-session-running-registry.md` | GC-4b option (B), jointly with GC-5 |
| **ADR-0059 application, not amendment** | Every message proposed here is classified under D2 **before** it is written: the mid-session divergence announcement is a **`note`** (an accepted divergence; nothing is wrong) and must **not** be a `warn`, because D1 makes every `warn` gate the *launch* — the wrong place for a condition that appears mid-session | `cli/decisions/0059-…md` | GC-4a option (B) |

⚠ **The corollary of ADR-0059 D2 must be quoted in the design that lands this**: *"if a message must
not stop the launch, it must not be a `warn`."*

---

## § Corrections owed to existing documents

These are consequences of §Block 1.4 and should not be left for a later reader to rediscover.

| Document | What must change |
|---|---|
| [session-execution-identity.md](session-execution-identity.md), §Identity axis 3 | *"the harness process restarted ~52 minutes into a live container"* → **retracted**; `ps lstart` is skewed by a constant +3110 s on this host |
| [session-execution-identity.md](session-execution-identity.md), §Concurrent mutation windows | the `Claude Code install dir` row's *"Propagation to a live session: **immediate**"* → **not immediate**; the boundary is the next `claude` process start. The `sequenceDiagram`'s *"harness process re-execs 11:06:34"* note goes with it |
| [session-execution-identity.md](session-execution-identity.md), combination table row 13 | *"binary swapped mid-session (N → N+1)"* is not a measured state; it is documented as impossible for the TUI. The row that survives is **row 14** (the prune) |
| [improvements.md](../../improvements.md) FI-88, "Measured" property 2 | *"a container that had been running since the previous day at 15:23 had its `claude` process restart at 04:51"* → same oracle, same artifact class |

⭐ **The lesson worth recording**, in the file's own idiom: *the previous lessons of this class were
about generalising from too little evidence. This one is different — the evidence was ample and the
**instrument** was wrong. `ps lstart` looks like a direct reading of process age; it is an arithmetic
reconstruction (`btime + starttime/HZ`), and on this host it is off by a constant +3110 s whose cause
is still unknown. The oracle that discriminates needs no clock at all: the* **difference** *between
two processes' `starttime` tick counts — anchor-free, and here it reads 45 ticks where a re-exec
would read 311 000.*

---

## § Host verifications owed

None blocks this analysis. Each is a claim not measurable from inside a session.

| # | Claim to settle | Exact host command | Why it matters |
|---|---|---|---|
| **HV-1** | Does a `claude` process **ever** re-exec inside a live cco container? The two recorded observations are artifacts (§1.4) and the docs say it does not happen | with a session live, on the host, **before and after an update lands**: `docker exec <cc> awk '{print $22}' /proc/1/stat /proc/$(docker exec <cc> pgrep -x claude)/stat` — compare the **tick delta**, never `ps lstart` | Decides whether GC-4b needs (C) at all, and whether H2 has any justification. **Everything downstream of "the binary changes under a live session" rests on this** |
| **HV-2** | What is `cleanupOldVersions`' retention rule — *keep N* or *keep newer than T*? Does it consult `mintedPreservedInodes`? | `ls -la --time-style=full-iso <cache>/cco/claude-install/share/claude/versions/` daily across ≥4 updates; `fs_usage` (macOS) on that dir during one | Sizes GC-4d. If retention is ≥ the number of concurrent sessions in practice, the hazard is theoretical |
| **HV-3** | On **virtiofs**, does a host-side `unlink` of a file a guest process has `mmap`ed for execution cause `SIGBUS` on a later demand page? | on the host: `cp` a large binary into the shared dir, exec it in a container, `rm` it host-side, then force a cold page fault in the guest | Decides whether the prune is a *real* crash or only an identity nuisance. Claude Code is ~215 MB and demand-paged for its whole life |
| ✅ **HV-4** — **RESOLVED 2026-09-04, it passes.** `dev=45` on both, `ln` succeeded, `nlink=2`, identical inode; the discrimination check failed as it must. ⚠ measures *this* mount — the implementation must still check and degrade | ~~Does `link(2)` succeed across the virtiofs bind, inside `share/claude/`?~~ | `docker exec <cc> ln <share>/claude/versions/2.1.260 <share>/claude/.held-by-test && ls -l` (then remove) | **GC-4d option (B) depends entirely on this.** If hard links work, the prune hazard is removable for zero bytes |
| **HV-5** | Two containers starting concurrently with **different** `CLAUDE_CODE_VERSION`: what happens to the one marker and the one launcher path? *(= parent H4, restated with the marker livelock now named)* | terminal 1: `printf '2.1.259\n' > ~/.cco/claude-version && cco start <projA>` ; terminal 2 within the ~30 s install window: `printf 'latest\n' > ~/.cco/claude-version && cco start <projB>` ; then inspect `bin/` and `versions/`, and start **both again** | Confirms §Block 2.7's two claims: the ENOENT window, and that the marker then flips on **every** subsequent start of both |
| **HV-6** | Does `~/.claude.json` (a **shared** host file, measured mount) carry auto-update bookkeeping — e.g. what backs `claude doctor`'s *"Last update attempt"*? | `jq 'keys' <state>/cco/claude.json` ; `jq '.' <state>/cco/claude.json \| grep -i update` | In-session read is **denied by the permission layer** (measured). If update state is shared, sessions already share update bookkeeping and one session's failed update is reported to all |
| **HV-7** | Does the entrypoint's install fetch honour an existing `.update.lock`, or does it race Claude Code's own updater? | during a `cco start` first-install, on the host: `ls -la <cache>/cco/claude-install/share/claude/` watching for `.update.lock` | Decides whether GC-4b option (A) can reuse Claude Code's lock or must add its own |

---

## § Relevant files

Paths are **repo-relative**; document links are relative to this file's home,
`docs/maintainers/environment/analysis/`.

| Path | Role |
|---|---|
| `config/entrypoint.sh:253-322` | The install / re-pin block. `:264-265` the shared launcher + marker paths; `:305-307` the `rm -rf` of the shared launcher; `:309-310` the network install; `:321` the explicit hand-off to the auto-updater |
| `config/entrypoint.sh:334` | The **only** place cco execs `claude` — via tmux, one process per session, no supervisor |
| `lib/paths.sh:69-78` | `_cco_claude_install_dir` → `$(_cco_cache_dir)/claude-install` — the shared root |
| `lib/paths.sh:93-101` | `_cco_claude_version_file` → `~/.cco/claude-version` — the machine-global pin knob |
| `lib/paths.sh:766-773` | `_cco_apply_dev_sandbox` re-points `CCO_CACHE_HOME` — **the existing, shipped seam that forks the install root** |
| `lib/cmd-start.sh:1576-1578` | One live session per project ⇒ n sessions = n projects |
| `lib/cmd-start.sh:1782-1783` | Pre-creates `bin/` and `share/` host-side |
| `lib/cmd-start.sh:2019-2026` | Forwards `CLAUDE_CODE_VERSION` per container, only when the knob file exists — **the per-session env seam H3 uses** |
| `lib/cmd-start.sh:2028-2036` | Per-project extra env from `project.yml` — the natural home for a project-scoped policy |
| `lib/cmd-start.sh:2241-2244` | The two `rw` bind mounts of the shared install dir |
| `lib/cmd-start.sh:2905-2917` | ADR-0059's warn gate, armed for `start` only |
| `lib/cmd-start.sh:2932`, `:2935` | The running-registry mark / unmark — host-side, the only place that sees all sessions |
| `lib/cmd-build.sh:86-95` | `--no-cache` empties the install dir's **contents**, preserving the `bin/`/`share/` nodes (VirtioFS stale-share workaround) |
| `lib/utils.sh:312-328` | `_cco_running_mark` / `_cco_running_unmark`; `:318` writes the measured-dead `version=${CCO_VERSION:-}` |
| `lib/utils.sh:257-299` | `_cco_session_running` / `_cco_running_dir` and the ADR-0047 confidentiality rationale |
| `lib/cmd-whoami.sh:110-128` | The in-session identity block — reports `image built from:` and **nothing about the harness** |
| `Dockerfile:84-89` | `ARG`/`ENV CLAUDE_CODE_VERSION` — the baked default the entrypoint forwards |
| [`../decisions/0039-native-claude-install.md`](../decisions/0039-native-claude-install.md) | D1 (install home = CACHE, rw bind), D2 (auto-updater left enabled), D3 (global CONFIG knob), D4 (the marker), D5 (`--no-cache` reset). **The territory every option here extends** |
| [`../decisions/0045-session-running-registry.md`](../decisions/0045-session-running-registry.md) | Who knows which sessions are live; the ADR-0047 reconciliation that puts it out of a session's reach |
| [`../decisions/0055-claude-runtime-state-and-mountpoint-ancestry.md`](../decisions/0055-claude-runtime-state-and-mountpoint-ancestry.md) | Which parts of `~/.claude` are Claude Code's own runtime state |
| [`../../cli/decisions/0059-message-classification-and-the-start-warning-gate.md`](../../cli/decisions/0059-message-classification-and-the-start-warning-gate.md) | D1 (every `warn` gates the launch), D2 (the four levels) — the taxonomy every message here is classified under |
| [`session-execution-identity.md`](session-execution-identity.md) | The parent analysis. Rows 13-16, the mutation-window table, H1-H8 — **and the four corrections owed above** |
| [`../../improvements.md`](../../improvements.md) | FI-88, this analysis's direct subject |
| [`../design/design-docker.md`](../design/design-docker.md) | Where the native-install topology is described in the design |
| `.claude/llms/code-claude/llms-full.txt` | Official documentation. `:1215` supervisor · `:28639` *never mid-session* · `:31707` `minimumVersion` · `:31722-31723` required range · `:32752-32836` the canonical update section |

## § Open questions for the maintainer, beyond the four gates

1. **Is cco willing to depend on `claude doctor` as a machine-readable oracle?** It answers
   *"which version, from which path, is auto-update on, why not"* in one call, and cco parses no
   Claude Code output today. It is a stable-looking but unversioned text surface.
2. **Should `cco build --claude-version` and the runtime policy lever be the same knob or two?** They
   answer different questions (*which version is installed* vs *may this session install*) and
   conflating them is how the current single marker became a livelock.
3. **HV-1 is the pivot.** If it comes back positive — a real mid-session re-exec — GC-4b option (C)
   and H2 return to the table and this recommendation should be re-read, not applied.
