# Session execution identity — the same divergence policy at production, launch and consumption

> **Living design doc.** The *how* for the policy the two approved analyses ruled. Decisions and
> their rationale live in
> [`../analysis/session-execution-identity.md`](../analysis/session-execution-identity.md) and
> [`../analysis/harness-update-orchestration.md`](../analysis/harness-update-orchestration.md) and
> are **not** re-argued here.
> **Domain**: `environment` · **Date**: 2026-09-05 · **Status**: designed, not built.
> **Replaces**: [`../../engineering/design/dev-execution-mode.md`](../../engineering/design/dev-execution-mode.md) §6.2's slot inside A10.2 wave 2. §6.2 shrinks to a pointer at this document — one concept, one file. **The other five wave-2 items are not re-sequenced.**
> **In scope**: FI-86 proposal 2 · FI-87 (whole) · §6.2 · FI-88 · GC-5/FI-89.
> **Out of scope by ruling, but a PRECONDITION every rule below assumes**: FI-86 proposal 1 (§P0).

## § Criteria — ruled 2026-09-05, recorded because the gate is closed

**(C1) GC-5 is ABSORBED.** This design **rules GC-5** (where launcher identity is recorded) rather
than depending on FI-89 as an external prerequisite, and **FI-89 becomes implementation step 1**.
Rationale, verbatim from the parent analysis's *§ How to proceed*: *"§6.2 cannot be
acceptance-tested while a session cannot say which CLI started it."* The suggestion on the table —
(B) the running-registry marker as the record + (C) a container label as the in-session read path,
and never `REPO_ROOT` in the environment — was **weighed, not copied**; the ruling is in §ID.

**(C2) Acceptance criteria = POLICY + A PER-RULE DISCRIMINATION CONTRACT.** Every rule below names
the observation a test must make **and** what must fail when the guard is neutralised (§Discrimination
contract). This repo has paid for the lesson three times — *an unreachable guard is an unmeasured
guard* — and wave 1 already reached 40 mutations / 40 caught. The independent tester derives tests
from this document without re-deriving any predicate.

## § The requirement that governs everything — verbatim

> *a system that stops working is wrong; a system that requires a restart, says so explicitly and
> keeps working on the stale version — or forces the restart when divergence is dangerous — is
> correct, if explicit and designed.*

---

## 1. Requirements

**What this must do**

1. Answer, at every boundary, *which cco produced this image · which cco launched this session · which
   Claude Code is this session executing* — and say so where it is read, not only where it is stored.
2. Stop a **mistake** at the boundary that makes it (production), refuse a **dangerous** launch for
   the audience that cannot recover from it (an end user), and keep every **named** developer
   workflow one keystroke away (CT1–CT6).
3. Never report a divergence that is not one: a documentation-only delta owes no rebuild.
4. Never report agreement it cannot prove: a missing label, an unreachable commit, an unreadable
   channel must render **`unknown`** — never silence, never `ok`.
5. Leave ADR-0039's auto-update **on**, keep the stale binary working, announce the change, and make
   the one confirmed hazard (the prune) structurally impossible.
6. Repair, unconditionally, the two defects in the shared install that make one session break another.

**Constraints, all measured, none negotiable**

- A session **cannot enumerate its peers**: in-session `docker ps` returns one line and
  `ls /var/lib/cco-internal/state/cco/` is *Permission denied* (the ADR-0047 boundary, by design).
  Cross-session coordination goes through the host, through `cco __store`, or through the shared
  install dir itself.
- The **image is safe by construction** (content addressing) and the **harness is safe by inode**:
  *"keeps working on the stale version"* is already free. Only *"says so explicitly"* was missing.
- The propagation boundary for the harness is the **next `claude` process start** — under cco,
  `exit` → `cco start`. Not the next prompt, not a container restart *per se*.
- The image **tag** must not be assumed to carry a version: dev mode forks the **repository** name,
  never the tag (`packaging-distribution.md` §4 / ADR-0060 D3), and the `:<package.version>`
  refinement is reserved and unlanded (B1/B2). Every rule here keys on the **repository axis** and
  puts version identity in a **label**, never a tag.
- Every message is classified under ADR-0059 D2 **before** it is written, and the corollary is
  quoted where it bites: **"if a message must not stop the launch, it must not be a `warn`."**
- bash 3.2 on the host; no heredoc inside `$( )`; `_cco_have_tty` is the single interactivity test.

**Explicitly out of scope**

- FI-86 proposal 1 (the build announcement) — out **by ruling**, independent, one line. It is a
  **precondition** (§P0) because every GC-2 option assumes it exists.
- Disabling auto-update, a per-session pinned install **root** (harness-update-orchestration.md H2),
  host arbitration (H5), in-tree leases (H6), a machine version floor (H7 — available, never a
  substitute for the session lever). All named, all deferred, all reachable if
  harness-update-orchestration.md **HV-1** comes back positive (§9).
- Re-sequencing A10.2 wave 2's other five items.

---

## 2. What the mechanism already is — and why this design is smaller than expected

Stated here because it is the reason several expected components do not appear.

| Fact, measured | Consequence for this design |
|---|---|
| An update **ADDS** `versions/<v>` (one executable file per version) and **REPOINTS** the symlink `~/.local/bin/claude`. The **prune** is a separate event hours later | There is no "update transaction" to coordinate. There are three verbs on three objects, and only the third is dangerous |
| A live process holds the **inode** (`/proc/<pid>/exe` and `maps` both measured) | *"keeps working on the stale version"* is **already structural and free** |
| The propagation boundary is the next `claude` **process start**; under cco that is `exit` → `cco start` | ⭐ **cco already implements the maintainer's middle position — *"only at restart"*. It has never been named, announced, or tested.** This design names, announces and tests it; it does not build it |
| *"instant sync between instances"* is **not achievable** for an interactive TUI without killing the session — which the requirement forbids | The three-position lever degenerates to the two GC-4c ruled: `follow` \| `pinned` |
| `lib/utils.sh:318` writes `version=${CCO_VERSION:-}` and **`CCO_VERSION` is assigned nowhere in the repository** (one hit repo-wide: the consumer) | The slot GC-5 needs **exists and has always written empty**. Repairing it is a measured defect fix with value independent of every gate — hence step 1 |
| **Nothing anywhere compares the image label to the CLI**: the repo's only `docker image inspect` is an existence check (`lib/utils.sh:388-397`) | §6.2 is specified and unimplemented, and its tests say so (`tests/test_dev_protection.sh:18`, `tests/test_dev_mode.sh:19`) |
| `--dev` **already** forks the Claude Code install dir (`lib/paths.sh:773` re-points `CCO_CACHE_HOME`; `:76-78` hangs the install dir off it) | A per-session install root is **implemented and shipped** — to be **priced** (~215 MB per version per root; 2.1.260 = 214,228,392 B measured), not invented. It is **not** the recommended default |

**The three real hazards, none of which is the update itself**: (1) the **prune** (Claude Code's own
`cleanupOldVersions`) · (2) the entrypoint's **`rm -rf`** of the shared launcher — a ~30 s
**machine-wide** ENOENT window · (3) the **single shared re-pin marker**, which is a **livelock**,
not a one-shot race.

---

## 3. The spine — one identity producer, three consumers

Everything below reads from one place. A second producer is how `cco --version`, `cco whoami`'s host
block and `_cco_print_version` came to answer the same question three times.

```mermaid
flowchart TB
  subgraph PROD["one producer"]
    V["_cco_version()<br/>package.json .version at REPO_ROOT"]
    P["_cco_install_provenance()<br/>lib/paths.sh:580-589"]
    R["_cco_build_ref()<br/>lib/cmd-build.sh:25-37"]
  end
  subgraph ART["three artefacts it stamps"]
    L1["image LABEL cco.build-ref  (exists, A11)"]
    L2["image LABEL cco.version    (NEW — §ID-2)"]
    M["running-registry marker<br/>version= / provenance= / repo_root=<br/>(REPAIRS lib/utils.sh:318)"]
    E["container env<br/>CCO_LAUNCHER_VERSION / _PROVENANCE<br/>(never REPO_ROOT)"]
  end
  subgraph CONS["three consumers"]
    B["PRODUCTION — cco build gate (§PB)"]
    S["LAUNCH — cco start / cco new (§LS)"]
    W["CONSUMPTION — in-session whoami + statusline (§CS)"]
  end
  V --> L2 & M & E
  P --> M & E & B & S
  R --> L1 & B & S
  L1 --> S
  L2 --> S
  M --> W
  E --> W
```

### ID — launcher identity (GC-5, ruled here per C1)

**ID-1 — the record is the running-registry marker (option B).** `_cco_running_mark`
(`lib/utils.sh:312-321`, written from `lib/cmd-start.sh:2932`) writes
`version=` / `provenance=` / `repo_root=`, sourced from the single producer. This **repairs a
measured dead field** — value independent of every gate — and it is host-authoritative, already
reaped (`_cco_running_reconcile`), and behind the ADR-0047 boundary, so `repo_root` (a host path)
is safe there and is read in-session only through the elevated `cco __store`.

**ID-2 — the in-session read path is the per-container ENVIRONMENT, not a container label.**
`CCO_LAUNCHER_VERSION` and `CCO_LAUNCHER_PROVENANCE` are emitted by the compose emitter beside
`CCO_CLAUDE_ENTRIES` (`lib/cmd-start.sh:2019-2036`). **`REPO_ROOT` is never emitted** — that is
ADR-0059 D6's concern (host-path-shaped data in the container environment) and it is the one thing
the analysis's suggestion forbade.

> **Why the container label (option C) is declined, recorded so it is not re-litigated.** It is
> **redundant**: `docker inspect <container> --format '{{.Config.Env}}'` already exposes the env
> host-side, so the label adds a second surface for the same fact with no new answer. It also does
> not survive `mount_socket: false` — the exact hole ADR-0045 exists to fill — which the env does.
> **The one condition that brings it back**: a need to *filter* sessions by launcher identity
> (`docker ps --filter label=cco.launcher-version=…`), e.g. a future `cco list --stale-launcher`.
> A label is a query key; nothing here queries.

**ID-3 — the environment channel is DIAGNOSTIC-ONLY. No gate reads it.** An in-session agent can
`export CCO_LAUNCHER_VERSION=anything`; ADR-0047's own threat model already treats the container env
as agent-mutable (*"never argv/env, fail-closed"*). Every enforcement decision in §PB and §LS runs
**host-side, before the container exists**, reading `REPO_ROOT`, `_cco_install_provenance` and
`docker image inspect` directly. This is structurally true today and must stay a **lint**, not a
convention.

**ID-4 — the image gains `cco.version`, and this is what makes GC-1's end-user tier reachable at
all.** `ARG CCO_VERSION` + `LABEL cco.version` in the `Dockerfile`, immediately **after** the ARG
(the LABEL-before-ARG trap is already asserted at `tests/test_build.sh:220-248` — extend that test,
do not write a second one); passed by `lib/cmd-build.sh` as a build-arg from the single producer.

