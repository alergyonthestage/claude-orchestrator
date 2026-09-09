# ADR 0060 — Developer execution mode: `--dev`, a forked image identity, and a shared configuration protected by snapshots

**Status**: Accepted (2026-08-31)
**Deciders**: maintainer + design session (three decision rounds, 2026-08-31)
**Context docs**:
[`../analysis/dev-execution-mode.md`](../analysis/dev-execution-mode.md) (approved analysis,
2026-08-27) ·
[`../analysis/dev-execution-mode-decisions.md`](../analysis/dev-execution-mode-decisions.md)
(the decision clinic — the option space, the measurements, and what each ruling rejected) ·
[`../design/dev-execution-mode.md`](../design/dev-execution-mode.md) (the *how*)
**Related ADRs**: **0052 §7** (the `--dev-sandbox` this supersedes in part, and its WS-6
*"CONFIG stays shared"* annotation — **upheld here, for a different reason**) · **0037**
(npm packaging; `package.json` is the version SSOT) · **0045** (running registry — the orphan
class this must not add to) · **0047 / 0049** (the privilege boundary and `:ro` mounts that make
project config host-resolved) · **0059** (message classification — which producer level a
divergence belongs to)
**Supersedes in part**: ADR-0052 §7's flag surface. `--dev-sandbox` / `--dev-sandbox-seed`
become aliases; the isolation they perform is unchanged and is now one half of a larger identity.

---

## Context

On 2026-08-27 the maintainer ran `cco build` from the **npm-distributed CLI** instead of the
clone's `./bin/cco` — the third instance of the FI-16 class (2026-07-15, 2026-07-16, this one).
`--dev-sandbox` had shipped in ADR-0052 §7 and was believed to cover it. It does not, and the
approved analysis measured why. Three facts bound every decision below; all are cited in full in
the analysis and are **not** restated here:

- **M1** — the **image tag is the code identity of the in-session cco**. `Dockerfile:201-211`
  bakes `bin/` + `lib/` into `/opt/cco` and a normal session mounts no host `lib/`; `IMAGE_NAME`
  is hardcoded with no override, so both binaries tag **one global image** and overwrite each
  other. `--dev-sandbox` isolates STATE/DATA/CACHE — the half that does *not* decide which code
  runs.
- **M2** — **the clone has no name on PATH.** `which -a cco` printed one path twice (a duplicated
  PATH entry, not two installs). Coexistence is a state **to create**; nothing today can be
  "detected and warned about".
- **M3** — **the version gate is dormant, not bypassed.** Both binaries are `0.6.0`, both
  `CCO_INDEX_VERSION=2`, both max migration `017`, across 148 commits ⇒ `cco --version` is a
  **non-discriminating oracle** and no acceptance test may rest on it.

The direction gate had already ruled (analysis §11.0) that **both CLIs stay installed** and that
the identity oracle ships first — delivered as A11 (`cco whoami` host branch + `LABEL
cco.build-ref`).

## Decision

Ship a **developer execution mode** that is one mode of one binary: it forks the code identity
(the image) and the internal buckets, **shares the configuration**, and protects that shared
configuration with an automatic, restorable snapshot.

### D1 — `--dev` is the primitive; dispatch is a sub-case of it, not a second design

`--dev` is implemented **once, in `bin/cco`** — the same file in both copies of the code. When
`REPO_ROOT` already is the dev clone, the flag engages the dev identity directly. When it is not
(the published binary), the binary resolves the dev target and `exec`s into it, after which the
branch above runs in the clone.

⭐ **The published binary's only dev-mode responsibility is to resolve and hand off.** Every dev
*semantic* lives in the target, which is always the newest code — so a `0.7.0` published binary
can drive a dev clone of any future version. That forward-compatibility is the property that
decided D1 and it is the one a second shim binary cannot provide.

`cco-dev` is therefore a shell alias (`alias cco-dev='cco --dev'`), not a shipped file — which
also removes the packaging trap a shipped shim would have carried (`package.json` `files` lists
`"bin/cco"`, not `"bin/"`, while `Dockerfile:201` does `COPY bin/`, and
`scripts/check-pack-hygiene.sh` is a denylist that would not have caught the omission).

