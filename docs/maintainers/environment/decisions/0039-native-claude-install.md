# ADR 0039 — Install Claude Code via the native installer (auto-update in place)

**Status**: Accepted (2026-06-29)
**Deciders**: maintainer + implementation session
**Context docs**: `../design/design-docker.md` §1.2.1; `../native-claude-install-handoff.md`
(Handoff E); official Claude Code docs (llms) on the native installer and the npm
deprecation
**Related ADRs**: **0007 (XDG 4-bucket model — CACHE home)**, **0015 (DATA bucket /
bucket map)**, **0028 (flat `~/.cco/.claude`)**, **0027 D3 (`<repo>/.cco` :ro overlay)**
**Origin**: re-implementation of Rares' `feature/roadmap-item-#B2` (legacy single
commit `c3624f4` on base `d30b82f`/v0.3.0), re-homed onto develop's architecture.

---

## Context

`cco` baked Claude Code into the image with `npm install -g @anthropic-ai/claude-code`
plus `ENV DISABLE_AUTOUPDATER=1`. This method is **officially deprecated** (Claude
Code's own `/doctor` warns about `~/.local/bin/claude`, and the docs emit a
"deprecation notification for npm installations — run `claude install`"). The npm
layout has two structural problems:

1. The npm global dir is **root-owned**, so the non-root `claude` user cannot write
   to it — the auto-updater is disabled and every upgrade requires
   `cco build --no-cache` (a full image rebuild).
2. With npm the OS auth-grant does **not** persist across updates; with the native
   installer it does.

The official method is `curl -fsSL https://claude.ai/install.sh | bash`, which
accepts a release channel (`latest` / `stable`) or a specific version via
`bash -s <value>`. Rares' approach (install at runtime into a persistent dir) is
correct and aligned with this; it could not be cherry-picked because it was written
~360 commits back, before the decentralized-config XDG buckets replaced `$GLOBAL_DIR`.

## Decision

Install Claude Code **at first container start**, into a persistent host-side CACHE
dir bind-mounted into the container, and let it **auto-update in place**.

### D1 — Install home = CACHE, bind-mounted into `~/.local`

A new helper `_cco_claude_install_dir()` → `$(_cco_cache_dir)/claude-install`. Its
`bin/` and `share/` subdirs are bind-mounted (`rw`) to `/home/claude/.local/bin` and
`/home/claude/.local/share/claude`. CACHE is the right bucket: the install is fully
**re-fetchable** from `install.sh`, and `cco clean` never scans CACHE — so the
install survives `cco clean --all` (decision 3 of the handoff). The dirs are
pre-created host-side by `cmd-start` (so the mount attaches to a dir, not a file) and
defensively by the entrypoint, which also `chown`s them to `claude` (the host uid may
differ; on macOS Docker Desktop the `chown` is a harmless no-op).

### D2 — Dockerfile no longer bakes the binary

Remove `RUN npm install -g @anthropic-ai/claude-code` and `ENV DISABLE_AUTOUPDATER=1`.
Keep `ARG CLAUDE_CODE_VERSION=latest`, promote it to `ENV` (the baked channel/version
default the entrypoint forwards to the installer), and add
`ENV PATH="/home/claude/.local/bin:${PATH}"`. The auto-updater is left **enabled** —
the writable persistent mount means Claude Code updates itself across restarts with no
rebuild.

### D3 — Channel/version is a CONFIG knob, default `latest`

The persistent preference lives in `~/.cco/claude-version` (CONFIG bucket,
git-versioned), a single value: a channel (`latest`/`stable`) or a pinned `x.y.z`.
`_cco_claude_version_pref` reads it (default `latest`). The maintainer wants new
models immediately, so `latest` is the shipped default; `stable`/pinning is opt-in.

`cco start` forwards the knob as `CLAUDE_CODE_VERSION` **only when the knob file
exists**. When it is absent the container uses the image's baked default. This makes
the precedence coherent:

- knob set → the knob wins (the explicit, persistent user preference);
- knob absent → the baked image default wins, so `cco build --claude-version X`
  re-pins a knob-less install (the "one-off override").