> ⭐ **Why this is necessary and not a widening.** An npm/brew install's `REPO_ROOT` **has no
> `.git`**, so `_cco_build_ref` returns `unknown` and GC-3's path-class diff is **structurally
> uncomputable for an end user**. Without a second field, GC-1(A)'s `die` tier could never fire —
> an unreachable guard, which C2 forbids. `cco.version` is a **coarse** oracle: it discriminates
> across releases and not within one (ADR-0060 M3 — npm 0.6.0 and clone 0.6.0 are the same string).
> That is exactly right for the end user, who only ever moves between releases, and useless for the
> developer, who moves between commits. ⇒ **two audiences, two oracles, each the one that
> discriminates for its audience.** GC-1(A)'s two-tier structure is therefore *mechanically*
> necessary, not merely a policy preference.
> ⚠ It is a **label, never a tag** — `packaging-distribution.md` §4's orthogonality sentence and
> B1/B2's reserved `:<package.version>` refinement are untouched.

---

## 4. Flows — the behaviour first

### F1 — production: the maintainer runs `cco build` from a clone (FI-87's transcript)

The maintainer is standing in `~/claude-orchestrator` and runs `./bin/cco build`. Today the build
announces the image name, prints the clone `note`, and **proceeds** — `cmd_build`
(`lib/cmd-build.sh:39-164`) never arms a capture and never calls `_cco_warn_gate`, so on the one
verb that rewrites the shared tag there is **no pause mechanism at all**. In FI-87's observed run the
prompt escalated only because of two unrelated config-hygiene warnings: *a gate that fires only when
something else is wrong is not a gate.*

After this design: cco prints what it is about to do — `Building 'claude-orchestrator:latest' from
develop@ff32d88 (/Users/…/claude-orchestrator)` (§P0) — then, because the tag being written is the
production tag while this CLI's environment is a clone that did not engage `--dev`, it emits a
**`warn`** naming the tag, the tree, and the ref the tag currently holds, and stops:
`Overwrite 'claude-orchestrator:latest' anyway? [S/a]`. Bare Enter builds. This is **CT1** —
`CONTRIBUTING.md:52-56`, endorsed by ADR-0060 D7 — so the remedy is a **confirmation, not a
refusal**: one keystroke, never a `--force` workflow, exactly as D7 declined to make it.

In the mirror case — FI-86's incident, the **npm** cco rebuilding the published tree while the
operator stands in a checkout — the tag *is* owned by the npm environment, so the ownership warn
stays silent; what fires is the **tree** warn (§PB-3): `$PWD` is inside a cco clone that is not
`$REPO_ROOT`. The predicate needs no new mechanism: `_cco_dev_find_clone "$PWD"` already exists for
`--dev` resolution. ⇒ **one gate, two clauses, and FI-87's *"one subject — which binary writes which
image — with a gap at each end"* is closed at both ends.**

### F2 — launch, developer: `cco start` on a machine whose image is eight commits behind

This is the machine the analysis was written on. `claude-orchestrator:latest` carries
`cco.build-ref: develop@930918c`; HEAD is `ff32d88`. A ref comparison says *diverged* and would be
**wrong**: `git diff --name-only 930918c..HEAD` returns exactly three paths —
`docs/maintainers/handoff.md`, `improvements.md`, `roadmap.md` — none of which enters the image.
**No rebuild is owed, and cco says nothing at all.** §6.2's currently-specified predicate would fire
a false alarm on the very tree it is written on; GC-3(B) is that reasoning systematised.

Change one `lib/` file and commit: the same diff now contains a path the `Dockerfile` `COPY`s, so
the session is about to run an orchestrator that is not the operator's checkout. cco emits a
**`warn`**, which under ADR-0059 D1/D20 renders at the pause and escalates it to
`Start the session anyway? [S/a]`. The developer answers and works — CT2, CT3 and CT4 all stay a
keystroke away, which matters because **FI-85's own closure required a mixed CLI × image
combination to be runnable**, and that investigation's closure is this design's precondition.

### F3 — launch, end user: the npm package was upgraded and the image was not rebuilt

`npm i -g @claude-orchestrator/cco@0.7.0`, then `cco start myproj`. The CLI is 0.7.0; the image's
`cco.version` label says 0.6.0. The end user's sessions would silently run an orchestrator a release
behind — FI-86's incident shape, on a machine with no checkout to inspect and no `cco whoami` host
block old enough to have. cco **`die`s**, names both versions, and names the two ways forward:
`cco build`, or `cco start myproj --force`. `CCO_ASSUME_YES=1` **does not** open this door — it
answers prompts, it does not grant force.

If the image carries **no** `cco.version` label at all — every image built before this lands, and
possibly a `FROM claude-orchestrator:latest` derivation — the answer is **`unknown`**, and `unknown`
is a **`warn`**, never a `die`. Blocking every pre-existing image on the planet would be *"a system
that stops working"*. The warn names `cco build` as the one-command remedy and **decays**: the first
rebuild after this lands stamps the label.

### F4 — consumption: the harness moves under a live session

A session started this morning on Claude Code 2.1.259. At 04:44 the shared install gains
`versions/2.1.260` and `~/.local/bin/claude` is repointed. **The session is unaffected** — the
kernel resolved the symlink at exec time and holds the inode (`/proc/98/exe` → `versions/2.1.259`,
not `(deleted)`; `maps` agrees). Nothing crashed, nothing changed, and **nothing said so**, which is
the whole defect.