**Bootstrapping**: A10 sits in Block A, which ships `0.7.0`, so the release carrying the
dispatcher is **this block's own deliverable**. Until it ships the clone is invoked by path,
exactly as today.

### D2 — The dev identity is: internal buckets + the image. Configuration is **not** in it

| Namespace | In the dev identity? | Why |
|---|---|---|
| STATE / DATA / CACHE | **yes** — unchanged from ADR-0052 §7 | already shipped and correct |
| **the image** | **yes** — new | M1: it is the code identity of the in-session cco |
| global CONFIG `~/.cco` | **no** | see D4 |
| project config `<repo>/.cco` | **no** | see D4 |
| container / network names | **no** — deferred to **B2** | the collision they would prevent is a **legible Docker refusal** today, not corruption; B2 (`cco attach`) owns that namespace |

### D3 — The image identity forks on the **repository name**, not the tag

`_cco_dev_image "<image>"` appends `-dev` to the repository part and keeps the tag:
`claude-orchestrator:latest` → `claude-orchestrator-dev:latest`. It is applied to the default and
**after** `project.yml`'s `docker.image` is resolved, so a project pin is mapped too and the
**committed file is never touched** — dev mode must not require a config change, because
`project.yml` is shared with the team.

⭐ Forking the repository rather than the tag leaves the **tag axis completely free**, so
[`../design/packaging-distribution.md`](../design/packaging-distribution.md) §4's deferred
`:<package.version>` refinement applies unchanged to both repositories. The two axes are
**orthogonal**; §4 needs a clarifying sentence, not a reservation. It also leaves
`FROM claude-orchestrator:latest` in the user-facing custom-image guide untouched.

When the mapped image does not exist, `check_image` **dies**, naming both images and the two ways
out. A fallback to the unmapped image would run **published code in a dev session** — the original
incident, with a warning on top.

### D4 — Configuration is shared, and protected by an unconditional snapshot

⭐ **Configuration is the test's input, not its target.** A dev run against a different
configuration is not testing the user's setup. Both earlier rounds of the clinic weighed *how
cheap is it to isolate* without asking *whether isolating serves the mode's purpose*; it does not.
This upholds ADR-0052 §7's WS-6 call — **for a different and stronger reason than WS-6 gave**.

What dev mode protects is therefore not the location of the configuration but the survival of a
**bad write** to it:

1. **An unconditional, git-based snapshot** of the real `~/.cco`, taken at the start of every
   dev-mode run when the tree has changed since the last one. Unconditional, because a **named
   list of config-writing verbs is a lower bound** — a class this repo has paid for four times.
2. **In a separate `GIT_DIR`**, never `~/.cco/.git`. `cco config save`'s contract is explicit —
   *"Explicit and manual: cco never auto-commits"* — and an automatic commit into that history
   would break it and pollute `cco config history`. The store lives under the **dev root**, as a
   sibling of the three redirected buckets (design §5.0 — *not* inside `state/`, which the one-shot
   seed copies over), so it is reaped with the dev environment; and it is **structurally
   unpushable**: `_config_push` operates on `$cfg/.git` and cannot see it.
3. **Complete, not allowlisted.** The snapshot stages everything (`git add -A` against its own
   store), because `_CONFIG_ALLOWLIST` omits `access.yml` and `claude-version` — exactly the two
   members with no other recovery path. A *publish* save wants a curated subset; a *safety*
   snapshot wants the whole tree. Different scopes, deliberately.