`cco build` bakes the effective default into the image: `--claude-version` flag, else
the knob, else `latest`.

### D4 — Re-pin via a channel marker

Installing only "when the binary is absent" (Rares' v1) cannot switch an
already-installed version. The entrypoint persists the last-installed request in
`.local/bin/.cco-claude-channel` and reinstalls when the binary is **absent** OR the
marker **differs** from the requested `CLAUDE_CODE_VERSION`. The marker is compared
(not `claude --version`) because a bare channel string like `latest` is not a version
number — a naive version compare would reinstall on every start. The marker lives in
`bin/` (a bind-mounted, persistent dir); the install-dir root is not mounted.

### D5 — `cco build --no-cache` resets the install cache

A pure image rebuild no longer affects the binary (it lives in CACHE, not the image),
so `--no-cache` also `rm -rf`s `$(_cco_claude_install_dir)` → the next start performs
a clean install of the current default.

## Alternatives considered

- **Keep npm + `DISABLE_AUTOUPDATER`** — rejected: officially deprecated, no in-place
  auto-update, rebuild required for every upgrade, `/doctor` warning.
- **Install into the image at build via the native installer** — rejected: defeats
  the auto-update-in-place goal; the binary would be immutable in the image layer and
  upgrades would still need a rebuild.
- **Install-only-if-absent (Rares' v1)** — rejected: cannot re-pin an installed
  version; D4's marker compare fixes this.
- **Marker = `claude --version` compare** — rejected: a channel request (`latest`) is
  not a version string, so it would never match and reinstall every start.
- **Env-only knob (no config file)** — rejected (decision 1): no persistent per-host
  preference; the CONFIG knob versions the choice with `~/.cco`.
- **A migration to pre-create the install dir** — dropped (handoff re-evaluation):
  nothing migrates (no file moves); the XDG buckets are bootstrapped by J0 and the
  dir is created defensively by `cmd-start` + the entrypoint. The change is purely
  additive (changelog #24).

## Consequences

- First start on a fresh machine adds ~30s for the one-time install (acceptable;
  once per cache). Network is required at first start — the entrypoint fails loud
  (`exit 1`) if the fetch fails.
- Upgrades no longer require `cco build`; the auto-updater keeps `latest`/`stable`
  current in place.
- `cco build --no-cache` becomes "reset + reinstall on next start" in addition to
  rebuilding image layers.
- The image is smaller and builds faster (no npm install of Claude Code).

## Implementation

- `lib/paths.sh` — `_cco_claude_install_dir` (CACHE), `_cco_claude_version_file` +
  `_cco_claude_version_pref` (CONFIG knob).
- `Dockerfile` — drop npm install + `DISABLE_AUTOUPDATER`; `ENV CLAUDE_CODE_VERSION`;
  `ENV PATH` prepend.
- `config/entrypoint.sh` — install/re-pin block (gosu claude, marker compare, fail
  loud).
- `lib/cmd-start.sh` — pre-create install dirs; bind-mount `bin`/`share`; forward
  `CLAUDE_CODE_VERSION` when the knob is set.
- `lib/cmd-build.sh` — bake the effective channel/version; `--no-cache` wipes the
  install cache.
- Tests: `test_paths` (helpers), `test_start_dry_run` (mounts + env), `test_build`
  (build-arg precedence + cache reset), `test_clean` (install survives `--all`).
- changelog.yml #24 (additive). No migration (purely additive).

---

## Amendments

### A1 — the shared install directory: two defects of this ADR as written (2026-09-06)

**Status**: Accepted. Ruled by
[`../design/session-execution-identity.md`](../design/session-execution-identity.md) §SH
(gate **GC-4b**, option A) and implemented as unit **U1** on 2026-09-06. D1, D2, D3 and D5 are
unchanged. **D4's mechanism is amended; D4's reasoning is preserved intact.**

🔴 **This amendment lives here, and not on the new orchestration ADR, because both are defects
of what THIS ADR decided** — not new policy. The wider question of what a concurrent session is
owed while the shared harness changes is a separate decision with its own home.

The premise D1 and D4 share is that the install directory is **one directory shared by every
project and every session on the machine**. That premise was correct and its consequences were
never followed through: two defects follow from it directly, and both were measured.

#### A1.1 — the launcher was deleted, not displaced: a machine-wide outage window

The install branch cleared the launcher path with `rm -rf` before installing. Between that `rm`
and the end of the install — around **30 seconds** — `~/.local/bin/claude` was **absent to every
session on the machine**, not merely to the one installing. Worse, after a **failed** install it
stayed absent **permanently**, for every project, until `cco build --no-cache`.

The `rm` was itself a fix (a foreign launcher poisoned every start, because `claude install`
refuses to overwrite a launcher it does not own), so it is not reverted — it is **replaced by a
rename**:

- `mv <launcher> .local/bin/.claude.cco-prev` — atomic, microseconds, not a deletion.
- On success the aside is unlinked. On failure it is **moved back**, and only then does this
  ADR's fail-loud `exit 1` fire, unchanged.
- ⚠ A leftover aside from an interrupted install is removed **before** the `mv`. Without that,
  `mv <launcher> <aside>` moves the launcher *into* the leftover directory and the restore path
  cannot find it — found while building, not while designing.

**And the decision is taken under a mutex.** A `mkdir`-based lock at
`.local/bin/.cco-install.lock` (`mkdir` is the portable atomic create-or-fail; `flock` semantics
over virtiofs are not guaranteed, and Claude Code itself uses a lock **file** in this same tree).
Its body carries the container id and an acquisition timestamp, so a peer can tell a live holder
from a corpse.

⭐ **The lock alone would not have closed the window** — the re-evaluation inside it is what does.
A session that waits and then installs anyway reproduces the outage a moment later; a session
that waits and then **re-asks whether an install is still needed** finds the launcher present and
does nothing.

Budgets, fixed constants with no user surface: **180 s** wait, **300 s** before a lock is
reclaimed as stale, and **10 s** before a lock with no readable body is reclaimed (`mkdir` is
atomic but writing the body is not, so a lock inside its own creation window must not be
reclaimed out from under a live install).

📝 **Named residual**: this lock does **not** coordinate with Claude Code's own `.update.lock`
(`../analysis/harness-update-orchestration.md` HV-7, still owed). It does not matter for
correctness — that updater is add-then-swap, which is harmless against ours.

#### A1.2 — D4's marker was single-valued, and two requests could flip it forever

D4's marker held **one** request for the **whole machine**. Two sessions asking for different
things therefore rewrote it in turn, and each rewrite made the other's next start reinstall:
`A(2.1.259)` → `B(latest)` → `A(2.1.259)` was **three** installs, not one. On a shared directory
a single-valued marker is a livelock, and nothing in D4 bounded it.

The marker becomes a **set**: `.local/bin/.cco-claude-req/<sanitised-request>`, one file per
request, whose body records the request, the version the installer resolved it to, and when.
Install iff the launcher is **absent** OR **no marker exists for this request**. The alternation
above now performs **one** install.

> **Correction, 2026-09-07 (implementation review).** The sentence above is wrong and the original
> is left readable per `rules/documentation.md`: the alternation performs **two** installs, not one
> — **one per distinct request**, not one per start. The rule stated immediately before it is
> correct and is what the implementation follows; only this count was never derived from it.
> `A(2.1.259)` installs because the launcher is absent, `B(latest)` because no marker exists for
> `latest`, and `A`'s second start finds a present launcher **and** its own marker, so it installs
> nothing. The gain over D4 is therefore **3 → 2**, which is still the end of the livelock: the
> alternation no longer reinstalls *forever*, and that — not the absolute number — is what A1.2
> exists to establish. `tests/test_entrypoint_claude_install.sh` asserts `2`, and a mutation back
> to the single-valued marker measures `3`.

✅ **D4's reasoning is untouched**: the comparison is still against the **request**, never against
`claude --version`, because a bare channel string like `latest` is not a version. What changed is
the **cardinality**, which is the part D4 never stated.

⚠ A request is used as a filename and a channel string may contain `/`, so every character
outside `[A-Za-z0-9._-]` is mapped to `_`.

#### A1.3 — no legacy handling for the retired marker, by ruling

`.cco-claude-channel` is **not** read, migrated or deleted (roadmap decision **U1-D1**, ruled at
the plan gate). It lives in the host CACHE install dir, which **no migration scope reaches**
(`global`/`project`/`pack`/`template`), so every alternative meant legacy-handling code inside a
**baked** file — the hardest place to remove anything from later. On an existing machine the new
set starts empty and the first start reinstalls **once**, then self-heals. That single reinstall
is accepted, and A1.1 is what makes it safe.

#### A1.4 — four messages this block now emits that no table names

`../design/session-execution-identity.md` §6 lists M10 and M11. Building A1.1 produced four more,
all **entrypoint boot chronicle** and therefore outside the ADR-0059 taxonomy by that design's
**SH-3** — recorded here because §6 claims completeness and an unlisted message is how a table
starts drifting from the code:

| When | Text |
|---|---|
| the wait budget expires | `[entrypoint] the install lock has been held for more than 180s; reclaiming it` |
| the reclaim itself cannot take the lock | `[entrypoint] could not obtain the install lock after 180s; proceeding without it` |
| the aside cannot be moved | `[entrypoint] FATAL: cannot move the existing launcher at <bin> aside.` — an unguarded `mv` failure would otherwise kill the container under `set -e` with no diagnostic |
| the restore itself fails | `[entrypoint] install failed AND the previous launcher could not be restored; it is at <aside>` — M11 must not claim a restore that did not happen, or it sends whoever is recovering to the wrong path |

#### A1.5 — what happens when the wait budget expires: **reclaim and hold** (ruled 2026-09-07)

The design did not rule this. The first build **proceeded without the lock**, on the reasoning that a
session refusing to start is worse than a rare concurrent install. The first half of that is right and
is not reconsidered here; the second half was wrong, and four measured concurrency scenarios say why.

🔴 **The give-up path never removed the lock it gave up on.** With a dead holder's lock in place, a
session waits the budget, installs unprotected, and **the corpse is still there afterwards** — so the
*next* session pays the whole budget again, and installs unprotected too, and so does the one after,
until the lock ages past the stale threshold. Measured with the budget shortened to 3 s: two
successive sessions waited 3 s each and the lock was present after both. At production budgets that is
**180 s per session for the 300 s following a hard kill**, every one of them unprotected. ⭐ The cost
is the **machine's**, not the first waiter's — which is why reasoning from the waiting session alone
got this backwards.

⇒ On expiry the lock is now **reclaimed**, and the session goes on to hold one of its own. The same
two scenarios then measure: corpse **removed**, next session waits **0 s**.

**Reclaim happens once.** A second expiry means we are losing a race against live peers rather than
clearing a corpse, and looping on it would never start the session; there the unprotected path
remains, because refusing to start is not a failure mode this system may choose.

⚠ **What this does NOT buy, stated so nobody assumes it.** The remaining case — a holder that is
**alive and slower than the budget** — is **unchanged**: two installs still run concurrently, one
holding the lock and one that took it. Measured identical before and after. No option in the space
avoids that while still starting the session; the only instrument that would is a **heartbeat** in the
lock body, so that *stale* means *no beat* rather than *old*. That is a protocol, for a case nobody
has yet hit, in a baked file — declined for this unit and named here so the next reader does not have
to rediscover the option space.

⭐ The interaction that makes any of this reachable: the expiry path exists **only because the wait
budget (180 s) is shorter than the stale threshold (300 s)**. Raising the wait to the stale threshold
would also have removed it — but it delays the first waiter to 300 s to buy nothing the reclaim does
not already buy at 180 s.

#### Implementation delta

- `config/entrypoint.sh` — the mutex, the in-lock re-check, the rename-aside and its restore, the
  marker set. All of it inside the block `tests/test_entrypoint_claude_install.sh` extracts.
- Tests: `test_entrypoint_claude_install` — lock serialisation, stale reclaim, failed-install
  restore, and the `A → B → A` single install.
- ⚠ **The entrypoint is BAKED**: none of this is live until a host `cco build`.
- No `changelog.yml` entry and no migration: nothing here is a flag or a config field, and A1.3
  is what keeps it that way.