After this design the statusline grows one tag — `| claude 2.1.260 ↑` — and `cco whoami` answers in
full: *running 2.1.259 (this process's inode), started on 2.1.259, installed 2.1.260, policy follow
(project.yml)*, plus one **`note`**: *Claude Code has been updated on this machine; this session
keeps running 2.1.259 until it restarts. Exit and run `cco start <project>` to move to 2.1.260.*

⚠ **It is a `note` under ADR-0059 D2 and must never be a `warn`**: D1 makes every `warn` gate the
**launch**, and this divergence appears **mid-session**. The corollary, quoted because this is
exactly where it bites: **"if a message must not stop the launch, it must not be a `warn`."**

The offer is the honest shape of what *"instant sync between instances"* was asking for. Instant sync
is not achievable for an interactive TUI without killing the session, which the requirement forbids
outright; *"only at restart"* is what cco already does. So the announcement **is** the feature.

### F5 — the prune scenario: a session's interpreter is deleted underneath it

`2.1.257` was present on 2026-09-03 and gone on 2026-09-04; `versions/` mtime dates the prune at
07:31. Claude Code prunes it (`cleanupOldVersions` is in its own module graph; and by elimination —
cco's complete set of three write sites on that tree never enumerates or deletes inside `versions/`).
cco does not control it, cannot observe it, and will not be consulted.

After this design the case **cannot arise**: at session start the entrypoint makes one **hard link**
to the version it is about to execute, into `share/claude/.cco-held/<container-id>-<version>`. An
unlink by any pruner cannot free an inode with a second name. **Cost: zero extra bytes.** HV-4 (in
harness-update-orchestration.md) passed in-container — `nlink=2`, identical inode, same `dev` as the
version files, and the discrimination check (the same `ln` into a non-existent directory) failed as
it must.

⚠ **HV-4 measured *this* mount.** The implementation **checks the link and degrades**, never assumes:
if `link(2)` fails the session still starts, `cco whoami` reports `held: no — this filesystem
refuses hard links`, and the degrade path is GC-4d option (A): detect the absence and say so.

> **On *"forces the restart when divergence is dangerous"*.** cco has no in-session refusal surface,
> and manufacturing one would mean killing a live process — which the same sentence forbids. The
> clause is satisfied **structurally**, by making the dangerous case impossible, and where the hold
> is unavailable it degrades to an announcement. That is the honest reading, and it is recorded so a
> later reader does not mistake the absence of a runtime `die` for an oversight.

### F6 — the concurrent re-pin scenario: the outage that already exists

Session B starts requesting `2.1.259`; the shared marker holds `latest`; they differ, so the
entrypoint `rm -rf`s `~/.local/bin/claude` (`config/entrypoint.sh:305-307`) and only then runs the
network install (`:309-310`), priced by ADR-0039 at ~30 s. For those ~30 s **the launcher does not
exist, machine-wide.** Live *conversations* survive (they hold inodes), but any concurrent
`cco start` reaches the launch branch at `config/entrypoint.sh:331-341` and fails. Worse: B then writes `2.1.259` into the one
shared marker, so the next start of *any* session requesting `latest` sees "differs" and reinstalls —
**forever, on every start of both.** A livelock, not a one-shot race.

After this design: the block takes a **`mkdir`-based mutex** in the shared `bin/` dir and
**re-evaluates the install condition inside it**, so a session that arrived during someone else's
install waits and then finds the launcher present; the launcher is **renamed aside** rather than
deleted, and restored if the install fails; and the marker becomes a **set keyed by request**, so two
different requests can no longer flip one string. *"A system that stops working is wrong"* — this is
that clause, violated today, and it is a **defect fix that must not wait on any gate above it.**

---
## 5. Design — the rules

Rule IDs are namespaced to avoid the H-number collision the analyses carry: in
**session-execution-identity.md** `H1…H8` are host verifications; in
**harness-update-orchestration.md** `H0…H8` are alternatives and host verifications are `HV-1…HV-7`
(the parent's H4 ≡ the sub's HV-5). **Always name the document before an H-number.**

### §P0 — Precondition (out of scope by ruling, taken first)

**P0.** `lib/cmd-build.sh:107` announces the source before `docker build`:
`Building '<image>' from <build-ref> (<REPO_ROOT>)`. One line, `info` level, no new behaviour,
`_cco_build_ref` already exists. **Every option in GC-2 assumed it exists**, and it is the line that
would have shown the maintainer `/usr/local/lib/node_modules/@claude-orchestrator/cco` on the day of
FI-86.

### §PB — Production: the `cco build` decision point (GC-2 = A)

**PB-1 — the gate is ADR-0059's, not a second mechanism.** `cmd_build` arms the warn capture and
calls the **same** `_cco_warn_gate` (`lib/utils.sh:121-156`) immediately before `docker build`. One
implementation, per D9's precedent (which extended the gate to `cco new` by amendment) and per
INV-WG2/WG3 (never re-implement the emitter). The prompt string is **parameterised** — `cco build`
asks `Overwrite '<image>' anyway? [S/a]`, not *"Start the session anyway"* — and that is the only
change to the mechanism.

**PB-2 — scoped by the PROPERTY, never by a verb list.** The condition is *"this invocation writes
tag T, and T is not the tag this CLI's environment owns"*. Only an invocation that **writes a tag**
can have this property, so no verb list is needed and none is written: `cco build` is today's only
tag writer, and when B1 makes `cco update` invoke `cco build` the gate travels with the **act**, not
with the verb name. `_cco_build_tag_owned` is true when:

| Case | Owned? | Why |
|---|---|---|
| `_cco_dev_active` and T is the dev-mapped repository (`…-dev:…`) | **yes** | the designed path; friction here is friction on the mode that exists to remove it |
| `CCO_IMAGE_NAME` was set explicitly | **yes** | the user typed the name (row 9 — deliberate-only, *already* deliberate; `tests/test_dev_mode.sh:610-667` covers explicit-wins) |
| provenance ∈ {`npm`, `brew`} and T is the default production repository | **yes** | a distributed CLI producing the production image is what it is for |
| provenance ∈ {`clone`, `unknown`} and T is the production repository | **no ⇒ M1** | FI-87 exactly; CT1, so a confirmation and never a refusal |

⚠ `_cco_install_provenance`'s `-e` probe (`lib/paths.sh:587`, ADR-0060 A5) makes a **worktree**
report `clone` — deliberate, and it is the state `rules/git-practices.md` mandates.

**PB-3 — the tree clause (FI-86 proposal 2).** When `_cco_dev_find_clone "$PWD"` resolves a cco clone
that is **not** `$REPO_ROOT`, emit **M2**. This is literally FI-86's incident shape (standing in the
repo, building the npm package) and it reuses the resolver `bin/cco` already owns. PB-2 and PB-3 can
fire together; each is one line, and the gate groups by producer.

**PB-4 — `bin/cco:300`'s generic clone `note` stays a `note`.** It is a property of the running
binary on **every** invocation (ADR-0060 D7 / design §6.3, with `_cco_apply_dev_sandbox`'s banner as
the settling precedent). Promoting it would gate every verb, which is precisely the verb-list hazard
GC-2's ruling forbids. The one-line redundancy with M1 on a clone `cco build` is **accepted and
recorded**: one duplicated line is cheaper than a list that is a lower bound.

**PB-5 — the tty / `CCO_ASSUME_YES` contract, settled here because B1 needs it settled now.**

| Condition | Behaviour |
|---|---|
| tty, ≥1 `warn` captured | render the grouped list, then `Overwrite '<image>' anyway? [S/a]` — `a` aborts **before** `docker build` |
| tty, no `warn` | render nothing extra, **no prompt** |
| `--yes` / `CCO_ASSUME_YES=1` | render, do not ask, proceed (D23: *somebody is there and has already answered*) |
| no tty / `CCO_NONINTERACTIVE=1` (CI, capture, `cco update`) | render, do not ask, proceed (D11) |
| aborted | `Aborted — no image built.`, exit **0**, mirroring `cco start`'s abort — an abort is a user decision, not an error |

⚠ **`cco build` does NOT inherit D20's always-pause.** D20's rationale is the **TUI handover** —
everything cco printed is gone the moment Claude Code opens. `cco build` hands the terminal to
`docker build`, whose output the user can scroll. So the pause is D1's rule (a `warn` gates), not
D20's property-of-the-run. Recorded explicitly because copying D20 here would put a prompt on every
clean build in the repo's own CI.

**PB-6 — nesting (B1's constraint, stated as a constraint ON B1, not a decision FOR it).**
`_cco_warn_capture_begin` is idempotent, but `_end` destroys the buffer. Rule: **arm and end are
paired by the frame that armed.** `cmd_build` records whether `_CCO_WARN_LOG` was empty before it
armed, and calls `_cco_warn_capture_end` only if it was. A nested build inside `cco update` therefore
renders and prompts through the outer buffer without deleting it. And B1 **must not** set
`CCO_ASSUME_YES` on the user's behalf: if `cco update` has already asked a question covering the
overwrite, it passes `--yes` deliberately and documents doing so.

### §LS — Launch: `cco start` and `cco new` (GC-1 = A, GC-3 = B; replaces §6.2)

**LS-1 — read the label with `docker image inspect`, never `docker run`.** One call, both labels.
In-session `docker run` returns **rc 0 with empty stdout** (FI-82), and `docker run <img> <cmd>`
without `--entrypoint` does **not** replace the ENTRYPOINT — it launches Claude Code and **looks
successful**. This is a false pass this repo has already paid for once; it is a static lint, not a
convention.

**LS-2 — the check reads the RESOLVED image, not `$IMAGE_NAME`.** `check_image`
(`lib/cmd-start.sh:1549`) runs **before** `docker.image` is resolved (`:1589-1605`), so a
project-pinned image is never the one it validated. ADR-0060 D7 calls §6.2 *"the only cover for a
project that pins `docker.image`"* — that claim is only true if the check keys on `$docker_image`.
Placement: after `_start_load_config` resolves it, **before** the ADR-0059 gate at
`lib/cmd-start.sh:2905-2917`, so a `warn` is captured and rendered at the pause. Same helper called
from `lib/cmd-new.sh` (D9's rule: two copies is how the twin verb keeps the defect).

**LS-3 — three-way classification, and `unknown` is never agreement.**

```mermaid
flowchart TD
  A["docker image inspect &lt;resolved image&gt;<br/>read cco.build-ref + cco.version"] --> T{"_cco_install_provenance"}
  T -->|"clone (incl. worktree)"| DEV["DEVELOPER TIER<br/>oracle: cco.build-ref"]
  T -->|"npm / brew / unknown<br/>(unknown = fail-safe)"| USR["END-USER TIER<br/>oracle: cco.version"]

  DEV --> D1{"label present?"}
  D1 -->|no| U1["unknown ⇒ M4 warn"]
  D1 -->|yes| D2{"both refs resolvable?<br/>(literal 'unknown' is NEVER equal to anything)"}
  D2 -->|no| U1
  D2 -->|yes| D3{"commit reachable in REPO_ROOT?"}
  D3 -->|no| U1
  D3 -->|yes| D4["git diff --name-only &lt;sha&gt;..HEAD"]
  D4 --> D5{"any changed path BAKES?"}
  D5 -->|no| SIL["agree ⇒ SILENCE"]
  D5 -->|yes| W["diverge ⇒ M3 warn (gates via D1/D20)"]

  USR --> E1{"cco.version label present?"}
  E1 -->|no| U1
  E1 -->|yes| E2{"label == CLI version?"}
  E2 -->|yes| SIL
  E2 -->|no| DIE["diverge ⇒ M5 die + --force"]
```

⚠ **The equality test runs on *resolvable* refs only.** `_cco_build_ref` is fail-safe and returns
the literal `unknown`; a naive string compare would read `unknown == unknown` as **agreement** — the
exact false-success shape row 12 exists to forbid (*"a policy that reads a missing label as agreement
is a false success"*). `unknown` is never equal to anything, including itself.

**LS-4 — the staleness predicate is a path-class diff (GC-3 = B), and the classifier is derived from
the `Dockerfile`, not from a hand-kept list.** A path **bakes** iff it is covered by a `COPY` source
in the `Dockerfile` (`proxy/`, `config/`, `bin/`, `lib/`, `templates/`, `docs/users/`,
`changelog.yml`, `package.json`, `defaults/managed/`, plus the `Dockerfile` itself). Declared once
in `_cco_baked_paths()`, and kept honest by a **static lint** in `tests/test_invariants.sh` in the
repo's own idiom: **every source argument** of every `COPY` — all but the last, skipping `--from=`
stage copies and `--chown=`-style flags — must be covered by a declared prefix, and every declared
prefix must appear in the `Dockerfile`.
> 🔴 **RULED 2026-09-07 (U2a-D1), correcting this rule's first form.** It read *"every `COPY <src>`
> **first** argument"*. Measured: `COPY proxy/go.mod proxy/go.sum* ./` and
> `COPY changelog.yml package.json /opt/cco/` each carry a **second** source that a first-argument
> reader never sees. Both are covered today, so the lint passes — a guard **narrower than what it
> declares**, which is the exact class the LS-4c row of §7 exists to forbid.
**Unmatched ⇒ bakes ⇒ report.** ⇒ the classifier is a **lower bound on silence, never on
reporting**: it can make a message fire that need not, never suppress one that should.

> **What this enumeration cannot see — stated, because a named list is a lower bound and §5.2 proved
> it (6 named, 113 found, 2 invisible to the prescribed command because they reached the path through
> a resolver).** (a) **Uncommitted working-tree changes**: `docker build` bakes the working tree while
> the label names a **commit**, so the label is a *lower bound on identity* and a dirty-tree build
> under-describes itself; including `git status` would fire on every self-dev session and buy trained
> ignorance, so it is **deliberately out of the predicate** (GC-3 ruled the diff exactly). (b)
> **Build-args**: `CLAUDE_CODE_VERSION`, `MCP_PACKAGES`, `SETUP_BUILD_SCRIPT_CONTENT` change image
> content without any repo path changing. (c) **Network content**: `RUN npm install -g …@latest`.
> (d) A path that enters the build **context** but is never `COPY`ed does not change the image; the
> classifier calls it no-bake, which is correct, and `.dockerignore` is **not** used as the oracle —
> its `*.md` pattern does not cross `/`, so reading it as a path list is itself the resolver trap.

**LS-5 — the two-tier remedy (GC-1 = A).**

| Tier | Provenance | Divergence | Outcome |
|---|---|---|---|
| Developer | `clone` (incl. worktree, A5) | code | **`warn` M3** — gates via ADR-0059 D1/D20; one keystroke |
| Developer | `clone` | docs-only | **silence** |
| End user | `npm`, `brew`, **`unknown` (fail-safe)** | version | **`die` M5**, escape `--force` |
| Either | any | unresolvable | **`warn` M4** (`unknown`), never `die`, never silence |

`die` (exit 1), not `refuse` (exit 2): exit 2 is reserved for the access-boundary class
(ADR-0043's convention — *retry with wider access / on the host*), and a divergence refusal is not an
access decision. Recorded so it is not re-litigated.

**LS-6 — `--force` is the only escape, and `CCO_ASSUME_YES` is not one.** `cco start --force` /
`cco new --force` proceed and emit **M6** (a `note`, so the override is visible in the pause list).
`CCO_ASSUME_YES` **answers a prompt**; it does not grant force. This is the exact hole GC-1 option
(B) was rejected for (*"a non-interactive end-user start passes silently — the exact case the roadmap
says should be blocked"*).

**LS-7 — `--dry-run` evaluates and prints, and does not gate** (ADR-0059 D8). The inspection path
must not be more interactive than the real one, and the divergence is precisely what an inspection is
for.

🔴 **RULED 2026-09-08, at U2a's implementation gate: under `--dry-run` the end-user tier emits M5's
verbatim text as a `warn` and the run CONTINUES (exit 0); the real launch still `die`s (exit 1).**
*"Does not gate"* was written against the interactive pause and left the `die` unstated. Two
measurements settle it: the identity check sits **~1200 lines before** the compose is generated, so a
`die` there leaves the inspection with **no output at all** — defeating it for exactly the end user
with a stale image who has most reason to look; and `lib/cmd-start.sh:1547` **already** skips
`check_image` under `--dry-run`, so exempting the identity `die` **extends an existing precedent
rather than opening a softer path**.

⚠ **`--force` is untouched as the only escape.** `--dry-run` launches nothing, so it cannot start a
session on a divergent image. The M5 text is emitted **verbatim on both paths** — only the level and
the exit code differ.

### §CS — Consumption: the harness (GC-4a/c/d)

**CS-1 — record at session start, container-locally.** The entrypoint, after the install/re-pin block
and **before the launch branch at `config/entrypoint.sh:522`** (`:331` when this was written; U1's
mutex moved it — the structure below is unchanged and was re-verified 2026-09-07), writes
`/run/cco/session.env`:
`harness_started_on=<version>`, `harness_requested=<CLAUDE_CODE_VERSION or 'default'>`,
`harness_held=<yes|no>`. `/run/cco/` is **container-local by construction** — it is not a bind mount,
so it is per-session, costs nothing shared, and vanishes with the container. Nothing per-session is
written into the shared install tree except the hold (CS-6), which is keyed by container id.

🔴 **Placement is a correctness constraint, not a detail — measured 2026-09-05.** The entrypoint has
**two** launch sites, not one: `:525` (`TEAMMATE_MODE=tmux`, which runs `tmux new-session` as a
**child** and waits on its exit code — not an `exec`) and `:531` (`exec gosu claude claude …`, every
other mode). They are the two arms of one `if`/`else` opened at `:522`. ⇒ anything placed *"before
`:525`"* lands **inside the `tmux` arm** and is skipped entirely on the other path. Both CS-1 and CS-6
go **before `:522`**, above the branch. *(Line numbers restated 2026-09-07 after U1; they were
`:334` / `:340` / `:331` when this section was written.)* This project's own idiom for it: *a guard on one of two arms
is an unreachable guard on the other.*

**CS-2 — three fields, three independent sources, and one of the obvious oracles is FALSE.**

| Field | Source | Answers |
|---|---|---|
| `running` | `/proc/<ancestor>/exe`, walking up from `/proc/self` to the nearest ancestor whose `exe` resolves under `share/claude/versions/` | what this session is **executing** |
| `started on` | `/run/cco/session.env` | what it started with |
| `installed` | `readlink ~/.local/bin/claude` | what the shared tree holds **now** |

🔴 **`claude --version` is NOT an oracle for `running`.** It execs the **symlink**, so it reports the
*installed* version — under divergence it answers the wrong question while looking authoritative.
Using it would make the announcement **unreachable**, because `installed == claude --version` always.
It is a valid oracle for `installed` and for nothing else.

The ancestor walk is preferred over `pgrep -x claude` because teammates and subagents are also
`claude` processes (tmux mode), so "the claude process" is ambiguous; the walk answers *which harness
is running **me***. Fallback when the walk finds nothing: `started on`, rendered as such, never
silently substituted.

**CS-3 — report it (FI-88 proposal 2, GC-4 awareness half).** A `Claude Code` block in
`cco whoami`'s **in-session** branch, beside `image built from:` (`lib/cmd-whoami.sh:110-128`, which
today reports the harness **zero** times), and a `launched by:` line from ID-2. That one comparison
is what turns an FI-85-class two-session investigation into a lookup.

```
Claude Code
  running:      2.1.259   (…/share/claude/versions/2.1.259)
  started on:   2.1.259
  installed:    2.1.260   ← the shared install has moved
  policy:       follow    (project.yml)
  held:         yes       (…/share/claude/.cco-held/26d43cff26c8-2.1.259)

Launched by
  cco version:  0.7.0
  provenance:   clone
```

**CS-4 — announce and offer (GC-4a = B), always on, and it is a `note`.** Two surfaces, chosen for
what each can carry:

- **The statusline** (`config/hooks/statusline.sh`) grows one conditional tag when
  `installed ≠ running` — the precedent is `AUTH_TAG`, the same shape, in the same file. It is the
  only **continuous, non-interrupting** surface in a session, it costs two file reads (`readlink` +
  `/run/cco/session.env`) and **no exec**, honouring the <100 ms budget in that file's own header.
- **`cco whoami`** emits **M7**, the full sentence with the offer.

🔴 **Never a `warn`.** D1 makes every `warn` gate the **launch**; this divergence appears
**mid-session**, where there is no launch to gate. *"If a message must not stop the launch, it must
not be a `warn`."*

**Declined, and recorded**: routing it through `config/hooks/prompt-submit.sh`. It addresses the
**agent**, not the user, and spends context on every prompt for a condition that needs no action.

**CS-5 — the lever (GC-4c = B): two positions, precedence, mechanism.**

| Position | Meaning | Mechanism |
|---|---|---|
| `follow` (default) | this session may initiate Claude Code updates — ADR-0039 unchanged | emit nothing |
| `pinned` | this session **does not initiate updates** | emit `DISABLE_AUTOUPDATER=1` through the existing per-container env seam (`lib/cmd-start.sh:2019-2036`) |

⚠ **`pinned` ≠ "keeps version X"**, and the distinction is **in the message text** (M8), by ruling.
A pinned session runs whatever the shared install holds when it starts, and a peer may still move it.
The strong form — a session whose interpreter provably cannot change — is
harness-update-orchestration.md **H2** (the shipped `CCO_CACHE_HOME` fork), **priced at ~215 MB per
version per root** and **not** taken as the default.

**Scope and precedence**: `cco start --harness-updates <pos>` (session) **>** `project.yml`
`harness.updates:` (project default) **>** `~/.cco/harness-updates`, a one-line file beside
`claude-version` (machine) **>** built-in `follow`. This is the repo's existing precedence shape
(ADR-0036 D3: CLI > `project.yml` > `~/.cco` > preset), and it is what makes *"pin this one long
session"* expressible for the first time — parent row 15's named gap.

> **On the word "floor" — RULED 2026-09-05, at the design gate.** GC-4c calls `~/.cco` *"the machine
> floor"*, and **floor means DEFAULT, not clamp**: it is the value that holds when nothing narrower is
> specified, and a project or a session may lift it. The **clamping** reading — a machine `pinned` a
> project cannot lift — was put to the maintainer and **not taken**, for two reasons that stand
> recorded so it is not re-litigated: it would need an **ordering** over the two positions, and
> neither is unambiguously safer (`pinned` protects peers, `follow` protects the security-fix stream
> ADR-0039 deliberately opted into); and it would break the precedence shape the repo uses everywhere
> else (ADR-0036 D3). ⇒ CS-5b's four-row precedence table is the whole contract; there is no clamp
> row to test.

**Two knobs, never conflated** (answering harness-update-orchestration.md's open question 2):
`claude-version` answers *which version this session requests* — an **attended** act by the operator;
`harness.updates` answers *may this session initiate updates while running* — the **unattended**
actor. Conflating them is how one marker became a livelock.

**`claude doctor` is a TEST oracle, never a runtime dependency** (answering that document's open
question 1). It reports `Auto-updates: disabled (set by env: DISABLE_AUTOUPDATER)` — by name, which
is exactly what an acceptance check needs — but it is an unversioned text surface and no shipped code
path parses it.

**CS-6 — hold the running version (GC-4d = B, unconditional, check-and-degrade).** At start, after
the launcher is resolved and **before the launch branch at `config/entrypoint.sh:522`** (CS-1's
placement constraint, for the same reason), the entrypoint makes one hard link:

```
share/claude/.cco-held/<container-id>-<version>   ← ln, never cp
```

⚠ **The key is the container id (`/etc/hostname`), never `PROJECT_NAME`** — project names are the
ADR-0047 S1 confidential class, and the shared install dir is visible to every session.
⚠ Same filesystem is required and was measured (`dev=45` for `share/claude` and for
`versions/2.1.260`).
⚠ **Check and degrade**: if `ln` fails, log it, set `harness_held=no`, **start anyway**, and fall
back to GC-4d option (A) — the start-time absence check plus M9.
**Reaper**: host-side at `cco start`, in the same place and the same shape as
`_cco_running_reconcile` (`lib/utils.sh:333-347`) — remove every `.cco-held/*` whose container id is
absent from `docker ps`. The host is the only actor that can enumerate containers; a session cannot.
Every new identity gets a reaper (ADR-0060's own acceptance criterion 5).

**Known interaction, named**: `cco build --no-cache` empties the install dir's contents
(`lib/cmd-build.sh:86-95`) and would remove held links. A live session is still safe **by inode**;
the hold is a belt against the prune, and `--no-cache` is an explicit destructive act by the operator.

### §SH — the shared install dir: two defects, repaired (GC-4b = A ≡ harness-update-orchestration.md H1)

Neither is a policy. Both are defects **of ADR-0039 as written**, which is why the amendment belongs
on ADR-0039 (§Proposed ADRs). Neither should wait on any gate above.

**SH-1 — close the machine-wide ENOENT window** (`config/entrypoint.sh:305-318`):

1. Take a **`mkdir`-based mutex** at `~/.local/bin/.cco-install.lock` around the whole block.
   `mkdir` is the portable atomic create-or-fail on any POSIX filesystem; `flock` semantics over
   virtiofs are not guaranteed, and Claude Code itself uses a lock **file** in the same tree
   (`.update.lock`). The lock body carries the container id and a timestamp; a stale lock older than
   the install budget is reclaimed with a log line.
2. **Re-evaluate the install condition inside the lock.** This is what actually closes the window:
   the session that arrived mid-install waits, then finds the launcher present and installs nothing.
3. **Rename aside, do not delete**: `mv bin/claude bin/.claude.cco-prev` (atomic, microseconds)
   instead of `rm -rf`; on success unlink the previous, on failure rename it back and keep ADR-0039's
   fail-loud `exit 1`.

**Named residual**: cco's lock does **not** coordinate with Claude Code's own `.update.lock` — that
is harness-update-orchestration.md **HV-7**, still owed. It does not matter for correctness: Claude
Code's updater is **add-then-swap**, which is harmless against our install.

**SH-2 — a marker two requests cannot flip.** Replace the single-valued
`bin/.cco-claude-channel` (ADR-0039 D4) with a **set**: `bin/.cco-claude-req/<sanitised-request>`,
one file per request, holding the resolved version and a timestamp. Install iff **the launcher is
absent** OR **no marker exists for this request**. Then A(`2.1.259`) → B(`latest`) → A(`2.1.259`)
performs **two** installs and then stops — **one per distinct request**, not one per start — instead
of three, and the livelock is gone. ⚠ The count is what the rule above yields, not a separate claim:
A installs because the launcher is absent, B because no marker exists for `latest`, and the third
start finds both conditions false. **`tests/test_entrypoint_claude_install.sh` asserts exactly `2`**;
an earlier draft of this paragraph said *one*, which no reading of the rule produces.
D4's original reasoning is preserved intact: the comparison is still against a **request**, never
`claude --version`, because a channel string like `latest` is not a version.

**Named residual**: a session that requested a concrete pin may find the launcher already pointing
elsewhere (a peer re-pinned). The entrypoint records the request in `/run/cco/session.env`;
`cco whoami` reports `requested: 2.1.259 / running: 2.1.260`. It is reported, not enforced — the
alternative is a runtime refusal cco does not have.

**SH-3 — entrypoint messages are not ADR-0059 levels.** `config/entrypoint.sh` writes container-boot
chronicle to stderr, outside the host CLI taxonomy and outside the warn capture. Anything that must
reach the **user** through the message stream is emitted **host-side by `cco start`**, or surfaced by
`cco whoami` / the statusline. Recorded because it is the constraint that decides where every §CS
message lives.

---
## 6. Message table — every message this policy emits

Level per ADR-0059 D2, assigned **before** the text was written. `<…>` are runtime values.

| # | Rule | Level | Fires when | Verbatim text |
|---|---|---|---|---|
| **M0** | P0 | `info` | every `cco build`, before `docker build` | `Building '<image>' from <build-ref> (<REPO_ROOT>)` |
| **M1** | PB-2 | **`warn`** | the tag written is not owned by this CLI's environment | `this build overwrites '<image>' — the tag your real sessions use — with code from a <provenance> cco at <REPO_ROOT> (<build-ref>). That tag currently holds <current-ref>. To build the developer image instead, run 'cco --dev build'.` |
| **M2** | PB-3 | **`warn`** | `$PWD` is inside a cco clone that is not `$REPO_ROOT` | `you are standing in the cco clone at <pwd-clone>, but this cco builds from <REPO_ROOT>. The image will be built from <REPO_ROOT>, not from the tree you are in. Run '<pwd-clone>/bin/cco build' to build that tree.` |
| **M3** | LS-5 | **`warn`** | developer tier, ≥1 changed path bakes | `the image '<image>' was built from <label-ref>, and this cco tree has changed <n> baked path(s) since then (e.g. <first-path>). This session runs the image's cco, not your checkout. Run 'cco build' to rebuild it.` |
| **M4** | LS-3 | **`warn`** | `unknown` — by any of the five routes in §6.1 | `cannot verify that '<image>' matches this cco: <reason>. Run 'cco build' to re-establish the image's identity.` — `<reason>` is drawn from the **open** table in **§6.1** |
| **M5** | LS-5 | **`die`** (exit 1) | end-user tier, `cco.version` ≠ CLI version | `the image '<image>' was built by cco <image-version>, but this cco is <cli-version>. A session started now would run the older orchestrator inside the container. Run 'cco build' to rebuild the image, or 'cco start <project> --force' to start anyway.` |
| **M6** | LS-6 | `note` | `--force` was used and M5 would have fired | `--force: starting on an image built by cco <image-version> while this cco is <cli-version>.` |
| **M7** | CS-4 | **`note`** 🔴 never `warn` | in-session, `installed ≠ running` | `Claude Code has been updated on this machine (<installed>); this session keeps running <running> until it restarts. Exit and run 'cco start <project>' to move to <installed>.` |
| **M8** | CS-5 | `note` | `pinned` resolves for this session | `harness updates are 'pinned' for this session (from <source>): it will not initiate a Claude Code update. This does NOT keep a fixed version — the session runs whatever the shared install holds when it starts, and another session can still update that install.` |
| **M9** | CS-6 degrade | `note` | in-session, `running` is absent from `versions/` (only reachable when the hold failed) | `the Claude Code version this session is running (<running>) is no longer installed on this machine. The session keeps working on it, but it cannot be restarted onto it: exit and run 'cco start <project>' to move to <installed>.` |
| **M10** | SH-1 | entrypoint chronicle | another container holds the install lock | `[entrypoint] another session is installing Claude Code; waiting (up to <n>s)…` |
| **M11** | SH-1 | entrypoint chronicle | install failed after the rename-aside | `[entrypoint] install failed; restored the previous launcher` (then ADR-0039's existing FATAL block, unchanged) |
| **M12** | PB-1 | prompt | the `cco build` pause, ≥1 `warn` | `  Overwrite '<image>' anyway? [S/a]: ` |
| **—** | LS-4 | **no message** | developer tier, changed paths are all no-bake | **silence.** The docs-only case is not a divergence; this row exists so the silence is testable |

⚠ **`bin/cco:300`'s existing clone `note` is unchanged** (PB-4).

### 6.1 — M4's `<reason>`, an OPEN set

🔴 **RULED 2026-09-08, at U2a's implementation gate.** The table above first wrote `<reason> ∈ {two
strings}` — a **closed** set over a rule that is open. LS-3 and LS-5 row 4 reach `unknown` by five
routes; two were enumerated, and the other three would have been reported with a sentence that is
**factually false about what happened**. ⭐ **The class this repo keeps paying: a named list is a lower
bound.** No behaviour needed a ruling — every route below was already `warn`, never `die`, never
silence. Only the **text** was missing.

| Route | `<reason>` |
|---|---|
| the label is absent | `the image carries no <label> label` |
| the commit is not reachable in `REPO_ROOT` | `commit <sha> is not in this repository (rebased, or a shallow clone)` |
| 🆕 `docker image inspect` failed — **nothing was read at all**. Reachable *because* LS-2 keys on the RESOLVED `docker.image`, which may be an image this machine does not have | `'<image>' could not be read (docker image inspect failed)` |
| 🆕 the label is **present** and holds the literal `unknown` (an image built by a cco with no git — Appendix A row 5) | `the image's <label> label is 'unknown'` |
| 🆕 **this cco's own oracle is unresolvable** — `_cco_build_ref` → `unknown`, or `_cco_version` → empty (no `package.json`, no `jq`, or no `.version` key) | `this cco cannot resolve its own <build ref/version>` |

🔴 **The last route changes an outcome, and it is the exact mirror of LS-3's trap.** Without it, an
end-user-tier session whose CLI cannot state its own version compares `"" != "<image-version>"` and
**`die`s** — a **false FAILURE**, precisely as `unknown == unknown` is a **false SUCCESS**. LS-5's row 4
already ruled the behaviour (*"Either / any / unresolvable ⇒ `warn` M4, never `die`, never silence"*);
this row is what makes that rule reachable in the text.

⇒ **The set is open by construction.** A new route to `unknown` owes a **new** `<reason>`, never a
reuse of the nearest existing one.

---

## 7. Per-rule discrimination contract (C2)

Read: *the guard's observation* → *the mutation that neutralises it* → *what must fail*. Any row
whose mutation leaves the suite green is an unmeasured guard.

⚠ **Two row IDs were corrected 2026-09-09**, after the implementation found them naming the wrong
rules. The `cco new` row was labelled **LS-7** while §5's LS-7 is the `--dry-run` rule — two rules
under one ID, the collision this document already warns about for `H<n>`. The `cco new` row is now
**LS-2b**, where it belongs (LS-2's second sentence, the shared helper), and **LS-7** now names the
rule §5 gives it. A reference to *"§7's LS-7"* written before this date means LS-2b.

| Rule | The observation a test makes | Neutralise the guard by… | What must then fail |
|---|---|---|---|
| **ID-1** | with a session live, `<state>/cco/running/<project>` contains `version=<package.json .version>`, non-empty | restoring `version=${CCO_VERSION:-}` at `lib/utils.sh:318` | the field is empty. ⚠ **This test fails on today's tree — that is the proof it discriminates** |
| **ID-2** | the generated compose contains `CCO_LAUNCHER_VERSION=<v>` and `CCO_LAUNCHER_PROVENANCE=<p>`, and **no** environment line contains `$REPO_ROOT`'s value | adding `CCO_LAUNCHER_REPO_ROOT` | the "no host path in the environment" assertion (ADR-0059 D6's concern) |
| **ID-3** | static lint: no file on the `cco start` / `cco build` gate call path reads `CCO_LAUNCHER_*` | making the launch classifier read `$CCO_LAUNCHER_VERSION` | the lint. (Behaviourally undetectable — the gate runs before the container exists — which is exactly why it must be a lint) |
| **ID-4** | `docker image inspect <img>` returns a non-empty `cco.version`; and the `Dockerfile`'s `ARG CCO_VERSION` line number is **less than** its `LABEL cco.version` line number | moving the LABEL above the ARG | the ordering assertion — and, in a real build, the label bakes **empty** (the failure `tests/test_build.sh:220-248` already exists to catch for `cco.build-ref`) |
| **P0** | `cco build` stderr contains the image, the build ref **and** `REPO_ROOT` before the `docker build` line | reverting to the two mute lines | the substring assertions |
| **PB-2** | a `clone`-provenance build of the production tag emits exactly one `warn` from `cmd-build.sh` and the prompt is the `[S/a]` form | making `_cco_build_tag_owned` return true unconditionally | no `warn`; the prompt is absent |
| **PB-2b** | `cco --dev build` emits **no** ownership warn | dropping the dev branch from the ownership predicate | the dev path gains friction — the mode that exists to remove it |
| **PB-2c** | `CCO_IMAGE_NAME=x cco build` emits no ownership warn | dropping the explicit-wins branch | row 9 / `tests/test_dev_mode.sh:610-667`'s contract |
| **PB-3** | run from a clone dir with an npm `REPO_ROOT`: exactly one `warn` naming **both** trees | making the tree clause compare `$PWD` to `$PWD` | no warn — FI-86's incident passes silently again |
| **PB-5a** | `CCO_NONINTERACTIVE=1 cco build` from a clone: the `warn` is rendered, `docker build` runs, exit 0 | making the gate `die` without a tty | CI and B1's `cco update → cco build` path |
| **PB-5b** | answering `a` at the prompt: `docker build` is **never invoked**, exit 0 | moving the gate after `docker build` | the tag is overwritten before the question is answered — the entire point of the gate |
| **PB-6** | with a capture armed by a caller, after `cmd_build` returns `_CCO_WARN_LOG` is still set and its file exists | calling `_cco_warn_capture_end` unconditionally in `cmd_build` | the outer verb's later `warn`s print immediately instead of at its gate |
| **LS-1** | static lint: the identity reader's command is `docker image inspect`; **no** `docker run` on the read path. Plus: an empty read classifies **`unknown`** | substituting `docker run <img> cat /opt/cco/BUILD` | the lint; and behaviourally the read returns rc 0 + empty, which must not be read as agreement |
| **LS-2** | with `project.yml` `docker.image: myorg/custom`, the inspect call names **that** image | reading `$IMAGE_NAME` instead of `$docker_image` | a pinned image is never checked — falsifying ADR-0060 D7's *"the only cover for a project that pins `docker.image`"* |
| **LS-3** | image with **no** labels ⇒ exactly one `warn` (M4); **not** silence and **not** `die` | comparing the two literal `unknown` strings for equality | silence — row 12's false success, verbatim |
| **LS-4a** | label = commit A; HEAD = A + a commit touching only `docs/maintainers/**` ⇒ **zero** messages, exit 0 | replacing the path-class diff with ref equality | a message fires. ⚠ **Worked example**: on this machine `930918c..HEAD` is 8 commits touching three documentation files — §6.2's currently-specified predicate would fire a **false alarm on the very tree it is written on** |
| **LS-4b** | label = commit A; HEAD = A + a commit touching `lib/` ⇒ exactly one `warn` | declaring `lib/` no-bake | silence on the case that motivated the whole design |
| **LS-4c** | static lint: every `COPY <src>` in the `Dockerfile` (excluding `--from=`) is covered by `_cco_baked_paths()`, and every declared prefix appears in the `Dockerfile` — ⚠ **except `Dockerfile` itself**, which bakes (a change to it rebuilds everything) but is never a `COPY` source, so the reverse half must exempt it by name or it can never pass | adding `COPY scripts/ /opt/cco/scripts/` without updating the classifier | the lint — the guard cannot silently narrow |
| **LS-5a** | provenance forced `npm`, `cco.version` = 0.6.0, CLI = 0.7.0 ⇒ **exit 1**, message names `--force` | downgrading the end-user tier to `warn` | exit 0 — the roadmap's *"a divergent session should be blocked"* becomes decorative |
| **LS-5b** | provenance `clone`, same divergence ⇒ **exit 0**. ⚠ *what* it emits is the DEVELOPER oracle's answer, not the version's — the tier never reads `cco.version`. A `warn` appears only if the build-ref oracle is itself unresolvable or divergent; build it that way and say so. **The load-bearing assertion is the absent `die`** | applying the `die` to both tiers | CT1/CT3 become `--force` workflows — the shape ADR-0060 D7 explicitly declined, and the shape that would have made FI-85's closure impossible |
| **LS-6** | `CCO_ASSUME_YES=1 cco start <p>` on the end-user divergence ⇒ **still exit 1** | letting the gate/`ASSUME_YES` swallow the `die` | exit 0 — GC-1 option (B)'s named hole reappears |
| **LS-7** | `--dry-run` on the DEVELOPER tier evaluates and prints, and does not pause | making `--dry-run` take the gate | the inspection path is more interactive than the real one (ADR-0059 D8) |
| **LS-2b** | the same divergence produces the same outcome under `cco new` | calling the helper only from `cmd_start` | `cco new` is silent — D9's *"the twin verb keeps the defect"* |
| **LS-7b** 🆕 | `--dry-run` on the end-user divergence: **exit 0**, M5's verbatim text present as a `warn`, **and the compose is still printed** | letting the `die` run on the `--dry-run` path | the compose never appears — the inspection returns only the error, for the one user with most reason to inspect |
| **LS-3b** 🆕 | with `_cco_version` forced empty (no `.version` key) on the end-user tier: exactly one `warn` (M4, reason *"this cco cannot resolve its own …"*), **exit 0** | comparing the empty CLI version against the label for inequality | **`die` on a false FAILURE** — the mirror of LS-3's false success, and it fires on every start until the package metadata is repaired |
| **CS-1** | `/run/cco/session.env`'s `harness_started_on` equals `basename $(readlink ~/.local/bin/claude)` at boot | not writing the record | `cco whoami`'s `started on` reads `unknown` |
| **CS-1b** 🔴 | the record exists **in both launch modes** — assert it with `TEAMMATE_MODE=tmux` **and** with `TEAMMATE_MODE` unset | moving the write from before `:522` to inside the `tmux` arm (before `:525`) | the **non-tmux** case only. ⚠ A test written for one mode passes either way — this row exists because the design's first draft carried that exact placement error |
| **CS-2** | after repointing `bin/claude` at a second installed version, `cco whoami` reports `running ≠ installed` and emits **M7**; the statusline shows the tag | sourcing `running` from `claude --version` | **the announcement never fires** — `claude --version` execs the symlink, so `installed == running` by construction. The guard becomes unreachable; this is the row C2 exists for |
| **CS-3** | the reported `running` equals `basename $(readlink /proc/<ancestor>/exe)`, and in the repointed case differs from `claude --version` | using `pgrep -x claude \| head -1` | in tmux teammate mode the wrong `claude` is sampled and the answer is non-deterministic |
| **CS-4** | M7's level is `note`: it appears under `note:` and, at a **start**, does not escalate the pause to `[S/a]` | spelling it `warn` | the pause escalates — D1 makes it gate the **launch**, which is the wrong place for a mid-session condition |
| **CS-5a** | compose contains `DISABLE_AUTOUPDATER=1` **iff** the resolved position is `pinned`; acceptance: `claude doctor` reports `disabled (set by env: DISABLE_AUTOUPDATER)` | emitting it unconditionally | a `follow` session stops receiving updates — an ADR-0039 **reversal**, which nothing here is permitted to be |
| **CS-5b** | four-row precedence table: CLI > `project.yml` > `~/.cco` > `follow` | swapping any two levels | the corresponding row |
| **CS-5c** | M8's text contains **both** "will not initiate" and the explicit negation of "keeps a fixed version" | shortening the text | the assertion. (A text assertion is weak, and it is the only mechanical guard on a semantic the ruling **requires** be in the text) |
| **CS-6a** | after start, `share/claude/.cco-held/<cid>-<v>` exists with `nlink ≥ 2` and the **same inode** as `versions/<v>`; discrimination: the same `ln` into a non-existent directory **fails** | replacing `ln` with `cp` | the inode assertion — and ~215 MB appears per session |
| **CS-6b** | with `ln` forced to fail, `cco start` still **succeeds** and `whoami` reports `held: no` | making the failure fatal | the session does not start — *"a system that stops working is wrong"* |
| **CS-6e** 🔴 | the hold exists **in both launch modes** (CS-1b's pair, same mutation, same blind spot) | placing the `ln` inside the `tmux` arm | the **non-tmux** case only — the prune guarantee silently does not hold there |
| **CS-6c** | a `.cco-held/*` entry whose container id is absent from `docker ps` is removed at the next `cco start` | skipping the sweep | the set grows without bound, pinning inodes forever (ADR-0060's criterion 5: every new identity has a reaper) |
| **CS-6d** | the held filename contains the container id and **never** `PROJECT_NAME` | keying by project name | ADR-0047's S1 confidentiality — project names become enumerable from any session |
| **SH-1a** | unit: two acquirers of the `mkdir` mutex — the second fails; after release it succeeds | removing the mutex | the mutual-exclusion assertion |
| **SH-1b** | host (HV-5's shape): terminal 1 re-pins, terminal 2 starts inside the window ⇒ terminal 2 **starts**, and at no sampled instant is `bin/claude` absent to it | removing the re-check inside the lock | terminal 2 observes ENOENT — the ~30 s machine-wide outage |
| **SH-1c** | with the install forced to fail, `bin/claude` is byte-identical to the launcher that was there before, and the exit is still non-zero with ADR-0039's message | restoring `rm -rf` | the launcher is gone after a failed install, permanently, for every project |
| **SH-2** | request A → request B → request A: the **third** start performs **no** install | restoring the single-valued marker | an install on every alternation — the livelock, measured as parent row 16 |

---

## 8. Alternatives considered

Full option spaces, with pros and cons per option, are in the two approved analyses and are **not**
re-argued. Recorded here is only what this design **declines**, so it is not re-litigated:

| Declined | Instead | Why |
|---|---|---|
| GC-3 (A) ref equality | GC-3 (B) path-class diff | measured false positive on this machine; and it fires after every commit, training the operator to ignore it |
| GC-3 (C) build-context digest | GC-3 (B) | strictly larger; gains over (B) only in the rebase/shallow cases, which (B) answers as `unknown` |
| GC-1 (B) one warn for everyone | GC-1 (A) two-tier | a non-interactive end-user start passes silently — the exact case the roadmap says to block |
| GC-1 (C) refuse at both verbs | GC-1 (A) | CT1 becomes a `--force` workflow (D7 declined that) and CT3 — the shape FI-85's closure needed — becomes friction on the activity this design exists to support |
| GC-2 (B) a build-local prompt | GC-2 (A) | a second interactive mechanism beside ADR-0059's, needing its own duplicate tty/`ASSUME_YES` contract |
| GC-2 (C) a louder notice, no gate | GC-2 (A) | *predict, never gate* — FI-86's own named lesson |
| GC-5 (C) container label | GC-5 env (§ID-2) | redundant with `docker inspect`'s env view; and absent under `mount_socket: false` |
| harness-update-orchestration.md **H2** (per-session install root) as the default | announce + hold | ~215 MB per version per root, plus a reaper, plus leaving the security-fix stream — for immunity to a hazard the inode measurement shows the live process never had. **Kept named and reachable** for the deliberate long-run case |
| harness-update-orchestration.md **H5** (host arbitration) / **H6** (in-tree leases) | GC-4b (A) alone | both correct and premature; neither is needed once SH-1 removes the destructive window that made cross-session knowledge urgent. Revisit if HV-1 is positive |
| harness-update-orchestration.md **H7** (`minimumVersion`) as the lever | H7 as a **machine floor only** | `settings.json` is a single shared bind mount — global for the same structural reason the cco knob is |
| a mid-session watcher / a runtime refusal | announce + statusline | a surface cco does not have, and forcing means killing a live process, which the requirement forbids |
| `prompt-submit.sh` as the announcement channel | statusline + `cco whoami` | addresses the agent, not the user; spends context every prompt |
| `.dockerignore` as the bake oracle | `Dockerfile` `COPY` sources | its `*.md` pattern does not cross `/`; reading it as a path list is the resolver trap itself |
| `git status` in the staleness predicate | committed history only | fires on every self-dev session ⇒ trained ignorance. The limitation (a dirty-tree build under-describes itself) is recorded instead |

---

## 9. HV-1 — the pivot, still owed, and exactly what gets re-read

**harness-update-orchestration.md HV-1**: *does a `claude` process **ever** re-exec inside a live cco
container?* The two recorded observations were `ps lstart` artifacts (a constant **+3110 s on every
PID**; the clock-free oracle — the **difference** between two processes' `starttime` tick counts,
field 22 of `/proc/<pid>/stat` — reads **45 ticks** where a re-exec would read ~311 000). The cause
of the skew is **undetermined**; do not attribute one. Host command:

```
docker exec <cc> awk '{print $22}' /proc/1/stat /proc/$(docker exec <cc> pgrep -x claude)/stat
```
run **before and after** an update lands, comparing the **tick delta**, never `ps lstart`.

**If HV-1 ever comes back POSITIVE, this design's recommendation is RE-READ, NOT APPLIED.** The parts
that must be re-read, named now so the re-read is bounded:

1. **CS-4 / M7's text** — *"this session keeps running <running> until it restarts"* becomes a lie.
2. **The sequencing claim that no in-session watcher is needed** (§CS-4's two-surface choice).
3. **GC-4b's ruling** — option (C), in-tree leases (harness-update-orchestration.md H6), returns to
   the table, and with it H2.
4. **CS-6's sufficiency** — a hold made at start does not cover a version adopted mid-session.

**What does NOT need re-reading**, by construction: CS-2's `running` field is sourced from
`/proc/<ancestor>/exe`, not from the record, so it reports a re-exec **correctly** the day one
happens. That was a deliberate choice at design time.

**Other verifications, and which rule leans on each** (none blocks this design):

| Verification | Document | Rule that leans on it | Consequence if it goes the other way |
|---|---|---|---|
| **H1** — does `FROM claude-orchestrator:latest` inherit `cco.build-ref`? | session-execution-identity.md | LS-3's noise level for derived images (row 10) | more `unknown` warns for custom-image users. **Cannot block a start** — `unknown` is a `warn`, never a `die`, by design |
| **HV-2** — `cleanupOldVersions`' retention rule | harness-update-orchestration.md | sizes CS-6; if retention ≥ concurrency in practice, the hold is belt-and-braces | none: the hold costs zero bytes either way |
| **HV-3** — does a host `unlink` of an `mmap`ed binary `SIGBUS` on virtiofs? | harness-update-orchestration.md | whether the prune is a crash or an identity nuisance | none: CS-6 prevents it in both readings |
| **HV-5** (= session-execution-identity.md **H4**) — concurrent re-pin | harness-update-orchestration.md | SH-1b and SH-2 are its acceptance shape | it *is* the test, not a premise |
| **HV-7** — does the entrypoint's install honour Claude Code's `.update.lock`? | harness-update-orchestration.md | SH-1's residual | cco's lock is its own; add-then-swap makes the overlap harmless |

**The CT list (CT1–CT6)** is a **contribution** from the maintainer, never a certification, and it
does **not** block: GC-1(A) keys on **provenance**, not on a list. **CT3 is decisive context** —
FI-85's own closure *required* a mixed CLI × image combination to be runnable, so a policy that
blocked mixed combinations absolutely would have made the investigation whose closure is this
design's precondition impossible.

---
## 10. Implementation steps

Each step is small enough to implement and verify on its own. **Ordering is by dependency and by
independent value, not by boundary.**

🔴 **RULED 2026-09-05, at the design gate: the 13 steps land as TWO units, not one.**

| Unit | Steps | What it is | Why it is separable |
|---|---|---|---|
| **U1 — the defects** | **1 · 2 · 3 · 4** | the launcher-identity record (FI-89), the build announcement (P0), and the entrypoint repair (SH-1 + SH-2) | every one of them is a **measured defect with value independent of every ruling above**. SH-1's ~30 s machine-wide ENOENT window and SH-2's livelock are **live breakages today** — the design's own words are that SH *"should not wait on any gate and must not be traded against one"*. U1 is mergeable and verifiable **without any part of the policy existing** |
| **U2 — the policy** | **5 … 13** | the second identity field, the shared reader/classifier, §LS, §PB, §CS, and the docs/ADRs | consumes U1's record and announcement; this is what the two analyses were opened for |

⇒ **U1 goes to `/plan` first and merges on its own.** U2 follows. This does not re-order the steps —
the table below is unchanged — it declares where the seam falls.

🔴 **RULED 2026-09-07, at U2's plan gate: U2 splits again, into U2a → U2b.**

| Unit | Steps | Why it is separable |
|---|---|---|
| **U2a — the policy** | **5 · 6 · 7 · 8** | one `Dockerfile` line plus `lib/`. Every gate here runs **host-side, before the container exists**, so the hermetic suite is a sufficient oracle and the unit is accepted with **no host round-trip** |
| **U2b — the consumption** | **9 … 12** | `config/entrypoint.sh` and `config/hooks/statusline.sh` — **all of it baked**. One `cco build` and one real-container gate serve the whole unit if it lands together |

The two share **no file and no ADR** (U2a: ADR-0060 A7 + ADR-0059 A3; U2b: the new ADR-0061). Keeping
them in one unit would park §LS and §PB behind a host gate they do not need. Doing the **baked** work
first was declined: it front-loads §CS, which step 12's own justification places last because *"it is
the only step whose absence costs nothing today"*. Step **13**'s docs divide along the same seam.

| # | Step | Touches | Why here |
|---|---|---|---|
| **1** | **ID-1 + the single producer.** Extract `_cco_version()` (one implementation; `bin/cco:463-471` and `lib/cmd-whoami.sh:64-70` become callers). Repair `lib/utils.sh:318`; add `provenance=`/`repo_root=` to the marker | `lib/utils.sh`, `bin/cco`, `lib/cmd-whoami.sh` | **FI-89 first, per C1.** A measured defect fix with value independent of every gate; §6.2 cannot be acceptance-tested before it |
| **2** | **ID-2 + ID-3.** Emit `CCO_LAUNCHER_VERSION`/`_PROVENANCE`; `launched by:` in the in-session `whoami`; the no-`REPO_ROOT` and no-gate-reads-the-env lints | `lib/cmd-start.sh:2019-2036`, `lib/cmd-whoami.sh:110-128`, `tests/test_invariants.sh` | completes FI-89 |
| **3** | **P0** — the build announcement | `lib/cmd-build.sh:107` | out of scope by ruling; one line; every step below assumes it |
| **4** | **SH-1 + SH-2** — the entrypoint lock, the rename-aside, the keyed marker | `config/entrypoint.sh:253-322` | a **defect**, not a policy. It should not wait on any gate and must not be traded against one |
| **5** | **ID-4** — `ARG CCO_VERSION` + `LABEL cco.version`; the build-arg; extend `tests/test_build.sh:220-248` | `Dockerfile:88-89,232`, `lib/cmd-build.sh` | the second identity field; unblocks the end-user tier |
| **6** | **The shared reader + classifier** — `_cco_image_identity` (one `docker image inspect`), `_cco_baked_paths`, `_cco_divergence_class` → `agree\|diverge\|unknown`, plus the `COPY`-coverage lint | new helper in `lib/utils.sh` or `lib/dev.sh`, `tests/test_invariants.sh` | both boundaries consume it; building it once is what stops the same rule being specified twice |
| **7** | **LS** — wire into `cmd_start` after `docker.image` resolution and before the gate at `:2905`; same helper from `lib/cmd-new.sh`; the two-tier remedy; `--force` on both verbs | `lib/cmd-start.sh`, `lib/cmd-new.sh` | this **is** §6.2, implemented |
| **8** | **PB** — `_cco_build_tag_owned`, the tree clause, arm/end pairing, the parameterised prompt | `lib/cmd-build.sh`, `lib/utils.sh:121-156` | needs step 6's reader for `<current-ref>` |
| **9** | **CS-1..CS-3** — the container-local record; the `Claude Code` block in `whoami` | `config/entrypoint.sh`, `lib/cmd-whoami.sh` | FI-88 proposals 1–2 |
| **10** | **CS-4** — the statusline tag and M7 | `config/hooks/statusline.sh`, `lib/cmd-whoami.sh` | the announcement half of GC-4a |
| **11** | **CS-5** — `_cco_harness_updates_file` beside `_cco_claude_version_file`; `project.yml` `harness.updates`; `--harness-updates` on `start`/`new`; the emission; M8 | `lib/paths.sh:93-101`, `lib/cmd-start.sh:2019-2036`, `lib/cmd-new.sh` | the lever |
| **12** | **CS-6** — the hard-link hold, the degrade, the host-side reaper | `config/entrypoint.sh`, `lib/cmd-start.sh` (beside `_cco_running_reconcile`) | last because it is the only step whose absence costs nothing today |
| **13** | **Docs and decisions** — §6.2 shrinks to a pointer at this document; the five ADR entries (§11); `changelog.yml` entries for the three additive surfaces; `docs/users/reference/cli.md` (`--force`, `--harness-updates`, `harness.updates`); `docs/users/environment/guides/custom-environment.md:227` (what a derived image reports) | docs | **shipped-behaviour docs are rewritten at the phase that makes them true** (`documentation-lifecycle.md`) |

**Update-system classification** (per `.claude/rules/update-system.md`): `harness.updates` in
`project.yml`, `~/.cco/harness-updates`, `--harness-updates` and `--force` are **additive** — code
defaults handle absence ⇒ `changelog.yml` entries, `templates/project/base/project.yml` updated,
**no migration**. The marker's new fields and the new label are internal and rewritten on every
start/build ⇒ no migration.

🔴 **A reflexive consequence that must be in the release note**: the entrypoint changes (SH, CS-1,
CS-6) and the `cco.version` label are **baked**, so they take effect only after a `cco build`. Until
then a session runs the old entrypoint and the image reports `unknown` — which this design's own
`unknown` rule then reports. The design is, at first contact, an instance of the problem it solves.

---

## 11. Proposed ADRs

**Do not write them here.** Named, with their object and home. Their object is the policy **this**
document specifies.

| ADR | Object | Home | Trigger |
|---|---|---|---|
| **ADR-0060 Amendment A7** | The CLI↔image divergence policy: **D7's `warn` is replaced** by GC-1's two-tier outcome (developer `warn` / end user `die` + `--force`, `unknown` provenance fail-safe to end user, `unknown` **divergence** always `warn`), and the **production** boundary is added — D7 covers only `start` today. Also records the second identity field (`cco.version`) and why the two-tier structure is mechanically necessary rather than a preference | `engineering/decisions/0060-developer-execution-mode.md` | GC-1 + GC-2 |
| **ADR-0059 Amendment (A3)** | The start-time gate's coverage **extends to `cco build`**, scoped by the tag-ownership **property** and never by a verb list; the prompt string is parameterised; and **D20's always-pause does not transfer** — `cco build` pauses on `warn` only, because D20's rationale is the TUI handover. Precedent: D9 extended the same gate to `cco new` by amendment | `cli/decisions/0059-message-classification-and-the-start-warning-gate.md` | GC-2 = (A) only |
| **NEW — `environment/decisions/0061-harness-update-orchestration.md`** | What a **concurrent** session is owed while the shared harness changes: the propagation boundary (**next `claude` process start**), the announce-and-offer `note`, the two-position per-session lever and its scope, and the prune guarantee. 🔴 **Explicitly an ADR-0039 EXTENSION, never a reversal** — ADR-0039 decided *to auto-update* and nothing here disables it | `environment/decisions/` | GC-4a + GC-4c + GC-4d |
| **ADR-0039 Amendment (A1)** | **D4's marker is single-valued and shared**, and the install block's `rm -rf` of the shared launcher is a **machine-wide outage window**. Both are defects **of the ADR as written**, so the amendment belongs on it rather than on a new ADR | `environment/decisions/0039-native-claude-install.md` | GC-4b = (A) |
| **ADR-0045 Amendment** — *GC-5's home, placed here* | The running-registry marker becomes the **record of launcher identity** (`version`/`provenance`/`repo_root`, repairing the measured-dead `version=` at `lib/utils.sh:318`), and the **per-container environment** is its in-session read path — **diagnostic-only, never a gate input, and never carrying `REPO_ROOT`**. The container-label option is declined, with the one condition that would bring it back | `environment/decisions/0045-session-running-registry.md` | GC-5 (ruled in this design per C1) |

**Why ADR-0045 and not a new ADR for GC-5**: the decision refines a mechanism an existing ADR owns
(the marker and its ADR-0047 confidentiality reconciliation), which is the same reasoning that puts
GC-4b's fix on ADR-0039 rather than on the new one. ADR-0060 A7 cross-references it, because A7's
end-user tier consumes `_cco_install_provenance` and A7's testability depends on the record.

---

## 12. Risks & mitigations

| Risk | Mitigation |
|---|---|
| **Trained ignorance** — a gate that fires on every start becomes noise, which is the failure mode that makes gates worthless | The docs-only **silence** rule (LS-4a) removes the measured false positive; `unknown` **decays** (one `cco build` stamps both labels); the developer tier fires only on baked paths |
| **The `die` blocks a legitimate end-user workflow** | `--force` on `start` and `new`, named **in the message**; the tier keys on provenance, so no developer path is affected; CT3 stays reachable |
| **`unknown` fires broadly at rollout** — every pre-existing image lacks `cco.version` | `unknown` is a **`warn`**, never a `die`; the message names the one-command remedy; it self-heals on the first rebuild. Recorded in the release note (§10) |
| **Derived images** (`FROM claude-orchestrator:latest`) — H1 unmeasured | If labels inherit, a derived image reports its **base's** identity — correct for cco code, misleading for the derivation; documented at `custom-environment.md:227`. If they do not, the image reads `unknown` ⇒ a warn, never a block. ⚠ The measured `claude-orchestrator-ytdl:latest` labels=`null` datum is **ambiguous** (its base was the unlabelled image) and must not be read as evidence of non-inheritance |
| **The bake classifier drifts from the `Dockerfile`** | The `COPY`-coverage lint (LS-4c), plus the fail-safe direction: unmatched ⇒ bakes ⇒ report. The classifier is a lower bound on **silence**, never on reporting |
| **Writing into Claude Code's own tree** (`share/claude/.cco-held/`) | One dot-directory, one file per session, host-side reaper, container-id keys. Claude Code already uses the same tree for `.update.lock`. Residual: a future Claude Code cleanup could remove unknown files there — the hold is a belt, its loss is not a failure |
| **A stale install lock deadlocks every start** | The lock body carries a container id and timestamp; a lock older than the install budget is reclaimed with a log line. Claude Code's own changelog shows this is where lock designs bite (*"`claude install --force` not bypassing stale lock files"*) |
| **`cco build --no-cache` removes held links while a session is live** | Named and accepted: the running process is still safe by **inode**, and `--no-cache` is an explicit destructive act |
| **The statusline slows every render** | Two file reads (`readlink` + one `source`), no exec; `claude --version` is banned on that path by CS-2, which also makes it the wrong oracle |
| **The env channel is agent-forgeable** | ID-3: diagnostic-only, enforced by lint. Every gate runs host-side, before the container exists |
| **Two mechanisms for one pause** | There is one: `_cco_warn_gate`, parameterised. INV-WG2/WG3 already forbid a second emitter; PB-1 extends the same discipline to the gate |
| **bash 3.2** | No heredoc inside `$( )`; guard empty arrays; `_cco_have_tty` is the only interactivity test; verify with the `bash:3.2` image over the Docker socket |

---

## Appendix A — the 16-row combination table, mapped to rules

Rows are the parent analysis's; the last column is what this design does. ⚠ Row 13 is **not a
measured state** (retracted 2026-09-04): a binary swap under a live process is documented as
impossible for the TUI and prevented structurally by inode binding. The row that survives as a real
hazard is **row 14**.

| # | Combination | Ruling | This design |
|---|---|---|---|
| 1 | npm CLI · `latest` == CLI tree · shared harness | legitimate | silence (LS-5, versions agree) |
| 2 | npm CLI · ref ≠ HEAD, **docs-only** | legitimate | **silence** (LS-4a) |
| 3 | npm CLI · ref ≠ HEAD, **code diff** | deliberate-only | end-user tier ⇒ **M5 `die` + `--force`** (LS-5) |
| 4 | clone, no `--dev` · image built from that clone | legitimate (**CT1**) | build: **M1 warn + `[S/a]`** (PB-2); start: silence |
| 5 | clone, no `--dev` · foreign image | deliberate-only | **M3 warn** or **M4 unknown** (LS-3/LS-5) |
| 6 | clone `--dev` · `…-dev` from same tree · forked install | legitimate | silent everywhere (PB-2b) |
| 7 | clone `--dev` worktree A · `…-dev` from worktree B | deliberate-only (**CT2**) | **M3 warn**, one keystroke |
| 8 | npm 0.7.0 → `--dev` dispatch into the clone | legitimate | the dispatched binary is the clone ⇒ developer tier |
| 9 | `CCO_IMAGE_NAME=<arbitrary>` | already deliberate (**CT6**) | owned at build (PB-2c); at start the tier still applies |
| 10 | project-pinned `docker.image` (typically `FROM …:latest`) | legitimate, unclassifiable pending **H1** | LS-2 reads **that** image; `unknown` ⇒ warn, never a block |
| 11 | clone in a **worktree**, no `--dev` | legitimate (A5) | same as row 4 |
| 12 | image with **no** `cco.build-ref` | *must say `unknown`, never `ok`* | **M4** (LS-3) — the equality test never compares two `unknown`s |
| 13 | binary swapped mid-session | 🔴 **retracted** — not a measured state | CS-2 reports it **correctly** if HV-1 ever makes it real |
| 14 | **the running version pruned** | illegitimate — **the only confirmed hazard** | **CS-6** makes it impossible for zero bytes; degrade ⇒ M9 |
| 15 | two sessions, different harness intents, one global knob | a named structural gap | **CS-5** — the lever gives *"pin this one long session"* its first spelling |
| 16 | **concurrent entrypoint re-pin** | illegitimate | **SH-1 + SH-2** |

## Appendix B — the classification matrix

| Tier ↓ / Label state → | both labels present, resolvable | ref unresolvable / commit unreachable | label absent |
|---|---|---|---|
| **Developer** (`clone`) | diff bakes ⇒ **M3 warn**; docs-only ⇒ **silence** | **M4 warn** (`unknown`) | **M4 warn** |
| **End user** (`npm`/`brew`/`unknown`) | versions equal ⇒ **silence**; differ ⇒ **M5 die + `--force`** | n/a — the end-user tier does not use the build ref | **M4 warn** |

## Appendix C — what the enumerations cannot see

| Enumeration | Cannot see |
|---|---|
| `_cco_baked_paths()` (from `Dockerfile` `COPY`) | uncommitted working-tree changes · build-args (`CLAUDE_CODE_VERSION`, `MCP_PACKAGES`, `SETUP_BUILD_SCRIPT_CONTENT`) · network content (`npm install -g …@latest`) · a path that enters the context but is never `COPY`ed (correctly classed no-bake) |
| `git diff --name-only <sha>..HEAD` | the working tree. `docker build` bakes the tree, the label names a **commit** ⇒ **the label is a lower bound on identity** |
| the CT list (CT1–CT6) | itself — a named list is a lower bound; §5.2 measured 6 named vs 113 found, 2 invisible to the prescribed command because they reached the path through a **resolver** |
| `docker ps` in-session | every container but this one (proxy-scoped) — which is why no rule asks a session to enumerate its peers |

---

## § Relevant files

**Code seams** (repo-relative, cited, not invented)

- `bin/cco` — `:20-27` REPO_ROOT · `:44` IMAGE_NAME · `:141-302` the dev block · `:279`/`:284` the dev image mapping · **`:300` the clone `note`** (unchanged, PB-4) · `:463-471` `_cco_print_version` (becomes a caller of the single producer)
- `lib/cmd-build.sh` — `:25-37` `_cco_build_ref` · `:39-164` `cmd_build`, which **never arms a capture and never calls `_cco_warn_gate`** · `:86-95` the `--no-cache` reset · **`:107` the mute announcement** (P0) · `:117` the build-arg · `:120` `--claude-version` · **`:163` `docker build … -t "$IMAGE_NAME" "$REPO_ROOT"`** · `:164` the mute success
- `lib/cmd-start.sh` — `:1549` `check_image` (before the image is resolved) · `:1576-1578` one session per project · `:1589-1605` the `docker.image` resolution (**LS-2's subject**) · `:1782-1783` pre-create · `:1998-2001` container name + `cco.project` label · **`:2019-2026` the per-container `CLAUDE_CODE_VERSION` seam** · `:2028-2036` per-project env · `:2241-2244` the two `rw` binds of the shared install · **`:2905-2917` the ADR-0059 gate, armed for start only** · `:2932`/`:2935` the registry lifecycle
- `lib/utils.sh` — `:65-67` `_cco_have_tty` · **`:121-156` `_cco_warn_gate` + the tty/`CCO_ASSUME_YES` contract** · `:279-347` the running registry · **`:318` the dead `CCO_VERSION` field** · `:388-397` `check_image`, the repo's **only** `docker image inspect`
- `lib/paths.sh` — `:69-78` `_cco_claude_install_dir` · `:93-101` the machine-global `claude-version` knob · **`:580-589` `_cco_install_provenance`** (`-e` at `:587` — a worktree reports `clone`) · `:766-773` `_cco_apply_dev_sandbox` (the shipped seam that already forks the install root)
- `lib/colors.sh` — `:47-48` `note` · `:58-59` `warn` · `:91-97` `_cco_warn_capture_begin` (idempotent) · `:301-307` `_cco_warn_capture_end` (destroys) · `:310` `die` · `:316` `refuse`
- `config/entrypoint.sh` — `:253-322` the install/re-pin block (`:264-265` shared launcher + marker, **`:305-307` the `rm -rf`**, `:309-310` the network install, `:321` the hand-off to the auto-updater) · **`:331-341` the launch branch — TWO sites**, measured 2026-09-05: `:334` (`tmux new-session`, a **child**, not an `exec`) and `:340` (`exec gosu claude claude …`). ⚠ The analyses' *"`:334` is the only place cco execs `claude`"* is **corrected here**: it is one of two arms of an `if`/`else`. **No supervisor** stands: nothing restarts `claude` on either arm
- `lib/cmd-whoami.sh` — `:54` the host-only branch · `:64-76` the CLI identity block · **`:110-128` the in-session block**, which reports `image built from:` and **nothing** about the harness or the launcher
- `config/hooks/statusline.sh` — the `AUTH_TAG` precedent and the <100 ms budget
- `Dockerfile` — `:88-89` `ARG`/`ENV CLAUDE_CODE_VERSION` · `:172-235` the `COPY` set (LS-4's oracle) · `:222` `/opt/cco/BUILD` · `:232` `LABEL cco.build-ref`

**Decisions this design amends or extends**

- `../../engineering/decisions/0060-developer-execution-mode.md` — **D7** is what GC-1/GC-2 amend; A5 (the worktree probe), A6
- `../../cli/decisions/0059-message-classification-and-the-start-warning-gate.md` — **D1** (every `warn` gates the launch), **D2** (four levels + the corollary), D7 (gate placement), **D9** (extended by amendment — the precedent), D11, **A2/D20** (the pause is a property of the run), **D23**
- `../decisions/0039-native-claude-install.md` — D1-D5; the territory every §CS/§SH remedy **extends, never reverses**
- `../decisions/0045-session-running-registry.md` — the registry + the ADR-0047 reconciliation that puts it out of a session's reach
- `../../engineering/design/packaging-distribution.md` §4 — the tag/repository orthogonality sentence
- `../../engineering/design/dev-execution-mode.md` — §4 image identity; §6.1/6.2/6.3; **§6.2 is the slot this document replaces**
- `../../improvements.md` — FI-86, FI-87, FI-88 (property 2 **retracted**), FI-89
- `../../roadmap.md` — *"Before wave 2 — session execution identity & concurrency"*. **If roadmap and analysis disagree, the roadmap wins on status and the analysis wins on rationale.**
- ⚠ **Deliberately not read as a source of what to build**: `../../engineering/analysis/dev-execution-mode-decisions.md` — historical, useful only for *why* an alternative was rejected

**Docs and tests**

- `CONTRIBUTING.md:52-56` — **CT1**, the named legitimate mixed workflow, endorsed by ADR-0060 D7
- `tests/test_dev_protection.sh:18`, `tests/test_dev_mode.sh:19` — §6.2 explicitly **not** asserted (these lines change with step 7)
- `tests/test_dev_mode.sh:610-667` — `CCO_IMAGE_NAME` explicit-wins (CT6's coverage; PB-2c leans on it)
- `tests/test_build.sh:220-248` — the label's `Dockerfile`-shape assertions (extended by step 5, not duplicated)