4. 🔴 **A failed snapshot is fatal** (amended 2026-09-01, maintainer's ruling). The step is
   **unconditional** — it runs at every `--dev` engage, before the verb — and if it cannot be taken
   the run **dies**: the mode's safety property could not be established, so it must not proceed.
   This departs deliberately from `_cco_dev_sandbox_seed`'s `warn`, and the distinction is the point:
   a partial seed is a convenience, a missing restore point **is** the protection. An absent `~/.cco`
   is a **no-op**, not a failure — there is nothing to protect.
5. **Secrets are excluded.** `~/.cco/secrets.env` and the known secret patterns stay out, so no
   secret material is duplicated to a second location on disk. ⚠ The accepted cost, stated rather
   than hidden: `lib/migrate.sh:382` (`cp "$f" "$cfg/secrets.env"`) is a measured writer, so a
   broken dev migration can clobber `secrets.env` **irrecoverably**. Documented, not silent.
6. **A restore verb, which does not exist today.** Measured: `cco config` offers
   `save · status · history · push · pull · validate` and **no restore**. It lands as
   `cco dev restore`, because the store is dev-mode state, not `~/.cco`'s curated history.
7. **Project config is not relocated either.** Reads are shared in both modes — that is the point.
   Relocating it was priced and rejected: it is composed inline at ~64 sites across 16 files (a
   resolver exists, `_resolve_project_cco_dir`, with **2 callers**) and it **rides the repo mount**
   (`_compose_vol "${repo_path}" "/workspace/${repo_name}"`), so moving it is a mount-topology
   change (ADR-0047/0049). No `--allow-project-writes` gate is introduced.
8. 🔴 **`<repo>/.cco` is guarded, not snapshotted** (added 2026-09-01, after the maintainer asked what
   protects project config — the answer as first drafted was **nothing**). The snapshot's work-tree is
   `~/.cco` alone; project config is protected by **the user's own repo git**, which is complete only
   when the tree is versioned and clean. ⚠ The earlier claim that a project write was *"recoverable
   without any mechanism"* was **overstated**: it holds for a committed, clean tree in a git repo, and
   fails for **uncommitted** changes, a **never-committed or gitignored** `.cco`, and a repo that
   **is not git** — a supported case (`lib/cmd-project-save.sh:452`).

   ⇒ Under `--dev`, a writer that can **destroy uncommitted content** **refuses** when `<repo>/.cco`
   is not restorable. ⭐ **The criterion is the ruling, not the list**: a writer whose only effect is a
   *commit* is exempt, because a commit is revertable by construction — which is why **`cco project
   save` is exempt and must be**, since it only acts on a dirty `.cco` and a dirty-check would make it
   permanently untestable in dev mode. Classify a future writer by the criterion.

   ⚠ **Why not a second snapshot store**: for the committed case it would duplicate a protection that
   already exists, and it cannot be taken unconditionally — project config has **no choke point**
   (the ~64 inline sites above), so a store would be anchored on the same list while adding a
   per-project reaper. Refusing where git cannot help is the smaller and more honest instrument. The
   option that removes the list entirely — routing those ~64 sites through the resolver — is recorded
   as its own future unit, not silent debt.
9. **`project.dev.yml`** — optional, gitignored, and deliberately **`project.yml`-only**. What
   legitimately varies per mode is runtime wiring (the image, a port, a network) and it all lives
   there; the rest of `<repo>/.cco` is *the content under test*. ⚠ Identity fields are **not**
   overridable: `project.yml`'s `name:` keys the index, the per-project scoping (ADR-0051) and the
   provenance records.

### D5 — The one class a remedy cannot cover routes to a fixture

With CONFIG shared and STATE sandboxed, `_run_migrations` runs **target-shared /
marker-sandboxed**: a dev-run migration mutates the real `~/.cco/.claude` and records that it ran
in a bucket the published binary never reads, so the published binary **runs it again**. A restore
puts the files back and leaves the bookkeeping wrong.

⇒ Under `--dev`, migrations whose target is the real CONFIG **refuse** unless an isolated config
dir is in use — two call sites (`lib/update.sh:138`, `lib/cmd-init.sh:268`). The refusal names the
escape. Accordingly `CCO_CONFIG_HOME` is **built as a resolver seam and left disengaged**: `--dev`
never sets it; the dev tooling and the developer do.

### D6 — The mode is the **context**, not a flag on every verb

`cco --dev clean` cleans the dev environment; `cco clean` cleans the real one. No verb grows a
`--dev` variant and nothing is documented twice. Four verbs, four responsibilities:

| Verb | Owns |
|---|---|
| `whoami` | **who am I** — identity (A11, extended with the active environment) |
| `doctor` | **is anything wrong** — diagnose. ⚠ **Out of scope here**: user-facing, independently useful, and its own roadmap entry |
| `clean` | **remove what cco created** — scoped to the active environment, plus `--images` |
| `dev` | **manage dev environments** — `seed · reset · list · restore`, and the fixtures |

### D7 — Fail loud at both boundaries

- **In-container**: `--dev` **refuses** (exit 2), naming the host — the precedent is `bin/cco:128`.
  The existing silent swallow of `--dev-sandbox` (accepted, stripped, ignored) is fixed in the same
  change: a flag that does nothing is the false-success shape this repo keeps an audit of.
- **CLI ↔ image divergence**: `cco start` **warns** (does not refuse) when the image's
  `cco.build-ref` label differs from the CLI's own tree. Warn, because the divergence is often
  intended and ADR-0059's taxonomy puts an accepted divergence the user can act on at `warn`. It
  closes the second of A11's three deliberate residues, and it is the **only** cover for a project
  that pins `docker.image`, which the tag mapping does not reach.
- 🔴 **Clone provenance without `--dev`** (added 2026-09-01, after the maintainer asked whether running
  `./bin/cco` from the clone engages the mode — **it does not, and nothing in the design said so**).
  Running the clone without the flag is the **mirror of the incident**: it tags the real image with
  clone code. Ruled: **detect and `note`** — not an auto-engage (building the real image from the
  clone is a legitimate, `CONTRIBUTING.md`-documented action, and inferring the mode from where the
  binary lives would make it implicit, against D6) and not a refusal (a false positive must cost only
  a line of stderr). Unrated, on every invocation, with the precedent that settles it: the existing
  `--dev-sandbox` banner is a `note` on every run for exactly this reason.
- **Legacy flags**: `--dev-sandbox` / `--dev-sandbox-seed` become aliases of `--dev` /
  `cco dev seed`, each emitting a superseded note. ⚠ This is a behaviour change to a documented
  flag (`docs/users/reference/cli.md` §3.34), accepted deliberately: it removes a half-identity
  rather than perpetuating two modes that isolate different things.

### D8 — Staged delivery

**A10.1 — identity**: `--dev` + the dispatcher contract · `_cco_dev_image` at its two application
points · the in-container refusal · a `--` terminator fix (measured: `grep -n '"--")' lib/*.sh
bin/cco` returns **zero** hits, and a flag that changes which *binary* executes must not inherit
that) · the legacy aliases. After A10.1 a dev run **cannot overwrite the real image** — the
incident is closed and verifiable with no new verb.

**A10.2 — protection and tooling**: the snapshot store · `cco dev restore|list|reset|seed` · the
migration routing · the fixtures · `clean` environment-scoping and `--images`.

## Alternatives considered and rejected

The full option space, with pros and cons per option, is in the decision clinic; recorded here is
only what was rejected and why, so it is not re-litigated.

- **A second shim binary `bin/cco-dev`** — bound to whichever clone owns the PATH symlink, so the
  worktree-per-agent workflow this project mandates needs one name per worktree; forces a
  `package.json` `files` and `.dockerignore` ruling; and makes every future verb documentable
  twice. Its only real advantage was working before an npm release, worth weeks of Block A.
- **A sourced profile (`activate.sh` / direnv shape)** — prior art exists in
  `scripts/cco-sandbox-e2e.sh`, whose own header names the trap: the state is **active but
  invisible**. Rejected as the shape most likely to produce the next incident.
- **Forking CONFIG** (a `CCO_CONFIG_HOME` engaged by `--dev`) — costs only 3 code sites, and was
  recommended in the clinic's round 2 before being refused: it isolates the test's *input*, so a
  dev run would no longer test the user's configuration.
- **Relocating project config**, whole-tree overlay or otherwise — priced at ~64 inline sites and
  a mount-topology change, against a tree that is already versioned.
- **`:dev` as an image tag** — occupies the tag axis that `packaging-distribution.md` §4 has
  reserved for `:<package.version>`.
- **A snapshot triggered by a list of config-writing verbs** — a named list is a lower bound.
- **A `cco dev snapshot`/`restore` pair for *mutated* dev state** — YAGNI: reset + re-seed is
  already the re-iteration loop, because the restore source is the real config, which nothing in
  dev mode may destroy unnoticed.
- **`cco doctor` inside A10** — a new user-facing verb (the surface would go 25 → 27 in one step)
  inside a maintainer-tooling unit; it is independently useful and gets its own entry.

## Consequences

- **For a user: nothing changes.** No default moves — `IMAGE_NAME` still resolves to
  `claude-orchestrator:latest`, `~/.cco` and `<repo>/.cco` stay where they are, and `project.yml`
  is never rewritten. The one new user-perceivable surface is the `cco start` divergence **warning**
  (D7), which fires only when the image and the CLI genuinely disagree.
- **For a developer**: `cco --dev <verb>` from any cwd; a dev build can no longer overwrite the
  image a real session uses; the real configuration is what is under test, with a restore point
  behind every run.
- **A new orphan class is created and reaped in the same design**: a dev image is gigabytes, and
  `clean --images` + `cco dev reset` are what discharge the obligation. ADR-0045's running registry
  is the precedent for not shipping an identity without a reaper.
- ⚠ **Both stages are baked**: each takes a real `cco build` in its acceptance lane. In-session
  `docker run` returns rc 0 with **empty stdout** (FI-82), so `docker image inspect` — and the
  `cco.build-ref` label A11 shipped — is the only identity channel that works from a session.
- ⚠ **A named sequencing obligation**: A10's image axis, **B1** (`cco build` inside `cco update`)
  and **B2** (container naming) touch one namespace. D3's orthogonality sentence in
  `packaging-distribution.md` §4 is what B1 and B2 inherit instead of rediscovering it.
- **Unrepaired, deliberately**: a broken dev migration can clobber `~/.cco/secrets.env` (D4.5);
  `cco project save` in dev mode commits into the user's repo — recoverable but noisy, and it is the
  one writer D4.8's guard deliberately exempts; and M3's dormant version gate stays dormant — nothing
  here wakes it.
- ⚠ **The project-writer list is a lower bound and was shown to be one within a single session**:
  round 3 of the clinic named four, and a re-grep found a fifth (`cco project add`). The design
  records the enumeration command so the list is auditable rather than inherited.

---

## Amendments

> A1–A4 are the four amendments taken at the **approval gate** (2026-09-01) and folded
> directly into the decisions above, each marked in place: the fatal snapshot (**D4.4**),
> the dev-root layout (design §5.0), the `<repo>/.cco` guard (**D4.8**), and the
> clone-without-`--dev` note (**D7** / design §6.3). A5 below is the first amendment taken
> **after** implementation began; it is recorded here rather than in place because it
> corrects a premise the original text asserted. A6 came out of A10.2's implementation and
> narrows **D5** where the original text was silent. A7 is the first that **replaces** a
> decision rather than correcting or narrowing one: **D7**'s launch-boundary ruling is superseded by
> a two-tier outcome, and the production boundary D7 never reached is added.

### A5 — 2026-09-01: the clone probe tests existence, not directory-ness — §6.3's note was blind in a worktree

Raised by the **implementation** of A10.1 and confirmed by measurement before the ruling.

**The defect.** `_cco_install_provenance` (`lib/paths.sh`) classified `clone` on
`[[ -d "$REPO_ROOT/.git" ]]`. A git **worktree's `.git` is a regular file** — a gitfile
holding `gitdir: <path>` — so every worktree classified `unknown`, and **D7 / §6.3's
clone-without-`--dev` note never fired there**. Measured, on this repository:

| `$REPO_ROOT` | `.git` | before | note |
|---|---|---|---|
| the main checkout | directory | `clone` | emitted |
| a `git worktree` of it | regular file | `unknown` | **silent** |
| `/opt/cco` (baked into the image) | absent | `unknown` | silent |

**Why it matters more here than the shape suggests.** The note exists to catch clone code
about to tag the real image — *the mirror of the incident*. `rules/git-practices.md` makes
**one worktree per agent** the default for concurrent development, so the safety net was
absent in precisely the workflow this project mandates for itself.

**What the original text got right, and what it missed.** §6.3 already examined the
`-d` condition — but only to argue the note *cannot* fire inside a session, which the
table above confirms is still true (`/opt/cco` carries no `.git`; `.dockerignore`
excludes it). It also enumerated one **false positive**, a tarball or git-based install
carrying a `.git/`. The **false negative** was never named.

**Decision** (maintainer, 2026-09-01): probe for **existence** — `[[ -e … ]]`. A worktree
of a clone **is** a clone, so this is a correction of the classifier, not a widening of it.
`-e` follows symlinks, so a dangling `.git` link stays `unknown` and the resolver remains
fail-safe.

**Consequences, all three consumers named rather than only the one that motivated it:**

- **§6.3's note** now fires from a worktree. The reason for the change.
- **`cco whoami`'s `provenance`** renders `clone` instead of `unknown` for a worktree.
  User-perceivable, and the reason this needed a maintainer's ruling rather than an
  implementer's judgement. No existing test asserted the old value — measured: the
  `unknown` case in `tests/test_whoami.sh` is a *plain non-git directory*, which has no
  `.git` at all and is unaffected.
- **`cco update`'s engine-update hint** (`_cco_engine_update_hint`, ADR-0037 D8) now
  offers a worktree the clone hint — `git -C "$REPO_ROOT" pull && cco update` — where it
  previously stayed silent. ⚠ **Accepted, and stated rather than hidden**: in a worktree on
  a feature branch that has no upstream, that `pull` will fail. The hint is diagnostic and
  the silence it replaces was itself a symptom of the misclassification, so a hint that can
  be wrong beats advice withheld because the tool did not know what it was looking at.

### A6 — 2026-09-03: D5's refusal covers `cco init` too, and dev mode cannot bootstrap a machine

Raised while implementing A10.2's migration routing, and **the intuitive reading was measured
wrong before the ruling** rather than after.

**What the original text left open.** D5 names two call sites, `lib/update.sh:138` and
`lib/cmd-init.sh:268`, and says migrations targeting the real CONFIG refuse under `--dev`. It never
says what happens when there is **no configuration yet** — a developer bootstrapping a fresh machine.
The tempting reading is that a fresh install has nothing to corrupt and should be exempt.

**The measurement that inverts it.** `_cco_global_meta` resolves to
`$(_cco_state_dir)/global/update/meta` — **STATE**, which `--dev` sandboxes; the configuration it
records a schema for is **CONFIG**, which `--dev` shares. So under `cco --dev init` on a fresh machine
the config is created in the **real** `~/.cco` while the marker says *"schema current"* only inside
the sandbox. The published binary then sees schema **0** against an already-current config and
re-runs the entire migration chain over it. The fresh case is therefore the **worst** instance of the
divergence D5 describes, not an exception to it.

**A second defect, in the placement D5's own text implies.** `:268` sits inside
`_cco_init_ensure_global`, ~70 lines **after** `rm -rf "$gclaude"` (`lib/cmd-init.sh:196-199`, the
`--force` reset hatch). A refusal at the named line would fire **after** the user's real global config
had already been deleted — a guard that destroys what it exists to protect. ⇒ **The check belongs
where the function decides to write, ahead of the delete**, not at the migration call.

**Decision** (maintainer, 2026-09-03): refuse at **both** flows — fresh config and `--force` alike —
with **no fresh-vs-force distinction in the condition**, and name **two** ways out: `cco init`
**without** `--dev` for a real machine (a one-time act that belongs to the real binary), and
`cco dev config new` + `CCO_CONFIG_HOME` for a throwaway environment.

**Consequence, accepted and stated rather than hidden**: **dev mode cannot bootstrap a machine.**
Recorded in `CONTRIBUTING.md`, not only in the refusal. The alternative that would lift it — writing
the marker into the real STATE as well — was rejected: it would introduce the only dev-mode writer
that touches real STATE, breaching the sandbox boundary at exactly the point D5 exists to defend.

### A7 — 2026-09-05: D7's launch warning becomes a two-tier outcome, and the production boundary it never covered is added

> **Dates in this amendment.** The two-tier decision below was ruled at the design gate on **2026-09-05**, which is this amendment's date by the convention A5 and A6 follow (the date is the decision's, not the writing's). Two narrower rulings taken at U2a's **implementation** gate on **2026-09-08** are folded in and carry that date **inline** where they appear: §6.1's open reason set, and `--dry-run`'s exemption from the `die`.

Raised by the two approved analyses that reopened D7's second bullet (FI-86, FI-87, FI-89) and ruled
at the design gate of
[`session-execution-identity.md`](../../environment/design/session-execution-identity.md), which owns
the rules and is not restated here. The decision being replaced is **D7's**, which is why the
amendment is on this ADR.

**What D7 ruled, and the four things measurement then showed it could not do.** Its second bullet
gave one outcome — `cco start` **warns** when the image's `cco.build-ref` differs from the CLI's own
tree — at one boundary.

- **The predicate fires when nothing is owed.** A ref comparison calls every commit a divergence. On
  the tree the design was written on, HEAD was **8 commits** past the image's label and every one of
  them touched documentation only: the image was byte-for-byte correct and D7's rule would have
  warned anyway. A gate that fires after every commit is one the operator learns to answer without
  reading it.
- **The audience that cannot act on a warning is the one that receives it.** A developer reads
  `cco build` and rebuilds; an end user has no checkout, and a non-interactive start passes the
  warning silently while the session runs a release-old orchestrator.
- **The boundary that makes the mistake is not covered.** D7 governs `start`. The verb that *writes*
  the shared tag is `cco build`, and `cmd_build` armed no capture and called no gate at all — in
  FI-87's observed run the prompt appeared only because two unrelated config-hygiene warnings
  happened to be present. A gate that fires only when something else is wrong is not a gate.
- **D7's own claim about pinned images was not true as implemented.** It calls the rule *"the only
  cover for a project that pins `docker.image`"*; `check_image` runs **before** `docker.image` is
  resolved, so the pinned image was never the one checked. The claim holds only once the check keys
  on the resolved image (design §LS-2), which it now does.

**Why two tiers are mechanically necessary and not a preference.** An npm or brew `REPO_ROOT` has
**no `.git`**, so `_cco_build_ref` returns the literal `unknown` there and the path-class diff is
**structurally uncomputable** for an end user. With one oracle the end-user half of any policy is an
**unreachable guard**. So the image gains a **second identity field**, `cco.version` (design §ID-4):
`ARG CCO_VERSION` + `LABEL cco.version` in the final stage, valued from the **single producer**
`_cco_version()` and never a second reader of `package.json`. It is a **coarse** oracle — it discriminates
*across* releases and not within one, exactly as **M3** recorded of `cco --version` — which is right
for the audience that only ever moves between releases and useless for the developer who moves
between commits. ⇒ **two audiences, two oracles, each the one that discriminates for its audience.**

⚠ A **label, never a tag**: D3 forks the image on the **repository** axis and
`packaging-distribution.md` §4 reserves the tag axis for the deferred `:<package.version>`. Putting
version identity in a tag would collide with both.

**Decision** (maintainer, 2026-09-05, at the design gate). D7's second bullet is replaced by:

| Tier | Selected by | Oracle | Divergence | Outcome |
|---|---|---|---|---|
| Developer | provenance `clone` (a worktree included, **A5**) | `cco.build-ref` + a path-class diff over what the `Dockerfile` `COPY`s | code | **`warn`** — gates through ADR-0059's pause, one keystroke |
| Developer | as above | as above | documentation only | **silence** — a delta that changes no byte of the image owes no rebuild |
| End user | provenance `npm`, `brew`, or **`unknown`** | `cco.version` | version | **`die`** (exit 1), escape `--force` |
| Either | any | either | unresolvable | **`warn`** — never `die`, never silence |

- **`unknown` provenance fails safe to the end-user tier.** An installation cco cannot classify is
  not one to hand the developer's silent-on-documentation treatment to.
- **`unknown` is never equal to anything, including itself.** Both oracles are fail-safe and return
  the literal `unknown`; a string compare would read `unknown == unknown` as **agreement** and pass a
  session running a wholly foreign image. A policy that reads a missing answer as agreement is a
  false success.
- **The set of reasons a check lands on `unknown` is OPEN, not a closed pair** (design §6.1, ruled
  2026-09-08). Five routes reach it and each owes its own sentence, because a reason that
  misdescribes what was observed sends the reader looking in the wrong place. One of them changes an
  outcome rather than only a text: **this cco cannot resolve its own version**. Without it an
  end-user-tier session whose CLI cannot state its version compares `"" != "<label>"` and **dies** —
  a false **failure**, the exact mirror of the false **success** above.
- **`die` (exit 1), not `refuse` (exit 2).** Exit 2 is the access-boundary class's — *retry with
  wider access, or on the host* (ADR-0043) — and a divergence refusal is not an access decision.
- **`--force` is the only escape, and `CCO_ASSUME_YES` is not one.** `CCO_ASSUME_YES` answers a
  prompt; the refusal is not a prompt. `--force` announces itself as a `note`, so an override is
  visible in the pause list rather than indistinguishable from a guard that never fired.
- **`--dry-run` evaluates, prints and does not gate**, and since 2026-09-08 that explicitly includes
  the `die`: the inspection path emits the refusal's **verbatim text** as a `warn` and exits 0, while
  the real launch still dies. The check sits ~1200 lines before the compose is generated, so a `die`
  there would leave the inspection with **no output at all** — for precisely the end user with a
  stale image and the most reason to look. `check_image` already exempts `--dry-run`, so this extends
  an existing precedent rather than opening a softer path; `--force` remains the only escape,
  because `--dry-run` launches nothing.

**The production boundary D7 never had.** `cco build` gains the same pause, scoped by a **property
and never a verb list**: *this invocation writes tag T, and T is not the tag this CLI's environment
owns*. Only an invocation that writes a tag can have that property, so when `cco update` grows a call
to `cco build` the gate travels with the **act**. A dev-mapped repository, an explicit
`CCO_IMAGE_NAME` and a distributed CLI building the production image are all **owned**; a `clone` or
`unknown` provenance writing the production tag is not, and warns — naming the tag, the tree, the ref
the tag currently holds, and `cco --dev build`. A second, independent line fires when `$PWD` is a cco
clone that is not `$REPO_ROOT` — FI-86's incident shape from the other side. Both are
**confirmations, not refusals**: building the real image from a clone is `CONTRIBUTING.md`'s CT1, a
documented legitimate act, and D7's own reasoning that a false positive must cost only a keystroke
holds unchanged. The pause mechanism itself is ADR-0059's, extended to this verb by
[its Amendment A3](../../cli/decisions/0059-message-classification-and-the-start-warning-gate.md#amendments);
nothing here is a second gate.

**Consequences**

- ⚠ **The "Consequences" bullet above is superseded**: *"the one new user-perceivable surface is the
  `cco start` divergence warning"* was true of D7 and is not true of this. There are now three — the
  launch refusal with its `--force`, the build confirmation, and the silence that replaced the ref
  comparison.
- **For a developer, nothing refuses.** The `warn` escalates ADR-0059's pause and a bare Enter
  starts, so CT1–CT6 stay one keystroke away; a documentation-only delta says nothing at all. This is
  the shape GC-1's *refuse at both verbs* option was declined for: it would have turned CT1 into a
  `--force` workflow and made FI-85's closure — which required a mixed CLI × image combination to be
  runnable — impossible.
- **For an end user, a divergent start stops**, non-interactively included. That is the hole a single
  warn-for-everyone was rejected for.
- ⚠ **At rollout the policy reports itself.** Every image built before `cco.version` existed carries
  no such label, so it classifies `unknown` ⇒ a `warn` naming `cco build` as the remedy. It is never
  a `die` and it decays on the first rebuild — but the design is, at first contact, an instance of
  the problem it solves.
- **A4's clone-without-`--dev` `note` is unchanged.** It is a property of the running binary on every
  invocation, and promoting it would gate every verb — the verb-list hazard this amendment's scoping
  rule exists to avoid. The one duplicated line on a clone `cco build` is accepted and recorded.
- **This amendment's end-user tier consumes `_cco_install_provenance`, and its testability rests on
  the launcher-identity record** repaired in
  [ADR-0045 A1](../../environment/decisions/0045-session-running-registry.md#amendments).
