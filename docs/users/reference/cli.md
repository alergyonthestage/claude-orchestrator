# CLI Specification

> The installed cco version is the single source of truth (`package.json`); run
> `cco docs` to read this reference matched to your version.
> Related: [spec.md](../../maintainers/foundation/analysis/spec.md) | [docker.md](../../maintainers/environment/design/design-docker.md)

---

## 1. Overview

The CLI is a single bash script at `bin/cco` that orchestrates Docker sessions. It has no dependencies beyond `bash` (3.2+), `docker`, and standard Unix tools (`sed`, `awk`, `jq`).

> **Note for macOS users**: macOS ships with bash 3.2 (`/bin/bash`). This is the minimum supported version — no Homebrew bash required.

---

## 2. Installation

Install the CLI from npm (Node.js 18+), then build the image and init a repo:

```bash
npm install -g @claude-orchestrator/cco

# Build the Docker image, then seed the personal ~/.cco store + init a repo
cco build
cd ~/dev/my-repo && cco init
```

**Updating the engine.** `npm update -g @claude-orchestrator/cco && cco update`
upgrades the CLI/framework and then applies migrations. `cco update` alone only
runs migrations + config discovery (§3.16) — it does not upgrade the engine, but
it prints the right upgrade command for your install method.

**Install from source (contributors).** Clone the repo and put `bin/` on your
PATH instead of installing from npm:

```bash
git clone <repo-url> ~/claude-orchestrator
echo 'export PATH="$PATH:$HOME/claude-orchestrator/bin"' >> ~/.bashrc && source ~/.bashrc  # zsh: ~/.zshrc
cco build
```

See [CONTRIBUTING.md](../../../CONTRIBUTING.md) for the full dev/release workflow.

---

## 3. Commands

### 3.0 `cco init`

`cco init` is the **single project entry verb**. It is idempotent: it ensures the
personal global config store (`~/.cco/`) exists, then scaffolds a clean `<repo>/.cco/`
in the current repo, **seeds that repo into the project's `repos[]`**, and registers
it in the machine-local index.

```
Usage: cco init [--name <project>] [--repo-name <name>] [--template <name>] [--force]
                [--migrate <project> [--sync]] [--sync] [--lang <language>]

Options:
  --name <project>     Project name (default: prompt with the repo basename)
  --repo-name <name>   Logical name of the current repo, seeded into repos[]
                       (default: prompt with the repo basename). An axis
                       independent of --name.
  --template <name>    Scaffold from project template <name> (user store first,
                       then framework defaults) instead of the base template
  --force              Overwrite an existing <repo>/.cco/ scaffold
  --migrate <project>  Hydrate this repo's .cco/ from the legacy vault backup for
                       <project> (lazy, per-project migration). A mode of cco init.
  --sync               Propagate the new member's project.yml repos[] edit / config
                       to the project's other config-bearing repos
  --lang <language>    Set communication language for Claude (default: English),
                       used when seeding ~/.cco on a fresh machine

Examples:
  cco init                          # Scaffold <repo>/.cco/ in the current repo
  cco init --name my-saas           # Scaffold with an explicit project name
  cco init --template python-svc    # Scaffold from a named project template
  cco init --lang Italian           # Seed ~/.cco with Italian communication
  cco init --migrate my-saas        # Hydrate this repo from the legacy backup
```

**What `cco init` does**

1. **Ensure the global config** — seed `~/.cco/` from the framework defaults
   **only if absent** (no `manifest.yml` is created). Global content for a fresh user
   lives in `~/.cco/`. This step is idempotent — an existing `~/.cco/` is left untouched.
2. **Scaffold `<repo>/.cco/`** — write a clean `project.yml` (logical names + coordinates),
   `secrets.env.example`, `.gitignore`, and the `claude/` config tree in the current repo.
3. **Seed the current repo into `repos[]`** — the repo `cco init` runs in becomes the
   project's first member: its logical name (default the dir basename, or `--repo-name`)
   and, when the repo has an `origin` remote, its `url` coordinate (derived from
   `git remote get-url origin`) are written into `project.yml` `repos[]`. Without this the
   list would ship empty and `cco start` would mount nothing.
4. **Register in the index** — record the repo's logical name → absolute path in the
   machine-local STATE index (`<state>/cco/index`), with project membership keyed by that
   repo name (the same coordinate model as `cco join`).

`cco init`, `cco init --migrate`, and `cco join` are **mutually exclusive** entry points
for a repo: `cco init` = clean config; `cco init --migrate <old>` = bring a legacy vault
project's config into this repo; `cco join` = become a member of a project already defined
in another repo. The inverse (deregister) is `cco forget`.

**`--lang` and language templates**

The file `defaults/global/.claude/rules/language.md` contains three placeholders that the
global seed substitutes:

| Placeholder | Controls | Example value |
|-------------|----------|---------------|
| `{{COMM_LANG}}` | Claude's response/communication language | `Italian` |
| `{{DOCS_LANG}}` | Language for docs (README, guides) | `English` |
| `{{CODE_LANG}}` | Language for code comments/docstrings | `English` |

When `--lang` is provided, `{{COMM_LANG}}` is set to that language. `{{DOCS_LANG}}` and
`{{CODE_LANG}}` always default to `English` (code is universal). To customize further, edit
`~/.cco/.claude/rules/language.md` directly.

**First-run bootstrap (J0)**: on a fresh machine, **any** `cco` command (including `cco init`,
`cco start`, `cco new`) first creates the four config roots when missing — `~/.cco/`
(git-init'd) plus the three internal XDG bases DATA (`~/.local/share/cco`),
STATE (`~/.local/state/cco`), and CACHE (`~/.cache/cco`). This is per-root and idempotent.
If a legacy vault is present, the first run **backs it up** (into STATE) and prints migration
instructions. The eager global config migration is owned by `cco update`; per-project
migration is lazy via `cco init --migrate`.

---

### 3.1 `cco build`

Build or rebuild the Docker image.

```
Usage: cco build [--no-cache] [--mcp-packages "pkg1 pkg2"]
                 [--claude-version "x.y.z"] [--yes]

Options:
  --no-cache               Rebuild without Docker cache AND reset the Claude Code
                           install cache (next `cco start` does a fresh install)
  --mcp-packages "pkgs"    Pre-install MCP server npm packages in the image
  --claude-version "x.y.z" One-off override of the Claude Code channel/version for
                           this build (latest|stable|x.y.z)
  --yes, -y                Answer the overwrite confirmation: show the messages,
                           don't ask (same as CCO_ASSUME_YES=1). A build with
                           nothing to report never asks

Examples:
  cco build
  cco build --no-cache
  cco build --claude-version 1.0.5
  cco build --mcp-packages "@modelcontextprotocol/server-github"
```

MCP packages can also be listed in `~/.cco/mcp-packages.txt` (one per line) for automatic loading on every build.

**`cco build` announces the tree it is about to bake**, before Docker starts:

```
ℹ Building 'claude-orchestrator:latest' from develop@930918c (/Users/you/projects/claude-orchestrator)
```

Read it as *target ← source*. The image name is what gets overwritten; the ref and the
path are the tree the code comes from — and that path is **not** necessarily the
directory you are standing in. `cco` resolves its own framework tree through its symlink,
so an npm-installed `cco` run from inside a clone builds **the npm tree**, and used to say
nothing to distinguish that from building the clone. Check the path in this line before
concluding which code your next session will run.

**And it asks before overwriting a tag it does not own.** `claude-orchestrator:latest` is the image
every real session runs from. When the cco doing the building is a **clone** or a worktree rather than
an installed release, the build replaces that image with code from your checkout — a supported thing
to do deliberately (`CONTRIBUTING.md` describes it), and a costly one to do by accident. So cco names
the tag, the tree it is building from, the ref that tag currently holds, and `cco --dev build` as the
way to build a developer image instead — then stops before Docker starts:

```
  Overwrite 'claude-orchestrator:latest' anyway? [S/a]:
```

Bare Enter builds, `a` aborts and nothing is written (exit 0). A separate line fires when you are
**standing in** a cco clone that is not the tree this `cco` builds from — the image will come from the
tree the binary resolves, not from the directory you are in. With no controlling terminal (CI, a
script, `CCO_NONINTERACTIVE=1`) or with **`--yes` / `-y`** (`CCO_ASSUME_YES=1`), the messages are
printed and the build proceeds — the same two spellings `cco start` uses, saying the same two
different things (§3.2). A build with nothing to report is **not** paused: unlike `cco start`,
`cco build` hands the terminal to `docker build`, whose output you can scroll back through.

**Claude Code is installed by the native installer, not baked into the image.** On the
first `cco start` the entrypoint installs Claude Code into a persistent cache
(bind-mounted into `~/.local`), so it **auto-updates in place** — you do not need to
rebuild to get new versions. The channel/version preference is the config knob
`~/.cco/claude-version` (a single line: `latest` (default) | `stable` | `x.y.z`);
`cco build --claude-version` is a one-off override for a single build, and
`cco build --no-cache` resets the install cache so the next start reinstalls fresh.

**The image records the source ref it was built from, in two places.** It is written to
`/opt/cco/BUILD` inside the image — the file `cco whoami`'s `image built from` line reads
in-session (§3.5c) — so reading it any other way means starting a container. The same ref
is also set as an image label, which needs no container at all:

```
docker image inspect claude-orchestrator:latest --format '{{index .Config.Labels "cco.build-ref"}}'
```

Prefer `docker image inspect`: it answers without starting anything, and it is the form
that works from inside a cco session as well as from the host.

**A second label records the cco release that built the image**, because the ref alone cannot answer
for an installed cco — an npm or Homebrew install has no git checkout to compare a commit against:

```
docker image inspect claude-orchestrator:latest --format '{{index .Config.Labels "cco.version"}}'
```

This is the label `cco start` compares against your CLI's own version (§3.2). It is a **label, not a
tag** — the image name is unchanged — and it reads `unknown` on an image built by a cco that could not
state its version.

---

### 3.2 `cco start <project>`

Start an interactive Claude Code session for a configured project.

```
Usage: cco start [project] [OPTIONS]

Arguments:
  project              Name of the project. Optional when run from a repo dir:
                       the invoking repo's <repo>/.cco/ selects the project it hosts.

Options:
  --from <repo>        Pick which member's <repo>/.cco to use (Case-C divergence source)
  --project <name>     config-editor only: target <name>'s .cco/ + its repos (rw;
                       repeatable). Also selects config-editor's project mode
  --repo <name>        config-editor only: also mount repo <name> (rw; repeatable)
  --all                config-editor only: explicit widener — every resolvable
                       project's .cco/ (no code repos, edit-all). Cannot be
                       combined with --project/--repo
  --teammate-mode <m>  Override display mode: tmux | auto
  --api-key            Use ANTHROPIC_API_KEY instead of OAuth
  --chrome             Enable browser automation for this session only
  --no-chrome          Disable browser automation for this session only
  --github             Enable GitHub MCP for this session only
  --no-github          Disable GitHub MCP for this session only
  --no-docker          Disable Docker socket mount for this session only
  --mount <s>[:<t>][:ro|:rw]  Mount reference material (repeatable; read-only by
                       default, :rw to make writable; target defaults to
                       /workspace/<basename>)
  --claude-access <m>  .claude authoring access for this session. Either a preset
                       scalar (none | repo | all) or a granular map over the four
                       authoring trees (repo,current,global,others) and the four
                       content classes (entries.claude_md, entries.rules,
                       entries.agents, entries.skills) — comma-separated,
                       order-free, partial: e.g. current=rw,entries.rules=ask.
                       Lattice ro < ask < rw; `global`/`others` are two-valued and
                       refuse `ask`. UNSET → DERIVES from --cco-access
                       (Cg=G, Cp=Pc, Co=Po, repo-native always read-only) with
                       entries.claude_md=ask, so the default never authors .claude
                       more broadly than your config access — except CLAUDE.md,
                       which is writable behind a prompt. An explicit value wider
                       than the derived default is honored with a note.
                       `settings.json`/`settings.local.json` stay writable
                       regardless (ADR-0049/0057)
  --cco-access <m>     .cco/framework config access for this session. Either a
                       preset scalar:
                       none | read-project (default) | read-global | read-all |
                       edit-project | edit-global | edit-all
                       or a granular triple over the (global,current,others) config
                       trees, each none|ro|rw (comma-separated, order-free, partial):
                       e.g. global=ro,current=rw,others=none. Presets are sugar for
                       the symmetric triples; any read level enables the whitelisted
                       in-session 'cco' and scopes its read output to that level;
                       bare 'read' is a back-compat alias for read-all
                       (ADR-0036/0042/0043/0046)
  --show-host-paths    Include the host<->container path map in the session
                       (default on) so the agent can hand you host commands
  --no-show-host-paths Omit the host path map from the session
  --enable-config-edit DEPRECATED — alias for '--cco-access edit-project'. Allow
                       the agent to edit this repo's committed .cco/ config in this
                       session (see 'cco start config-editor' for the sanctioned
                       config-editing session)
  --force              Start even when the image was built by a different cco
                       release (the divergence refusal is the only thing this
                       overrides; it is announced, not silenced)
  --dry-run            Show the generated docker-compose without running
                       (uses ephemeral staging via mktemp, no persistent files)
  --dump               With --dry-run: write output to .tmp/ for inspection
  --yes, -y            Answer the start-time pause: show the messages, don't ask
                       (same as CCO_ASSUME_YES=1). CCO_NONINTERACTIVE=1 is the
                       other spelling and says something else — see below
  --port <p>           Add extra port mapping (repeatable)
  --env <K=V>          Add extra environment variable (repeatable)

Session flags (--chrome, --no-chrome, --github, --no-github, --no-docker)
override project.yml for one session only.
To change the default, edit project.yml instead.

Examples:
  cco start                          # From a repo dir: start the project it hosts
  cco start my-saas
  cco start my-saas --from frontend  # Use frontend's <repo>/.cco when repos diverge
  cco start my-saas --chrome         # enable browser for this session
  cco start my-saas --no-chrome      # disable browser for this session
  cco start my-saas --no-docker      # disable Docker socket for this session
  cco start my-saas --teammate-mode auto
  cco start my-saas --port 9090:9090
  cco start my-saas --dry-run
  cco start tutorial                 # built-in tutorial (see below)
  cco start config-editor            # built-in config editor (bare: edits ~/.cco)
  cco start config-editor --project x  # edit x's .cco + its repos (~/.cco read-only)
```

**Source selection & resolution**: from a repo dir, `cco start` uses the invoking repo's
`.cco/` → the project that repo **hosts** (unambiguous: a repo hosts at most one project).
By name, if the project's config-bearing repos diverge, the source precedence is
`--from <repo>` > the optional `entry` repo > prompt. Absolute paths for every repo/mount
come from the machine-local index (`<state>/cco/index`); if any repo/mount is unresolved,
`cco start` prompts to **[r]esolve** (`cco resolve`), **[c]lone from `<url>`** (when the
coordinate carries a `url`), or **[s]kip** — it never launches with a silent empty mount.
`cco start` always prints which `<repo>/.cco` source it used.

**The start-time pause**: on an interactive terminal, `cco start` **always** stops immediately
before the container runs and waits — **bare Enter starts, `a` aborts** — and an abort leaves no
container and no session marker. It is not a reaction to something being wrong: a start takes about
five seconds and then the Claude Code TUI owns the terminal, so everything cco printed is gone before
you could read it. The pause is what makes the output readable at all.

What the pause **says** depends on what the run found:

| The run emitted | You see | The question |
|---|---|---|
| nothing but `ℹ`/`✓` | just the chronicle | `→ Press Enter to start the session.` |
| `note:` messages, no warnings | the notes, grouped | `→ Press Enter to start the session.` |
| one or more `⚠` warnings | the warnings, grouped | `Start the session anyway? [S/a]:` |

`a` aborts in **all three**, including the quiet form that does not advertise it — a wrong project is
always one keystroke away from being backed out of.

Which messages escalate the question is deliberately unconditional (there is no list of "important"
warnings), so the corollary is what to read cco's output by: **a message that should not ask you to
decide is not written as a warning.** Four levels: `⚠` a condition of *this session* · `note:` an
accepted divergence, nothing is wrong · `ℹ`/`✓` what the command did · plain text inside a prompt you
are already answering.

Each message is printed **once**, in that list — warnings first, then notes, grouped by area with a
count per group, in a fixed order, with the obvious next command in its own column (`→ cco sync`)
where there is one. A condition affecting several items is one entry naming them all, not one entry
each.

```
⚠ 6 warnings for this session, in 3 areas:

  ── packs & overlays (2) ────────────────────────────────
   · Committed .claude/packs/ is framework-reserved …
   · 5 committed .claude/rules/ files are shadowed by …

  ── documentation / llms (1) ────────────────────────────
   · 3 llms are not installed (svelte, …)   → cco llms install

  ── config hygiene (3) ──────────────────────────────────
   · ~/.cco has uncommitted changes         → cco config save
   · project repos have divergent .cco      → cco sync
   …

note: 1 note for this session, in 1 area:

  ── agent teams (1) ─────────────────────────────────────
   · Agent teams: widened the declared toolset of 2 definitions …

  Start the session anyway? [S/a]:
```

**Two ways to run this unattended, and they say different things.** With **no controlling
terminal** — CI, a script, a captured run, `CCO_NONINTERACTIVE=1` — there is nobody there: no
prompt, and the launch proceeds unchanged. With **`--yes` / `-y`** (or `CCO_ASSUME_YES=1`) somebody
*is* there and has already answered: the list is still printed, only the question is skipped.
**`--dry-run` does not pause** either — nothing takes the terminal there, so the output stays on
screen. `cco new` behaves identically, `--yes` included.

**Does this image match this cco?** Before it generates anything, `cco start` compares the image the
session will run against the cco you invoked — and it compares the **resolved** image, so a project
that pins `docker.image` is checked on that image and not on the default one. What happens next
depends on how your cco is installed.

- **Installed from a release** (npm, Homebrew) — the comparison is the cco **version** baked into the
  image when it was built. If it differs from your CLI's, the start **stops** and names both: a
  session started on that image would run the older orchestrator *inside* the container, where the
  cco you just ran cannot reach it. Rebuild with `cco build`, or start anyway with
  `cco start <project> --force`. ⚠ **`--yes` / `CCO_ASSUME_YES=1` do not override this** — they answer
  a prompt, and this is not a prompt; `--force` is the only escape, and it announces itself with a
  `note:` so an overridden start never looks like a clean one.
- **Running from a clone or a worktree** — the comparison is the **commit** the image was built from,
  and only changes to paths that actually go into the image count (`bin/`, `lib/`, `config/`,
  `proxy/`, `templates/`, `defaults/managed/`, `docs/users/`, the `Dockerfile`, …). A tree ten commits
  ahead in documentation only says **nothing**, because the image is still correct. A change under a
  baked path is a `⚠` at the pause and a bare Enter still starts — building the real image from a
  clone and then running it is a supported workflow, not a mistake.
- **When cco cannot tell** — the image carries no identity label (it predates them), the commit is not
  in your checkout (rebased, or a shallow clone), the image is not on this machine, or this cco cannot
  read its own version — you get a `⚠` saying *which* of those it was, never a block. One `cco build`
  clears it.

**`--dry-run` never blocks**: it runs the same check, prints the same sentence as a warning, and
finishes the inspection — an inspection that returned only an error would be useless to exactly the
person who most needs to look. `cco new` makes the same check with the same `--force`.

**Reserved names: `tutorial`, `config-editor`**

`cco start tutorial` launches the built-in interactive tutorial directly from
`internal/tutorial/`; `cco start config-editor` launches the built-in config editor.
It is **minimum-privilege by mode** (ADR-0044 → ADR-0048): **inside a project** (a cwd
hosting a configured repo, or `--project <name>`, **repeatable**) it mounts **that project's**
`<repo>/.cco` **and its code repos** read-write while the store `~/.cco` is mounted
**read-only** — you edit the project and *reference* the store (`(ro,rw,none)`); to also
**write** the store, add `--cco-access edit-global`. Bare **outside a project** it mounts
`~/.cco` **read-write only** (`(rw,none,none)` — edit the personal store, no project in
scope). `--repo <name>` adds a single resolvable repo. The broad, every-project surface is
the **explicit widener** `--all` (or `--cco-access edit-all`) → mounts every resolvable
project's `<repo>/.cco` rw (no code repos, `edit-all`). They are not user projects — they
always reflect the current framework version. These names are reserved.

config-editor **never mounts a target's `extra_mounts`** — it authors *config*, and those are
reference material for a working session, not authoring surface — and it **announces** them
rather than dropping them silently, because `cco path list` shows those bindings as live host
paths. It announces every other drop for the same reason: a target the index knows but cannot
mount, a member repo whose recorded path is gone, and a name collision each get a line naming
the remedy (`cco init` when the repo is present but unconfigured, `cco resolve` when it is not
on this machine). Announcements are per-target, so `--all` — which mounts no member surfaces by
design — reports at the project level only.

Built-ins are **presets** of the session capability model (below): tutorial runs read-only
over your whole config (`--claude-access none --cco-access read-all`); config-editor takes the
**least privilege its mode needs** — project mode reads the store and writes only the project,
global mode writes only the store, `edit-all` only with `--all`. Its `~/.cco` is always at
least *readable* (an authoring tool must see the store, so a narrower `--cco-access` is clamped
up to `read-global`), and its `.claude` authoring follows the store's write level. You can
narrow a built-in for one session with an explicit `--cco-access` (e.g.
`cco start config-editor --cco-access read-global`).

**Flow**:

```
1. RESOLVE source + members (H1: resolution before notices)
   - From a repo dir: use the invoking repo's <repo>/.cco/ (the project it hosts);
     by name: resolve via the index (--from > entry > prompt on divergence)
   - Resolve each member repo/mount via the index; unresolved → prompt resolve|clone|skip
   - Check no existing running session for this project (by the `cco.project` label; die if one is running)
   - Check Docker image exists (suggest `cco build` if not)

2. GENERATE docker-compose.yml (into CACHE, host-absolute mount sources)
   - Read project.yml repos → generate volume mounts (paths from the index)
   - Read project.yml ports → generate port mappings
   - Read project.yml auth → set auth volumes/env vars
   - If mcp.json exists → mount as /workspace/.mcp.json (Claude Code expands ${VAR} natively)
   - Mount global MCP config for entrypoint merge
   - Apply CLI overrides (--port, --env, --teammate-mode)
   - Write to <cache>/cco/projects/<id>/docker-compose.yml

3. GENERATE pack + framework resources (into CACHE, overlaid :ro)
   - Detect name conflicts across packs (warn if same agent/rule/skill in multiple packs)
   - Add pack resource mounts (knowledge dirs, per-file rules/agents, per-dir skills — all :ro)
   - Compute the session context (project summary + knowledge/llms instructional file
     lists) and pass it to the container as the base64 CCO_SESSION_CONTEXT env var
     (no workspace.yml file is written — ADR-0042)

4. CREATE state dirs (if needed)
   - <state>/cco/projects/<id>/claude-state/  (session transcripts; enables /resume across rebuilds)
   - <state>/cco/projects/<id>/session/memory/  (auto memory; machine-local STATE, no sync in v1)

5. LAUNCH
   - Load ~/.cco/secrets.env as runtime env vars (validates KEY=VALUE format, skips malformed lines with warning)
   - docker compose -f <cache>/cco/projects/<id>/docker-compose.yml run --rm --service-ports claude

6. CLEANUP (after exit)
   - Container auto-removed (--rm)
   - Print summary: "Session ended. Changes are in your repos."
```

---

#### Session access (capability model)

Every session resolves three orthogonal **capability knobs** that decide how much of
your config it can read or edit (ADR-0036 + ADR-0042 + ADR-0043 + ADR-0046 + ADR-0047).
A plain `cco start <project>` defaults to a **read-only, project-scoped** in-session `cco`
(`cco_access=read-project`).

Under the hood `cco_access` is an explicit **`(G, Pc, Po)` triple** — three independent
config trees, each on the lattice `none < ro < rw`:

- **`G` — global**: the rest of your personal `~/.cco` store (packs, templates, llms, remotes).
- **`Pc` — current**: this project's committed `<repo>/.cco` config.
- **`Po` — others**: other projects' `<repo>/.cco` config.

The **preset scalars are sugar** for the symmetric triples; a **granular form**
(`--cco-access global=…,current=…,others=…`, comma-separated, order-free, partial) sets the
axes directly and unlocks two intents the presets cannot spell. Unspecified axes auto-promote
to the invariant floor (`Pc` is never `none` while `cco` is enabled; `Po ≤ Pc`); an explicit
triple that violates an invariant is rejected. **Enforcement is a real OS-level privilege
boundary** (ADR-0047), not just output filtering — see the note below the matrix.

| Knob | Values (default **bold**) | Governs |
|------|---------------------------|---------|
| `claude_access` | preset none · repo · all — **or** a granular `(Cr,Cp,Cg,Co)` triple plus an `entries` map. Lattice **`ro < ask < rw`**. **Default: DERIVED from `cco_access`** (never authored more broadly than config access), with **`entries.claude_md: ask`** | `.claude` authoring trees — repo-native (Cr), project (Cp), global (Cg), other projects (Co) — and, within them, the content classes `claude_md`/`rules`/`agents`/`skills`. `settings.json`/`settings.local.json` stay rw regardless (functional-write floor). A normal session's `.claude` is **read-only by default, except `CLAUDE.md`**, which is writable behind a prompt. |
| `cco_access` | preset **read-project** (default) · read-global · read-all · edit-project · edit-global · edit-all · none — **or** a granular `(G,Pc,Po)` triple | `.cco` framework config + the whitelisted in-session `cco`. Any read level enables it and **scopes its read output** to that level (bare `read` = alias for `read-all`). |
| `show_host_paths` | **true** · false | Whether the session gets the host↔container path map (for copy-pasteable host commands). |

Both knobs share one grammar in every source: a **scalar preset** or a **granular map**
(`{repo,current,global,others}` plus an `entries` map for `claude`, `{global,current,others}`
for `cco`). For `claude`, omitted map axes derive from `cco`; the `none|repo|all` presets are
fixed (`none`=all read-only, `repo`=`(rw,rw,ro,ro)`, `all`=all-rw, each fixing the classes
too). An explicit `claude` **more permissive** than the derived default is honored with a
one-line note — never refused (ADR-0049).

#### `ask` — writable, but never silent

`claude_access` has a middle value between `ro` and `rw`. Because access is resolved at
`cco start` and mounts are fixed for the session's lifetime, `ro` does not mean *"not now"* —
it means *"not without restarting the session"*, and that cost falls exactly when the need is
discovered, mid-task. `ask` closes that gap: the file is mounted **writable** and every
modification **prompts you first**.

It is not a grant of write; it is the capability to *request* one. Every write behind it ends
in a human decision, so it does not widen what the agent may do unilaterally — it makes the
decision timely instead of anticipated.

Two enforcement planes are now in play, and they are not interchangeable:

| | mount (`:ro`) | `permissions` (`ask`) |
|---|---|---|
| Nature | **boundary**, OS-level | **gate**, in-session |
| Holds against an arbitrary subprocess | yes | **no** (`dd`, interpreters) |
| Covers files created mid-session | no (enumerated at start) | yes (one glob) |

Choosing `ask` therefore always trades a boundary for a gate — which is why cco offers it only
where a versioned backstop exists to review the write against. `global` and `others` are
**two-valued** (`ro|rw`) and refuse `ask` outright: neither goes stale because of this
session's work, and `~/.cco` is versioned only if you run `cco config save`.

#### `entries` — the four content classes

Within the `repo` and `current` trees you can set the authoring content kinds separately.
They compose with the tree axes by `max()`, so a tree already `rw` absorbs `ask`.

⚠ **One exception, and it is the one you will meet: `CLAUDE.md` prompts even where the tree is
`rw`.** `rules`, `agents` and `skills` are gated per tree, but `CLAUDE.md` is gated by a single
pattern covering every `CLAUDE.md` under `/workspace` — the set is unbounded, since files appear
while the session runs, so it cannot be enumerated per tree. In practice that means a session you
opened *for* authoring (`--cco-access edit-project`, or `cco start config-editor`) still gets a
prompt on `CLAUDE.md`, and only on `CLAUDE.md`. cco does not hide this: `cco start` prints a
`note:` naming the affected trees whenever it happens. To author without the prompt, add
`entries.claude_md=rw` — which opens every `CLAUDE.md` under `/workspace`, your repos included.

```yaml
access:
  claude:
    current: ro
    entries:
      claude_md: ask      # default
      rules: ro           # default
      agents: ro          # default
      skills: ro          # default
```

On the CLI the same grammar uses a dotted key:
`--claude-access current=ro,entries.claude_md=ask`.

**Why `CLAUDE.md` is `ask` by default and the others are not.** The criterion is whether the
file goes stale *as a consequence of the work the session is doing*. `CLAUDE.md` describes the
codebase, and the session changes the codebase — so the session is the only party that knows,
and a prompt is proportionate. `rules/`, `agents/` and `skills/` encode **your** intent, which
does not age with the code; the deliberate vehicle for editing them already exists, a
config-editor session.

`settings.json` and hooks are deliberately **not** classes at all. They *are* the enforcement
plane, which is what lets cco state a guarantee it could not otherwise make:

> **A session cannot alter its own mechanical enforcement.** `settings.json` and hooks stay
> `:ro` at OS level — not bypassable by a subprocess, and independent of permission mode.
> Prose governance (`CLAUDE.md`, `rules/`, `agents/`, `skills/`) inside the `.claude` **trees**
> gets the same OS-level treatment, and every modification of it lands in a versioned tree.
>
> **The one surface where this is a gate and not a boundary** is `<repo>/**/CLAUDE.md` — every
> `CLAUDE.md` sitting in your repos outside a `.claude` directory. That set is unbounded (files
> appear while the session runs), so no mount can cover it and cco governs it with a permission
> rule instead: a prompt when the class is `ask`, a refusal when it is `ro`. A permission rule
> stops the ordinary path and **does not stop a determined subprocess** — a shell redirect or an
> interpreter writes through it. Treat it as a guard rail on that surface, not a lock.
>
> **One combination gets neither**, and it is worth knowing rather than discovering: the rule is a
> single glob covering both governed trees, and it cannot tell them apart. So a session that opens
> one of them for writing *while* setting `entries.claude_md=ro` (for example
> `--claude-access current=rw,entries.claude_md=ro`) emits **no rule at all**, and
> `<repo>/**/CLAUDE.md` stays writable. That is deliberate: the alternative is a refusal that would
> also revoke the write you just asked for. Per-tree rules would settle it and are not built yet.

**⚠ Two things to know before this bites you.**

- **`<repo>/**/CLAUDE.md` tightens.** Every `CLAUDE.md` inside your repos — root and nested —
  was governed by *nothing* until now, and was silently writable like any other file. At the
  default it now **prompts**; under `claude_access: none` it is **refused**. This is the change
  you will actually notice.
- **A prompt never times out.** An unanswered dialog blocks; the session simply waits. cco
  cannot detect that nobody is watching — a session runs a TUI on a pty either way — so
  autonomy must be **declared**, never inferred. For unattended runs set `claude_access: none`
  (refused, zero prompts) or `repo` / `all` (open, zero prompts).

**Where to set them** (precedence, highest first):

1. **CLI** — `--claude-access`, `--cco-access`, `--show-host-paths` / `--no-show-host-paths`
2. **Per project** — an optional `access:` block in `<repo>/.cco/project.yml`
   (`access.claude` / `access.cco` / `access.show_host_paths`, each scalar **or** map)
3. **Machine baseline** — `~/.cco/access.yml` (`claude` / `cco` / `show_host_paths`, each
   scalar **or** map; scaffolded commented at `cco init`)
4. **Default** — `cco` = `read-project`; `claude` = **derived from the resolved `cco`**
   (concordant). config-editor = min-privilege **by mode** (project `(ro,rw,none)`, global
   `(rw,none,none)`, `edit-all` with `--all`); its `claude` column is just the general
   cco-derived default (no bespoke rule). tutorial = `none`/`read-all`

**The seven intents** (six presets + two granular-only):

| Intent | `cco_access` | `(G, Pc, Po)` | Read / write reach |
|--------|--------------|---------------|--------------------|
| read own project | **`read-project`** (default) | `(none, ro, none)` | read this project + its referenced globals |
| read the whole store | `read-global` | `(ro, ro, none)` | + read all of `~/.cco` (other projects hidden) |
| read everything | `read-all` | `(ro, ro, ro)` | + read other projects |
| edit own project | `edit-project` | `(none, rw, none)` | write this project's `.cco` only (not `~/.cco`) |
| edit store + own project | `edit-global` | `(rw, rw, none)` | write `~/.cco` **and** this project |
| edit everything | `edit-all` | `(rw, rw, rw)` | write the store + every project |
| edit all projects, not the store | *granular only* | `(none, rw, rw)` | `--cco-access global=none,current=rw,others=rw` |
| edit store, read all projects | *granular only* | `(rw, rw, ro)` | `--cco-access global=rw,current=rw,others=ro` |

> **`edit-global` redefined.** It is now `(rw, rw, none)` — it writes the global store
> **and** the current project's config (it was global-only before). The two granular-only
> intents exist because `edit-all` is the only *preset* that grants cross-project write, and
> it forces `G=rw` **and** `Po=rw` together — the triple lets you separate them.

> **Enforcement — a real privilege boundary (ADR-0047).** The confidentiality of the internal
> store (the machine-local index, DATA registries, and CACHE internals) does not rely on the
> in-session `cco` filtering its own output. Those live behind an OS-level boundary: a
> directory owned by a dedicated `cco-svc` user, mode `0700`, that the agent user cannot
> traverse, plus a small setuid helper that applies the resolved `(G, Pc, Po)` from a trusted,
> read-only session descriptor (never argv/env, fail-closed). A `read-project` agent that
> tries to `cat` the index gets `EACCES`. Output-scoping (below) remains as defense-in-depth.

**Wrapped `cco` in-session** (when `cco_access` != `none`): read verbs (`cco list`,
`cco … show`, `cco … validate`, `cco docs`, `cco path list`, `cco list remotes`,
`cco project coords`) run inside the container; edit levels also allow the path-free
write verbs (`cco tag`, `cco remote add`, `cco pack|template|llms create|update|…`,
`cco config save`, and `cco repo|extra-mount rename` at `Pc=rw`). **Output is scoped to the
access level** (ADR-0043): at `read-project`
the read verbs show only the current project and the packs/llms it references —
templates, other projects, and unreferenced packs are hidden, with a count-only
"hidden by access scope" notice on stderr telling you how to widen (`read-global`/`read-all`,
or run `cco` on your host); a `show` of an out-of-scope resource degrades to a clear scope
message instead of a raw "not found". Read output is **symmetric** with the level's write
reach: `read-project`/`edit-project` see project scope, `read-global`/`edit-global` the whole
store (other projects hidden), `read-all`/`edit-all` everything.
**Host-only** verbs are refused in-session with a hint: session/image
lifecycle (`start|stop|build|new`), path-resolving lifecycle (`resolve|sync|init|join|
forget|update|clean`, `project rename`), and network/credential ops (`config push`/`pull`,
`remote set-token`/`remove-token`, `remote remove`/`rename`). The last two join the
credential set because they **cascade into the 0600 token store**, which never crosses into
a session: with the token file unmounted, cco cannot tell "no token" from "token invisible",
so both would silently succeed while orphaning the token and stripping the remote's auth.
`cco remote add` stays available in-session (it writes only the url registry; its `--token`
half is refused separately). Real secret files (`secrets.env`, `*.env`, `*.key`,
`*.pem`) are filtered from every config mount (only `*.example` is visible); tokens,
transcripts, and memory are never mounted. Requires a rebuilt image (`cco build`).

---

### 3.3 `cco new`

Start a temporary session without a project template.

```
Usage: cco new [OPTIONS]

Options:
  --repo <path>        Repository to mount (repeatable, at least one required)
  --name <name>        Temporary session name (default: "tmp-<timestamp>")
  --teammate-mode <m>  Override display mode
  --mount <s>[:<t>][:ro|:rw]  Mount reference material (repeatable; read-only by
                       default, :rw to make writable; target defaults to
                       /workspace/<basename>)
  --yes, -y            Answer the start-time pause: show the messages, don't ask
                       (same as CCO_ASSUME_YES=1) — see §3.2
  --force              Start even when the image was built by a different cco
                       release (see §3.2 — the same check, the same escape)
  --port <p>           Port mapping (repeatable)

Examples:
  cco new --repo ~/projects/my-experiment
  cco new --repo ~/projects/api --repo ~/projects/frontend
  cco new --repo ~/projects/app --port 3000:3000
  cco new --repo ~/projects/app --mount ~/reference/specs:ro
```

**Flow**:

```
1. VALIDATE
   - At least one --repo is provided
   - Each repo path exists
   - Check no existing running session with this name

2. GENERATE temporary docker-compose
   - Create temp dir: /tmp/cc-<name>/
   - Generate docker-compose.yml with:
     - Global config mounted from ~/.cco (same as `cco start`)
     - No project .claude/ (empty /workspace/.claude/)
     - Specified repos mounted as subdirectories (literal paths, no index read/write)
     - Auto memory in temp dir

3. LAUNCH
   - Same as `cco start` but with temp compose file

4. CLEANUP
   - Container removed
   - Temp dir preserved (.cco/claude-state/ may be useful)
   - Print path to temp dir for reference
```

---

### 3.4 `cco join` / `cco init --migrate`

Project entry has a single clean path — `cco init` (§3.0). The two alternative entry
modes are `cco join` (add the current repo to an existing project) and `cco init --migrate`
(hydrate a repo from a legacy vault backup). All three are **mutually exclusive** per repo.

#### `cco join <project>`

Add the current repo to `<project>` as a **member** (ADR-0034): embed its coordinate
(`name` + `url`, derived from `git remote get-url origin`) into the project's `repos[]` and
register its name→path binding in the index. The `repos[]` edit is applied to every member repo
that carries a synced copy (Case B); in a divergent project (Case C) `cco join` **prompts** which
member's `project.yml` to update, or all, and refuses non-interactively. Because `repos[]` is not
the sync discriminator (`cco sync` keys on `name:`), a partial edit converges to the other members
on the next `cco sync` — so join is **not** strict.

```
Usage: cco join <project> [--sync] [--name <name>]

Arguments:
  project              Name of an existing project (defined in another repo)

Options:
  --name <name>        Logical member name for this repo (default: the dir basename; prompted
                       interactively, falls back to the basename non-interactively)
  --sync               Copy the project's <repo>/.cco/ into this repo (Case B). Skipped + warned
                       if this repo already hosts a different project (ADR-0024 D2). Without it,
                       the repo stays a code-only member (Case A).

Examples:
  cco join my-saas                  # Join as a code-only member (Case A)
  cco join my-saas --name api       # Join under an explicit member name
  cco join my-saas --sync           # Join and receive a config copy (Case B)
```

The joining repo gets **no `.cco/`** (code-only member) unless `--sync`, which copies the
project's `.cco/` into it (respecting the D2 clobber-guard). After joining, commit + push the
updated `project.yml` in each changed member repo, then run `cco sync`. cco knows which members
are synced vs divergent from its per-machine sync-state tracking.

#### `cco init --migrate <project> [--sync]`

Hydrate the current repo's `.cco/` with a project's config migrated from the **legacy vault
backup** (lazy, per-project). This is a **mode of `cco init`**, not a top-level `cco migrate`.

```
Usage: cco init --migrate <project> [--sync]

Arguments:
  project              Legacy project name to migrate from the vault backup

Options:
  --sync               Propagate the migrated config to all member repos
                       (symmetric to `cco join --sync`)

Examples:
  cco init --migrate my-saas           # Migrate one project into this repo (Case A)
  cco init --migrate my-saas --sync    # Migrate and propagate to member repos (Case B)
```

The first run on a machine **backs up** the legacy vault (into STATE) and prints migration
instructions on any command. The eager global config migration is owned by `cco update`;
this per-project path reads from that backup. A profile→tag prompt is offered per project
during migrate.

---

### 3.4b `cco forget <project>`

Deregister a project on this machine: remove cco's internal id-keyed state — the STATE index
entry (membership + path), the per-user tags, install provenance (DATA), and the project's
STATE/CACHE — **without** touching the repo or its committed `<repo>/.cco/` by default. The
inverse of `cco init`/`cco join` (ADR-0021).

```
Usage: cco forget <project> [-y] [--purge]

Arguments:
  project              Name of the project to deregister

Options:
  -y, --yes            Skip the deregistration confirmation prompt
  --purge              Also delete the committed <repo>/.cco/ of every member repo this project
                       OWNS (with a backup first); the explicit consent for that deletion

Examples:
  cco forget old-service
  cco forget old-service -y
  cco forget old-service --purge      # also delete owned .cco/ dirs (backed up first)
```

`cco forget` previews what it will remove, then asks for confirmation (skip with `-y`; in a
non-interactive shell `-y` is required). A member repo shared with another project keeps its
path entry — only entries unique to the forgotten project are dropped.

By default the repo and its committed config are untouched, so a later `cco resolve --scan` (or
`cco start` from the repo) re-registers it. The one thing that does not auto-return is the
project's user-authored tags — re-tag if you resume the project.

**`--purge`** additionally deletes the committed `<repo>/.cco/` of every member repo the project
**owns** (its `project.yml` `name:` == this project) — a repo that hosts a **different** project,
is **shared** with another project, or is **unresolved** here is left untouched. Each deletion is
preceded by a **backup tar** into STATE and a warning if the `.cco/` has uncommitted changes;
`--purge` is the explicit consent (no extra prompt; works non-interactively, like `-y`), while an
interactive run without it asks before deleting and a non-interactive run without it skips the
deletion.

---

### 3.5 Listing projects → `cco list project`

The per-noun `cco project list` verb was **removed** (ADR-0029 D1): listing is now
unified under `cco list` (§3.5b). Running the old verb prints a one-line redirect.

```
cco list project             # projects only (NAME · REPOS · STATUS)
cco list                     # all resources, grouped by kind
cco list project --tag work  # projects carrying the "work" tag
```

**Implementation** (under `cco list project`):
- List projects registered in the machine-local index (`<state>/cco/index` `projects:` map)
- Parse each repo's `<repo>/.cco/project.yml` for repo count
- Resolve each project's session STATUS (`running` | `stopped` | `unknown`) by the
  `cco.project` label — see §3.6

---

### 3.5b `cco list` / `cco tag`

Per-user tags replace the removed vault profiles. Tags are **multi-valued per resource** and
**per-user** — they live in a machine-local-but-synced registry (`<data>/cco/tags.yml`, the
DATA bucket) and are never written into `project.yml`/`pack.yml` or shared with third parties.

#### `cco list [<kind>] [--tag <t>] [--sort kind|name|tag] [--reverse]`

The single listing surface (ADR-0029 D1). With no argument it prints a compact
cross-resource index — every project, pack, template, llms entry and remote,
grouped by kind, with a **TAGS** column. `cco list <kind>` narrows to one kind
(with its richer per-kind view); `--tag` filters by tag, globally or within a kind.
Long names are ellipsized so columns stay aligned in any terminal width.

```
Usage: cco list [<kind>] [--tag <t>] [--sort kind|name|tag|status] [--reverse|-r]
                [--include-internal]

Arguments:
  <kind>               One of: project | pack | template | llms | remote
                       (plural forms accepted, e.g. `packs`)
                       builtin — the internal sessions (see below)

Options:
  --tag <t>            Show only resources carrying tag <t>
  --sort <field>       Order by kind (default), name, tag, or status
                       (--sort tag: untagged resources sort last, then by name;
                        --sort status: running sessions first, then by name)
  --reverse, -r        Reverse the chosen order
  --include-internal   Also list internal built-ins even when stopped

Examples:
  cco list                     # All resources, grouped by kind (KIND · NAME · STATUS · TAGS)
  cco list packs               # Packs only, with resource counts and tags
  cco list --tag work          # Every resource tagged "work"
  cco list project --tag work  # Projects tagged "work"
  cco list --sort tag          # Group resources by their first tag
  cco list packs --sort name -r  # Packs, name descending
  cco list --include-internal  # Also show config-editor / tutorial (any status)
  cco list builtin             # Only the internal built-ins, with status
```

**Internal built-ins** (KIND `builtin`). The reserved framework sessions
`config-editor` and `tutorial` are launched by name (`cco start config-editor`),
not registered projects, so they are not index rows. `cco list` still surfaces
them by their fixed names as KIND `builtin`, showing their session **STATUS** —
by default only when **running** (so the list stays uncluttered), and always
(any status) under `--include-internal` or the explicit `cco list builtin`. They
carry no tags and are never scope-hidden (framework sessions, not your config).

> `--sort`/`--reverse` always render the compact index (KIND · NAME · STATUS · TAGS), even
> when a `<kind>` is given — so `cco list packs --sort tag` sorts packs by tag.

> The per-noun `cco project|pack|template|llms|remote list` verbs were removed;
> each prints a one-line redirect to `cco list <kind>`. Full detail for one
> resource stays on `cco <kind> show <name>`.

#### `cco tag add` / `cco tag remove`

Add or remove a per-user tag on a resource (writes the DATA tag registry). The
kind is auto-detected; pass `--pack`/`--project`/`--template` to disambiguate.

```
Usage: cco tag add    <name> <tag> [--pack|--project|--template]
       cco tag remove <name> <tag> [--pack|--project|--template]   (alias: rm)

Examples:
  cco tag add    my-saas work
  cco tag remove my-saas work
  cco tag rm     my-saas work        # `rm` is a kept alias of `remove`
```

Tags are organizational only; they carry no privilege and never affect resolution or sharing.

---

### 3.5c `cco whoami`

Report the **current session's** resolved access state, so an agent (or you) can tell what
it may read and write without probing the shim by trial and error. Read-only: it consumes
the session's own environment, never the filesystem or the internal store. Available at
every read level; refused only at `cco_access=none`, where `cco` itself is refused (§3.2).

```
Usage: cco whoami
```

On the **host** there is no session envelope, so it opens with one line — *"Not in a cco
session (host context) — cco runs unrestricted here."* — followed by a `cco CLI` identity
block, printed **before** the developer-sandbox block (§3.34):

| Field | Contents |
|-------|----------|
| `version` | Read from `package.json` at the package root — the same source `cco --version` reads. |
| `provenance` | `npm` / `brew` / `clone` / `unknown`, derived from where `REPO_ROOT` resolves to. |
| `REPO_ROOT` | The resolved framework tree (the target of `bin/cco`'s readlink loop). |

This exists because neither existing oracle discriminates which `cco` is actually
running: `cco --version` returns the same string from an npm install and from a clone,
and `which cco` reports PATH order, not the tree the script resolved through its
symlinks. Any field that can't be determined renders the literal `unknown` — `version`
when `package.json` is missing or unreadable, `provenance` when `REPO_ROOT` matches
none of npm's, Homebrew's, or a git clone's layout, and `REPO_ROOT` when it isn't set.

**In a session** it prints four blocks and a closing note:

| Block | Contents |
|-------|----------|
| **Session** | `identity` (the project name) · `editing target` (config-editor's `--project` targets, only when set) · `code repos` (mounted repos, or `— (config only)`) · `image built from` (the source ref baked into the image at build time) · `launched by` (the cco **on the host** that started this session, and how that cco was installed) |
| **Access** | `level` — the **preset name** when the resolved triple is symmetric, else `custom (global=…,current=…,others=…)`, which is the copy-pasteable `--cco-access` value · `triple` (`G`/`Pc`/`Po` + read/write scope) · `claude_access` with **both** its `(Cr,Cp,Cg,Co)` triple and its `entries` classes · `show_host_paths`. A **Resolved cells** block then lists every file whose governance differs from its tree — chiefly `CLAUDE.md`, which is `ask` on two trees that are otherwise `ro`. |
| **Config trees (.cco)** | `rw` / `ro` / `—` per tree: project config (`<repo>/.cco`), personal store + registry (`~/.cco`), llms cache, and other projects' config (shown only when `Po ≥ ro`) |
| **Authoring trees (.claude)** | `rw` / `ro` / `—` per tree: repo-native `Cr`, project `Cp`, global `Cg`, and other projects' `Co` (shown only when `Co = rw`) |

The closing **Enforcement** note restates that the internal store sits behind the
ADR-0047 privilege boundary: these values are enforced by the setuid `cco-svc` helper
(a raw read of the store fails), not merely by output filtering.

> `image built from` is the line to check before trusting a probe: a `lib/` edit is
> invisible to any store-touching verb until the next `cco build`, so it names the ref
> the running image was built from rather than the working tree.

> **`launched by` and `image built from` answer different questions, and they diverge.**
> `launched by` is the cco **on the host** that started this session — e.g.
> `cco 0.6.0 (clone)`; `image built from` is the cco **inside the container** it started.
> They are separate artefacts: upgrading the CLI without rebuilding the image leaves a
> session running the older orchestrator, which is exactly what the pair makes visible.
> It renders `unknown` on a session started by a cco that predates this record — never a
> fabricated value.
>
> ⚠ **`launched by` is diagnostic, never a permission.** It is carried by the container
> environment, which an in-session agent can overwrite; nothing in cco gates on it. Every
> access decision is taken on the host before the container exists.

---

### 3.6 `cco stop [project]`

Stop a running session.

```
Usage: cco stop [project]

Arguments:
  project     Stop specific project session. If omitted, stop all.

Examples:
  cco stop my-saas
  cco stop              # Stop all running sessions
```

**Implementation**: session identity is the compose **`cco.project` label**, not the
container name. `cco start` launches with `docker compose run --rm`, which discards
`container_name`, so a `name=cc-…` filter never matches a live session.

```bash
# Specific project
docker ps --filter "label=cco.project=<project>" --format '{{.ID}}' | xargs docker stop

# All sessions
docker ps --filter "label=cco.project" --format '{{.ID}}' | xargs docker stop
```

`cco stop` also reconciles the STATE running registry (dropping the marker for each
session it stops) and clears that project's generated runtime state in CACHE
(`browser.json`, `.browser-port`, `github.json`).

---

### 3.7 `cco chrome [start|stop|status]`

Manage a Chrome debug session on the host for browser automation. Chrome runs on the host OS with remote debugging enabled, and the container connects to it via `chrome-devtools-mcp`.

```
Usage: cco chrome [start|stop|status] [OPTIONS]

Subcommands:
  start    Launch Chrome with remote debugging (default)
  stop     Kill the debug Chrome process
  status   Check if CDP endpoint is reachable

Options:
  --project <name>   Auto-detect port from project runtime state
  --port <n>         Explicit CDP port (default: 9222)

Examples:
  cco chrome                          # Launch Chrome on default port 9222
  cco chrome start --project my-saas  # Launch on the port assigned to my-saas
  cco chrome status                   # Check if Chrome is reachable
  cco chrome stop                     # Kill the debug Chrome process
```

**Port resolution priority**:
1. `--port <n>` — explicit flag
2. `--project <name>` → reads the project's generated `managed/.browser-port` in CACHE
   (`<cache>/cco/projects/<id>/managed/.browser-port`, the effective runtime port)
3. `--project <name>` → falls back to the project's `<repo>/.cco/project.yml` `browser.cdp_port`
4. Default: `9222`

**Notes**:
- This command runs on the host, not inside the container
- Chrome is launched with `--user-data-dir=$HOME/.chrome-debug` (isolated profile)
- `--remote-allow-origins=*` is set to allow container connections
- If the container is not running, a warning is shown but the port is still used

---

### 3.8 `cco pack create <name>`

Create a new knowledge pack scaffold.

```
Usage: cco pack create <name> [OPTIONS]

Arguments:
  name                 Pack name (lowercase letters, numbers, and hyphens only)

Options:
  --template <name>    Template to use (default: base). See `cco list templates`

Examples:
  cco pack create react-guidelines
  cco pack create devops-tools
  cco pack create my-pack --template custom-layout
```

**Flow**:

```
1. VALIDATE
   - Global config exists (check_global)
   - Name matches pattern: ^[a-z0-9][a-z0-9-]*$
   - ~/.cco/packs/<name>/ does not already exist

2. CREATE directory structure
   - ~/.cco/packs/<name>/
   - ~/.cco/packs/<name>/knowledge/
   - ~/.cco/packs/<name>/skills/
   - ~/.cco/packs/<name>/agents/
   - ~/.cco/packs/<name>/rules/

3. GENERATE pack.yml
   - Scaffold with name field and commented-out sections
     for knowledge, skills, agents, rules

4. PRINT
   - "Pack created at ~/.cco/packs/<name>/"
   - Hint: subdirectory purposes and how to declare resources
```

---

### 3.9 Listing packs → `cco list packs`

The per-noun `cco pack list` verb was **removed** (ADR-0029 D1) → use `cco list
packs` (resource counts) or `cco list` for all kinds. The old verb prints a
one-line redirect.

```
cco list packs               # NAME · KNOWLEDGE · SKILLS · AGENTS · RULES · TAGS
cco list packs --tag infra   # packs carrying the "infra" tag
cco list packs --sort tag    # packs ordered by tag (via the compact index)
```

**Implementation** (under `cco list packs`):
- Iterates directories under `~/.cco/packs/`
- Parses each `pack.yml` for knowledge files, skills, agents, and rules counts
- Displays a formatted table with resource counts (shows `0` when a category is empty),
  a per-user **TAGS** column (`—` when untagged), and a NAME column sized to the
  widest pack name (long names ellipsized so the count columns stay aligned)
- Sorting/filtering by tag is served by the compact index (`--sort tag` / `--tag`)

---

### 3.10 `cco pack show <name>`

Show detailed information for a knowledge pack.

```
Usage: cco pack show <name>

Arguments:
  name                 Pack name to inspect

Examples:
  cco pack show react-guidelines
```

**Flow**:

```
1. VALIDATE
   - ~/.cco/packs/<name>/ exists
   - pack.yml exists (warns if missing)

2. DISPLAY
   - Pack name (from pack.yml 'name' field)
   - Knowledge: source directory (if set) and file list with descriptions
   - Skills: list of skill names
   - Agents: list of agent files
   - Rules: list of rule files
   - Used by projects: scans all projects for packs referencing this name
```

---

### 3.11 `cco pack remove <name> [-y] [--force]`

Remove a knowledge pack and its id-keyed internal state. Follows the uniform
destructive-confirmation contract (ADR-0029 D2): it previews the cascade, then
confirms.

```
Usage: cco pack remove <name> [-y] [--force]

Arguments:
  name                 Pack name to remove

Options:
  -y, --yes            Skip the confirmation prompt
  --force              Remove even if the pack is still used by a project
                       (overrides the in-use block; implies -y)

Examples:
  cco pack remove old-pack            # preview + confirm
  cco pack remove old-pack -y         # skip the prompt
  cco pack remove shared-pack --force # remove an in-use pack
```

**Flow**:

```
1. VALIDATE
   - ~/.cco/packs/<name>/ exists

2. PREVIEW the cascade
   - packs/<name>/ + DATA install-provenance + STATE merge base/meta + tag binding

3. CHECK usage (the in-use block)
   - Scan all projects for references to this pack
   - If used by projects: warn, and require --force to remove anyway

4. CONFIRM (ADR-0029 D2)
   - Interactive [y/N] (default No); -y/--yes skips (--force, the in-use override, implies -y)
   - Non-interactive without -y → die ("re-run with -y"); never a silent rm

5. REMOVE
   - rm -rf the pack + its DATA/STATE state + tag binding
   - "Pack '<name>' removed"
```

The same confirm contract (preview → `[y/N]` → `-y/--yes` to skip → die when
non-interactive without `-y`) governs `cco llms remove`, `cco template remove`,
`cco remote remove`, and `cco forget` (its reference model). `--force` is the
**in-use override** (step 3) and exists only where a removal can actually be
blocked — `cco pack remove` and `cco llms remove`; `cco forget`,
`cco template remove` and `cco remote remove` have no such block and accept only
`-y/--yes` (ADR-0029 D2).

---

### 3.12 `cco pack validate [name]`

Validate pack structure and configuration.

```
Usage: cco pack validate [name]

Arguments:
  name                 Pack name to validate (optional; validates all packs if omitted)

Examples:
  cco pack validate react-guidelines
  cco pack validate                      # Validate all packs
```

**Flow**:

```
1. VALIDATE (per pack)
   - pack.yml exists
   - pack.yml has valid top-level keys (name, knowledge, llms, skills, agents, rules)
   - 'name' field is present and matches directory name (warns on mismatch)
   - Knowledge source directory exists (if specified)
   - Skill directories exist under skills/ for each declared skill
   - Agent files exist under agents/ for each declared agent
   - Rule files exist under rules/ for each declared rule
   - Each referenced llms is installed; if missing it prints an executable
     remedy ('cco llms install <url> --name <n>') when the entry carries a url,
     or flags a share-readiness gap ('has no url coordinate') when it does not

2. RESULT (greppable, matching `cco project validate`, ADR-0023 D2)
   - One "<name>: <reason>" line per finding — no inline ✗/⚠ symbols
   - A summary line: "validate: N issue(s) [error=E warning=W]"
   - A name/dir mismatch is a warning (non-fatal); everything else is an error
   - A valid pack prints "Pack '<name>' is valid"; exit 1 if any pack has errors
```

---

### 3.13 `cco project show <name>`

Show detailed information for a configured project.

```
Usage: cco project show <name>

Arguments:
  name                 Project name to inspect

Examples:
  cco project show my-saas
```

**Flow**:

```
1. VALIDATE
   - The project is resolvable (its host repo's <repo>/.cco/project.yml exists)

2. DISPLAY
   - Name and description (from project.yml)
   - Repos: list with path existence check ([missing] marker for absent paths),
     and each member's role: host / synced copy / divergent / code-only member
   - Referenced-by: other projects that mount this repo's PATH (path-based reverse
     lookup — ADR-0051 D5; "same resource" is path coincidence, not name)
   - Extra mounts: list by LOGICAL NAME → container target, with the resolved
     source ([unresolved] marker when no path is bound). The logical name is the
     key `cco path` and `cco extra-mount rename` take
   - Packs: list with existence check ([not found] marker for absent packs)
   - Docker config: auth method, ports, network name
   - Status: the session state `running` | `stopped` | `unknown`, by the `cco.project`
     label (`unknown` = the running registry is unreachable, never a false `stopped`)
   - ⚠ passive badge: unresolved/unreachable references, if any
```

**Repo↔project introspection (ADR-0024 D5)**: `cco project show` reports, for the project's
repos, the project each repo **hosts**, the projects that **reference** it, and each member's
sync state (host / synced / divergent / code-only) — derived from the index `projects:` map
(forward + reverse lookup) and the per-machine sync-meta. There is no separate top-level verb.

---

### 3.13b `cco project rename [<old>] <new>`

Rename a project. A project's identity is its `project.yml` `name:` — the same string keys the
machine-local index, the per-user tags, and the internal STATE/CACHE/DATA directories — so a
rename is a multi-store **identity re-key**, not a single-file edit (ADR-0031).

```
Usage: cco project rename [<old>] <new>

Arguments:
  old    Project to rename (omit to rename the cwd's project)
  new    New project name (lowercase letters, numbers, hyphens; not reserved, not in use)

Options:
  -y, --yes    Skip the confirmation prompt

Examples:
  cco project rename old-name new-name   # explicit
  cco project rename new-name            # rename the project hosting the cwd
```

**What it re-keys**: the `project.yml` `name:` in **every** member repo's `.cco/`, the index
`projects:` membership (members preserved), the DATA tags, and the
`<state|cache|data>/cco/projects/<name>/` directories.

**Strict member resolution**: the rename **refuses** unless every member repo is resolved on this
machine (run `cco resolve` first). A partial `name:` rewrite would leave the project's repos
disagreeing on identity, and `cco sync`'s clobber-guard would then permanently skip the
un-rewritten members. For a single-repo project this is always satisfiable from within the repo.

**After renaming**, commit + push the updated `.cco/project.yml` in each member repo and run
`cco sync` — the cross-repo edits live in your git working trees (cco delegates them to git, P17).

---

### 3.13c `cco repo rename` / `cco extra-mount rename` (ADR-0050)

Rename a **repo** or **extra_mount**. Their name is a **per-project label** for a host path —
identity is the path, the name is a label local to one project (ADR-0051) — so a rename is
**project-scoped and path-anchored**: it re-keys **only the current project's** index binding and
that project's `project.yml` entry. Another project that binds the *same name to a different path*
is a different resource (untouched), and another project labeling the *same path* keeps its own
label. This never renames a **project** of the same name (use `cco project rename` for that).

```
Usage: cco repo rename [<old>] <new>          # cwd-first when <old> omitted
       cco extra-mount rename <old> <new>

Options:
  -y, --yes        Skip the confirmation prompt
      --move-dir   (repo/extra-mount) also move the on-disk directory
                   (basename must equal <old>; default is name-only)
```

- **cwd-first** (`cco repo rename <new>`): renames the repo hosting the working directory.
  `extra-mount rename` always takes an explicit `<old> <new>`.
- **Directory move** is opt-in: by default only the logical name is re-keyed (the working tree, its
  git identity, and the url/ref coordinate are unchanged). Interactively you are asked whether to
  also `mv` the directory (default No), offered only when its basename equals `<old>`; `--move-dir`
  drives the move non-interactively. External references to the old path are **not** updated.
- **Strict**: the member must be resolved on this machine; multi-repo projects rewrite the entry in
  every owned member's `project.yml` copy — commit + push each and run `cco sync` afterwards.

**Renaming pack / template / remote** — `cco pack rename <old> <new>` re-keys the pack store dir
(+ `pack.yml name:`), its DATA/STATE sidecars and tags, and fans out the `packs[]` reference across
**every** referencing project (pack names stay globally scoped; strict — all referencing projects
must be resolved). `cco template rename` / `cco remote rename` re-key their user-template store /
url-registry+token similarly. All are kind-scoped: a rename touches only its own kind's stores.
`cco remote rename` is **host-only** — re-keying the token is a credential operation, and the
token store never crosses into a session (see §3.2).

---

### 3.13d `cco project save` / `cco project status` / `cco project history`

**Version this repo's `<repo>/.cco/` config, see what is not saved yet, and read the history back** —
without needing to know git, the pathspec, or where the config lives. `status` answers *what have I
not saved*, `history` answers *what did I save* — the same distance `git status` keeps from
`git log`. The twins for the personal store are `cco config save` / `status` / `history` (§3.21).

Run either from anywhere inside the repo; cco walks up to the directory that holds
`.cco/project.yml`. That directory does **not** have to be the top of the repository — a service
inside a monorepo, or a repo adopted below its root, works the same way, and every path these verbs
print is relative to the repository root so you can open it.

#### `cco project save [-m <msg>]`

```
Usage: cco project save [-m <message>]

Options:
  -m, --message <msg>    Commit message (default: "project config update")

Examples:
  cco project save
  cco project save -m "tighten the review rules"
```

`-m ""` is refused rather than quietly replaced by the default — the message lands in *your* git log,
among your code commits, so cco does not write one you did not.

**Only `.cco/**` is staged and committed.** Whatever else is dirty in your working tree — or
that you had **already staged** — is left exactly as it was: not committed, not unstaged. That
is the whole point of the verb, and the reason you can run it mid-task.

Before anything is staged, three barriers run:

| Barrier | What happens |
|---|---|
| `.cco/.gitignore` missing, or not ignoring `secrets.env` / `*.env` / `*.key` / `*.pem` / `.credentials.json` | **refuses** and prints the lines to add. cco does **not** write that file — it is a versioned file in *your* repository, and authoring it would put an unrequested change inside the commit you asked for |
| an ignore rule anywhere keeps `.cco/project.yml` or `.cco/.gitignore` out of the commit | **refuses**, and names **the rule that actually fires** — its pattern, and the file and line it lives on. A save that drops your config's identity, or the barrier every clone of it inherits, is not a save; and if you are deliberately keeping `.cco/` out of git, that is a supported choice, but then there is nothing to save |
| a secret-shaped file staged under `.cco/` (filename *or* content; `*.example` exempt) | **refuses**, unstages `.cco/` only, and names the offending path. If that path is one you had already committed, the fix it offers is `git rm --cached` — untracking it — rather than moving it somewhere it already is |

⚠ **Deleting a secret is not staging one.** The scan asks what this commit would *add*, so a save
whose only change is that you removed `.cco/secrets.env` **succeeds** — that is the outcome you
wanted, and refusing it would have sent you after a fix you had already made.

All of them are reported **in one go**, so you never fix one and discover the next on the retry.
Coverage is decided by **asking git whether a rule exists**, not by reading the file — so a
directory-wide pattern, or one inherited from anywhere in your ignore chain, counts. A file you had
already **committed** before adding the rule is a different case: git tracks it regardless of the
rule, so `save` reports it as a `note` and **proceeds**. It is already in your history, and the save
is not what put it there. `git rm --cached <path>` stops future commits from carrying it — it does
**not** rewrite the commits already made.

A repo that is not under git is refused too: cco does not `git init` a repository it does not own.

In a **multi-repo project**, the save covers the repo you ran it in and then tells you what it
did not cover — which other member repos still have an uncommitted `.cco/`, and (separately)
whether the members carry **divergent** config content, which is a `cco sync` question rather
than a commit one. The two are reported apart because a repo can be committed *and* divergent.

#### `cco project status [--full]`

**What would `cco project save` commit, and would it succeed?** Nothing is written, staged or
changed — run it as often as you like.

```
Usage: cco project status [--full]

Options:
      --full             Also show the diff of each change

Examples:
  cco project status
  cco project status --full
```

Each line is a file and its fate in that commit — `M` modified, `A` new, `D` deleted:

```
app/.cco — 3 file(s) to save:
  M  project.yml
  A  claude/rules/naming.md
  D  claude/rules/style.md

  → cco project save
```

What it lists is **exactly what `save` would commit**, which is not the same as what `git status`
would show you: files git ignores are absent (save skips them too), and so is everything outside
`.cco/`, however dirty your working tree is.

If a save would be **refused**, `status` says so and **still answers**, at exit 0 — it is the fastest
way to find out *why*, in the same words the refusal uses, and it never writes anything for you. It
covers **both** refusal paths: the `.cco/.gitignore` barrier (missing, incomplete, or satisfied only
because your root `.gitignore` swallows `.cco/` whole) **and** the secret scan, run over the very set
listed below it. When either would refuse, the closing `→ cco project save` hint is withheld —
a preview that pointed you at a command destined to fail would be worse than none.

A **tracked** file that a rule covers is reported here too, below the list. That one is not a
refusal — the hint stays and the save works — it is simply where you find out, without having to run
a save to be told.

`status` never reports a config as **clean** while any of this stands: having nothing to commit is not
the same as being saved, and the difference is exactly what you came to the command for.

With `--full`, the diff of a file flagged as secret-like is **withheld** — you get one line naming the
pattern that matched instead. A preview that tells you a file is a secret and then prints it has
published the very thing it warned about. `*.example` skeletons are exempt: they exist to be read.

A clean config names its last save, so you can tell "nothing to do" from "never saved":

```
app/.cco is clean — nothing to save (last saved 2026-08-21 57b0f1a tighten the review rules)
```

#### `cco project history [-n <count>] [--full]`

```
Usage: cco project history [-n <count>] [--full]

Options:
  -n, --max-count <n>    How many commits to show (default: 10)
      --full             Also show each commit's diff

Examples:
  cco project history
  cco project history -n 30
  cco project history -n 1 --full
```

One line per commit — date, commit, author, message, and **which parts of the config changed**
(`project.yml`, `claude/rules`, …), which is what saves you a second trip to git.

The history is **path-filtered, not marked**: it shows every commit that touched `.cco/`,
including commits that also touched code and commits made by hand long before this verb existed.
A project that has never committed its config is told so, at exit 0 — an empty history is a
normal state, not an error.

**In a session**: `project save` needs an `edit-project` (or wider) session; `project status` and
`project history` are available at every level.

---

### 3.14 `cco project validate [name]`

**Share-readiness validation**: check that a project's config is safe to share via its repo
remote — every referenced id (repo/mount/llms/pack) has a **reachable, machine-agnostic
coordinate**, no real paths leak, and no pack-name collision. Detect-only: it never blocks a
`git push` (ADR-0023 D2).

```
Usage: cco project validate [name] [--all] [--reachable] [-v]

Arguments:
  name                 Project to validate (defaults to the cwd's hosted project)

Options:
  --all                Validate every project in the index
  --reachable          Also probe that each coordinate is currently reachable
  -v, --verbose        Print a line on success too

Examples:
  cco project validate                 # cwd-first: validate the project this repo hosts
  cco project validate my-saas
  cco project validate --all
```

**Flow**:

```
1. VALIDATE (cwd-first; else resolve [name] via the index; --all = every project)
   - project.yml exists and 'name' is present
   - Coordinate gap: a referenced repo / extra_mount / llms with no url (a pack url is
     OPTIONAL — a url-less pack is an authored-in-repo source, never a gap)
   - Machine-agnostic: a url/resource that is a real/absolute host path, plus any forbidden
     path:/source: key (the rejected inline-path flow) — reported, never stripped
   - Uniqueness: a duplicate id within a section
   - Pack collision: a no-url authored pack shadowed by an unrelated same-name global pack
     is an ERROR (silent-wrong-build)
   - --reachable: also probe each coordinate (git ls-remote / HTTP HEAD), offline-tolerant

2. RESULT (exit = numeric max severity, grep-style)
   - exit 0 = share-ready · exit 1 = reachability/coordinate gap (WARN)
     · exit 2 = path leak, duplicate id, or pack collision (ERROR)
   - One greppable "<section>.<id>: <reason>" line per finding + a one-line tally
     [reachability=X agnostic=Y uniqueness=Z collision=W]
   - Detect-only — never blocks the git push path; quiet on success unless -v
```

> This is the **share-readiness** validate. The **orphan-sanitization** of global internal
> state lives in `cco config validate` (§3.21).

---

### 3.15 `cco resolve` / `cco path`

Map a project's **logical names** (repos and extra mounts, declared in `project.yml` with
machine-agnostic coordinates) to **absolute paths on this machine**. Paths live in the
machine-local STATE **index** (`<state>/cco/index`), never in `project.yml` and never committed.
`project.yml` carries logical names + `url`/`ref` coordinates only — there are no `@local`
markers and no per-repo `local-paths.yml`.

Names are **per-project scoped** (ADR-0051): a logical name is a label *within one project*,
not a global key. Identity is the **path** — two projects may bind the same name to different
paths (independent resources), and one path may carry different names in different projects.
The index is version 2 (nested `project_paths: <project> → <name> → path`, plus an `unscoped:`
bucket for project-less `cco path set` pins). A pre-v2 index upgrades transparently on the first
write; nothing to run.

#### `cco resolve [project]`

Resolve each unresolved repo/mount of a project: specify a local path, clone from the
coordinate `url`, or skip.

```
Usage: cco resolve [project]
       cco resolve --all
       cco resolve --scan <dir>

Arguments:
  project              Project to resolve (defaults to the cwd's hosted project)

Options:
  --all                Resolve every project in the index
  --scan <dir>         Auto-discover by scanning <dir> for .cco/project.yml and
                       reconcile (upsert) the index — non-destructive

Examples:
  cco resolve                  # Interactively resolve the cwd's project
  cco resolve my-saas
  cco resolve --all
  cco resolve --scan ~/dev     # Discover + register all projects under ~/dev
```

For each unresolved repo/mount, `cco resolve` offers: **specify a local path** · **clone from
`<url>`** (only when the coordinate carries a `url`) · **skip**. It is **one heal verb for all four
referenced-resource kinds** — repos, extra mounts, **llms**, and **packs** — there is no separate
`cco llms resolve` / `cco pack resolve`:

- a not-installed **llms** offers **install from `<url>`** · **use a different url** · **skip**; the
  content lands in CACHE and the committed `project.yml` url is left untouched.
- a not-installed **pack** (missing from both local layers `~/.cco/packs` and `<repo>/.cco/packs`)
  offers **install from `<url>`** (via `cco pack install --pick`) · **use a different url** ·
  **skip**; a pack already present in a local layer is a clean skip.

**Add-time disambiguation** (ADR-0051 D4): when a repo/mount name you are resolving already
exists in **another** project on this machine, `cco resolve` lists those existing paths and lets
you **reuse one** (the same resource — the path is filled for you) or **specify a different path**
(a homonym — a genuinely different resource). For repos, a candidate whose on-disk `git remote
get-url origin` diverges from the incoming coordinate `url` is flagged *"probably a different
resource"*. A cross-project name match is therefore **not** a collision — only a *same-project*
same-name-different-path clash is refused.

After healing, `cco resolve` prints a **status row per referenced resource** (`✓ resolved` /
`⚠ unresolved [+url]`) across all four kinds, so it always shows the complete picture — not only the
references it prompted for. Nothing ever hard-blocks: an unresolved reference is a conscious-skip
(warn), never an abort (P14). `cco start` invokes this **same** surface before launch (one entry
point — no duplicated resolution loop).

`--scan` is **non-destructive**:
it upserts each discovered project's `name → path` bindings (scoped to that project) + `repos[]`,
never deletes out-of-`<dir>` mappings or manual `cco path set` overrides, and on a same-project
name-already-bound-to-a-different-path conflict it warns and keeps the existing mapping (AD5′). A
member SHARED across scanned projects (listed by A, hosted by B) is bound under each referencing
project too, to the same path. There is no `--prune` in v1. `cco resolve --scan` also bootstraps a
fresh machine (populates an empty index).

#### `cco path set` / `cco path list` (advanced)

The low-level index editor — fix divergence, point to a moved directory, register an external
install. The index is **internal** (P1/P6), so `cco path` is **demoted** (ADR-0029 D4): it is
**not listed in `cco help`** and is documented under `cco resolve --help` as an advanced
override. The command itself is unchanged — normal users meet only `cco resolve`.

```
Usage: cco path set <name> <path>
       cco path list

Examples:
  cco path set backend ~/dev/backend     # Bind logical name → absolute path
  cco path list                          # Show all name → path mappings
```

Manual index edits are allowed but discouraged — prefer `cco resolve`. `cco path set` binds the
name **in the project hosting the cwd** if you run it inside one; run outside any project it lands
in the project-less `unscoped:` bucket. A logical name maps to one absolute path **per project**
(different projects may bind the same name to different paths — ADR-0051); only a same-project
same-name-different-path clash is refused. If the name diverges from the directory basename,
`cco path set` prints a hint (`cco repo rename` aligns them). The index stores **absolute paths
only**: every write is normalized (`~`/`$HOME` expanded, and one pair of surrounding quotes
stripped so a pasted `'/my/repo'` or `"/my/repo"` resolves to the literal directory) and a value
that cannot be made absolute is refused. `cco path list` labels each row with its owning project and prints one
**TAB-separated** `[project] name<TAB>path` row (a bare, unbracketed label is an unscoped entry),
normalizes each value for display, and flags any stale non-absolute entry (e.g. a legacy `@local`)
as `⚠ malformed`; run `cco update` (which normalizes the index) or `cco resolve --scan <dir>` to
clean it.

In a **container session** each row is scoped by its owning project, exactly like `cco list project`:
the current project's rows are always shown; rows owned by **other** projects — and rows stored
under **no** project (the project-less `unscoped:` bucket) — require a `read-all` session and are
otherwise hidden and counted in the notice. A **bare** (unbracketed) row is stored under no project,
but if the current project actually resolves through it (a name it declares and does not otherwise
bind) it stays visible, because it is one of *this* session's own mounts — the bracket means "stored
under a project", not "in use by one". Nothing changes on the host or at `read-all`.

---

### 3.16 `cco update [OPTIONS]`

Run pending migrations, discover available updates, and notify of new features.

`cco update` performs three categories of operations:

1. **Migrations** (automatic): run pending migration scripts from `migrations/`
   for structural/breaking changes. Always run on global + all projects. `cco update`
   also owns the **eager global migration** from a legacy vault: it populates `~/.cco`
   from the first-run vault backup (after backing it up non-destructively). Per-project
   migration is lazy via `cco init --migrate`.
2. **Config discovery**: compare framework sources against the saved base to detect
   available updates to opinionated files (rules, agents, skills).
3. **Changelog**: report additive changes (new features) from `changelog.yml`.

> **`cco update` does not upgrade the engine.** It migrates and discovers config
> for the cco version you already have; it never replaces the `cco` binary or the
> framework tree. At the end of a run it detects how cco was installed (npm /
> Homebrew / source clone) and prints the matching engine-upgrade command — e.g.
> `npm update -g @claude-orchestrator/cco && cco update` for an npm install, or
> `git -C <repo> pull && cco update` for a source clone.

Migrations and discovery are read-only by default — opinionated file changes
require explicit `--sync` to apply interactively. The merge ancestors (`base/`) and
update metadata (`meta`) are kept in machine-local STATE
(`<state>/cco/projects/<id>/update/`, global at `<state>/cco/global/update/`), never in
the committed `<repo>/.cco/`.

```
Usage: cco update [OPTIONS]

Runs pending migrations (global + all projects) and shows available updates.
Checks both framework defaults and remote sources for installed projects/packs.

Modes:
  (default)           Run migrations + show available config updates + changelog
  --check             List installed resources (packs/templates) with an upstream update
  --sync [scope]      Run migrations + interactively sync config from framework defaults
  --diff [scope]      Run migrations + show config update summary (or full diffs if scoped)
  --diff --all        Run migrations + show full diffs for all scopes
  --news              Show details of new features and additive changes

Scope (for --sync and --diff):
  (omitted)           Global + all projects
  global              Global config only
  <project-name>      One specific project only (no global)

Options:
  --offline           Skip remote source checks (framework-only discovery)
  --no-cache          Force fresh remote version check (ignore cache)
  --force             Non-interactive sync: overwrite all files with framework version
  --keep              Non-interactive sync: keep all user files, update base only
  --no-backup         Skip .bak file creation (with --sync)
  --local             Escape hatch (with --sync <project>): apply framework defaults
                      directly on an installed project
  --dry-run           Preview pending migrations without running
  --help              Show this help message

Non-interactive mode:
  When stdin is not a TTY, --sync defaults to (S)kip for all files.

Migrations run automatically in all modes (except --news and --dry-run).
Config sync (--sync) covers opinionated files: rules, agents, skills,
and other framework defaults that you may have customized.

Examples:
  cco update                  # Run migrations + eager vault migration + available updates
  cco update --check          # List packs/templates with an upstream update
  cco update --diff           # Summary: file names + status per scope
  cco update --diff global    # Full diffs for global config only
  cco update --diff myapp     # Full diffs for one project
  cco update --diff --all     # Full diffs for everything
  cco update --sync           # Interactively sync all config from defaults
  cco update --sync global    # Sync global config only
  cco update --sync myapp     # Sync one project only (no global)
  cco update --news           # Show new features and examples
  cco update --dry-run        # Preview pending migrations
  cco update --offline        # Skip remote checks
```

**Discovery-flag division of labor**: four surfaces answer different "what would change?"
questions — `--check` (is a newer **upstream** available for an installed pack/template?,
DATA `source`-driven, read-only, exit 0), `--diff`/`--news` (what would the **framework
defaults** change?), and `--dry-run` (what migrations would run?). `--check` and `--diff`
do not overlap in source.

**`--check`**: lists installed packs/templates with an available upstream update, driven by
the install provenance in DATA (`<data>/cco/{packs,templates}/<name>/source`) and gated on
local-install presence. Three-state output (*not installed here* / comparable / indeterminate),
one greppable line per resource, always exit 0. Note: **projects do not install/update** —
a project's config travels with its code repo's own git remote, so projects are not part of
the upstream-update surface.

**Remote checks**: by default, `cco update --check` checks sharing-repo upstreams using
`git ls-remote` (lightweight, no clone). Results are cached for 1 hour. Use `--offline` to
skip, `--no-cache` to force a fresh check.

**Update sources**: `cco update` uses native framework sources: `defaults/global/`
for global config, `templates/project/base/` for base project files, and
`templates/project/<name>/` for native template-specific files. User templates are not
touched. `project.yml` is fully user-managed and not tracked by the update system (new fields
are additive with code defaults; schema changes use migrations).

**Migration scopes**: `global`, `project`, `pack`, `template`. Migrations always
run on all scopes — they are not filtered by `--sync`/`--diff` scope.

**Flow**:

```
0. FIRST-RUN VAULT MIGRATION (eager, global scope)
   - The first run on a machine backs up any legacy vault (into STATE), non-destructive
   - `cco update` then populates ~/.cco from the backup (.claude, packs/, templates/,
     setup scripts, languages, secrets.env) and decomposes the global metadata into STATE
   - Vault removal is offered only here, default keep (manual fs-delete instructions printed)

1. RUN MIGRATIONS (always global + all projects)
   - Global: migrations/global/ → ~/.cco/
   - Pack: migrations/pack/ → each ~/.cco/packs/*/ (meta in STATE)
   - Template: migrations/template/ → each ~/.cco/templates/*/ (meta in STATE)
   - Project: migrations/project/ → all projects (per-repo <repo>/.cco/, meta in STATE)
   - --dry-run: list pending migrations without running

2. NOTIFY additive changes (dual-tracker)
   - Discovery (`cco update`): shows entries where id > last_seen_changelog,
     updates last_seen_changelog only
   - News (`cco update --news`): shows entries where id > last_read_changelog,
     updates BOTH last_read_changelog AND last_seen_changelog

3. DISCOVER opinionated file updates
   - For each opinionated file, compare the saved STATE base vs framework source
   - Report available updates (read-only, no file changes)
   - Scope: default mode always checks global + all projects

4. SYNC (only with --sync)
   - Scope: global + all projects, or filtered by scope argument
   - For each file with available update:
     - User unchanged + framework changed: offer Apply/Skip/Diff
     - Both changed: offer Merge/Replace/Keep/Skip/Diff
   - 3-way merge via `git merge-file`:
     - Clean merge (no overlapping edits): auto-applied
     - Conflicts: file written with conflict markers, user resolves manually
   - Conflict resolution options:
     - (M)erge [default]: write file with markers, resolve manually
     - (E)dit: write + open in $EDITOR to resolve now
     - (R)eplace: overwrite with framework version + .bak
     - (K)eep: keep user version unchanged
     - (S)kip: defer to next run
   - If conflict markers remain after M/E: the STATE base is updated (no re-merge
     loop), but `cco start` blocks until markers are resolved
   - .bak created for each modified file (unless --no-backup)
   - The STATE base is updated to reflect the applied framework version
   - Non-interactive fallback: defaults to Skip (no silent changes)
   - Use `cco clean` to remove .bak files after reviewing

6. PRE-START SAFETY CHECK
   - `cco start` scans global and project .claude/ dirs for conflict markers
   - If unresolved `<<<<<<<` markers found: start is blocked with error
   - Forces user to resolve conflicts before launching a session
```

---

### 3.17 `cco pack install <url>`

Install packs from a remote **sharing repo** (a git repo whose layout holds `packs/` +
`templates/`, discovered structure-based — there is no `manifest.yml`). Installed packs land
in `~/.cco/packs/`.

```
Usage: cco pack install <source> [OPTIONS]

Arguments:
  source               A git URL of the sharing repo, or the name of a remote
                       registered with `cco remote add` (§3.28). A URL may carry
                       an `@<branch-or-tag>` suffix to pin the ref.

Options:
  --pick <name>        Install only a specific pack from the repo
  --token <t>          Authentication token for private repos
  --force              Overwrite existing pack with the same name

Examples:
  cco pack install https://github.com/team/cco-sharing
  cco pack install https://github.com/team/cco-sharing@v1.2
  cco pack install team --pick react-guidelines      # `team` = a registered remote
  cco pack install https://github.com/team/cco-sharing --token ghp_... --force
```

**Install provenance**: the upstream coordinate is recorded in DATA
(`<data>/cco/packs/<name>/source` — `url`/`ref`), and the installed tree is recorded as the
STATE merge base (`<state>/cco/packs/<name>/update/base/`) for the next `cco pack update`.

---

### 3.18 `cco pack update`

Update pack(s) from their upstream sharing repo (3-way merge against the recorded STATE base).

```
Usage: cco pack update <name> [--force]
       cco pack update --all

Arguments:
  name                 Pack name to update

Options:
  --all                Update all packs that have a recorded upstream source
  --force              Overwrite local modifications

Examples:
  cco pack update react-guidelines
  cco pack update react-guidelines --force
  cco pack update --all
```

---

### 3.19 `cco pack export` / `cco pack import`

The tar-snapshot half of the pack sharing 2×2 (`publish`/`install` is the live-source half).

```
Usage: cco pack export <name>                   # Write ~/.cco/packs/<name>/ to a .tar.gz archive
       cco pack import <archive> [--force]      # Install a pack from a .tar.gz archive into ~/.cco/packs/

Arguments:
  name                 Pack name to export
  archive              Path to a .tar.gz pack archive

Options:
  --force              (import) Overwrite an existing pack of the same name

Examples:
  cco pack export react-guidelines
  cco pack import ./react-guidelines.tar.gz
  cco pack import ./react-guidelines.tar.gz --force
```

An imported pack is an **internalized snapshot** (`source: local`) — `cco pack update`
does not apply to it.

---

### 3.20 `cco project export` / `cco project import`

Projects are **not** published/installed — a project's `<repo>/.cco/` is shared **by
construction** through its code repo's own git remote (clone the repo and you have the config).
Projects therefore get only the **tar-snapshot** half of the 2×2: `export`/`import`.

```
Usage: cco project export [<name>] [--output <path>] [--bundle-packs]
       cco project import <archive> [--force]

Arguments:
  name                 Project to export (default: the cwd-first project)
  archive              Path to a .tar.gz project-config archive

Options:
  --bundle-packs       Dependency-closure: also bundle the project's referenced
                       global packs (~/.cco/packs) so the import is self-contained
                       without their sharing repos (ADR-0019 D6). Packs authored
                       in <repo>/.cco/packs already travel inside .cco. `import`
                       installs bundled packs (existing copies are kept).

Examples:
  cco project export my-saas
  cco project export my-saas --bundle-packs
  cco project import ./my-saas.tar.gz
```

> **Removed**: `cco project install` and `cco project publish` no longer exist. To share a
> project, push its repo (the `<repo>/.cco/` rides the remote); to bootstrap a repo without a
> committed `.cco/`, use `cco init`, `cco init --migrate`, or `cco project import`. To version a
> project's own `<repo>/.cco/`, use `cco project save` (§3.13d); to version and multi-PC-sync
> your **personal** `~/.cco` store, use `cco config save/push/pull` (§3.21).

---

### 3.21 `cco config` (personal `~/.cco` store)

Version and multi-PC-sync your **personal** global store (`~/.cco/` — `.claude/`,
`packs/`, `templates/`). `~/.cco` is **always** a git-init'd working tree; only the remote is
opt-in. This replaces the removed `cco vault` surface. (Project config in `<repo>/.cco/` rides
each repo's **own** git remote — `cco config` does not touch it; its twin is `cco project save`,
§3.13d.)

#### `cco config save [-m <msg>]`

Stage and commit the `~/.cco` store with an allowlist + secret scan. Versioning is **explicit
and manual** (no auto-commit). The allowlist commits only `packs/`, `templates/`,
`.claude/` and the global `setup*.sh` / `mcp-packages.txt` / `languages` (never
`git add -A`); the 2-pass secret scan refuses real secrets and exempts `*.example`.

```
Usage: cco config save [-m <message>]

Options:
  -m, --message <msg>  Commit message (default: "config update")

Examples:
  cco config save
  cco config save -m "Add react-guidelines pack"
  cco config save --help
```

As on the project twin, `-m ""` is refused rather than replaced by the default, and deleting a
secret is not treated as staging one — removing a committed `*.env` and saving **succeeds**.

#### `cco config status [--full]`

The same preview for the personal store: what `cco config save` would commit, writing nothing. Same
output and same `--full` as `cco project status` (§3.13d).

```
Usage: cco config status [--full]

Examples:
  cco config status
  cco config status --full
```

Only the **allowlisted** config is listed — `packs/`, `templates/`, `.claude/`, the global
`setup*.sh` / `mcp-packages.txt` / `languages` and `secrets.env.example`. A stray file you dropped
in `~/.cco` is not shown, because `cco config save` would not commit it. It also runs the **secret
scan** over that set and tells you if the save would be refused by it, at exit 0, withholding the
`→ cco config save` hint in that case. **In a session** this verb needs `read-global` or wider, for
the same reason as `cco config history` below.

#### `cco config history [-n <count>] [--full]`

Read the `~/.cco` history back. Same surface and same output as `cco project history` (§3.13d) —
one line per commit with the parts of the config that changed — but over the personal store,
which has no pathspec because the whole store *is* the config.

```
Usage: cco config history [-n <count>] [--full]

Options:
  -n, --max-count <n>    How many commits to show (default: 10)
      --full             Also show each commit's diff

Examples:
  cco config history
  cco config history -n 1 --full
```

A store you have never saved is reported as such, at exit 0. **In a session** this verb needs
`read-global` or wider: at `read-project` only the packs your project references are mounted
under `~/.cco/packs/`, so the store's git is not there to read.

#### `cco config push` / `cco config pull`

Sync the `~/.cco` store to/from its opt-in personal remote (private by default; a public remote
is allowed with a warning). Remote sync is explicit — never per-command. A non-fast-forward
pull aborts and notifies (resolve in your IDE, as ordinary git).

```
Usage: cco config push
       cco config pull

Examples:
  cco config push
  cco config pull
```

> Team-sharing does **not** go through `~/.cco` (which holds your personal global config).
> Share packs/templates via a **sharing repo** (`cco pack/template publish|install`), and share
> a project via its own code repo remote. See [configuration-management.md](../configuration/guides/configuration-management.md).

#### `cco config validate [--dry-run | --fix [-y]]`

**Internal-state sanitization** of the global id-keyed state after a manual deletion or an
upgrade. The report has **four distinct lanes**, each handled differently (ADR-0052 §4/§5, ADR-0053):

1. **Orphans** (the original lane) — index paths/memberships, tags, install provenance,
   STATE/CACHE per-id dirs, remote tokens whose backing resource no longer resolves. With
   `--fix`, these are **pruned** (preview-first / confirmed). STATE/CACHE are freely rebuildable
   (`cco resolve --scan`) and pruned under the main confirmation; synced DATA (tags/source) is
   pruned under a **second** confirmation, since a wrong prune propagates across your machines.
2. **Re-home** — a legacy `extra_mount` bound in the project-less `unscoped:` bucket that a
   project's `project.yml` actually declares. With `--fix`, it is **MOVED** under its declaring
   project (its own confirmation), never pruned — restoring per-project scoping (FI-23). This is
   a distinct lane from orphan pruning: it relocates a valid binding, it does not delete one.
3. **Re-key** — an existing index path stored under a non-canonical spelling (an unresolved
   symlink like `/var` vs `/private/var`, or a trailing `/.`). With `--fix`, it is **rewritten**
   to its canonical form (its own confirmation) — the same resource, data-preserving, never
   deleted. This keeps the index consistent with the physical path identity on macOS (FI-27).
4. **Malformed** — unparseable/non-absolute internal index records. These are **REPORTED** under
   their own heading with remediation advice and are **NEVER auto-pruned**: format repair is your
   call (`cco update` normalizes the index, or `cco resolve --scan <dir>` rebuilds it). FI-22.

Warn, never hide; never automatic. The read-only report exits 0 (reminder-style). With `--fix`,
the summary counts what was **actually** pruned/re-homed: if a store write could not complete, the
affected records are reported as surviving and the command exits non-zero, rather than asserting
the requested total.

```
Usage: cco config validate [--dry-run | --fix [-y]]

Options:
  --dry-run            Report orphans only, no changes (the default)
  --fix                Prune orphaned internal state (preview-first, confirmed)
  -y, --yes            With --fix: confirm non-interactively (both phases)

Examples:
  cco config validate
  cco config validate --fix
  cco config validate --fix -y
```

> This is the **orphan-sanitization** validate. **Share-readiness** validation of a project is
> `cco project validate` (§3.14).

---

### 3.21b `cco sync`

Keep a project's config-bearing repos byte-identical by copying the committed `<repo>/.cco/`
tree from a **source** repo to **target** repos on the same machine. This is a plain filesystem
copy — **no merge engine, no profiles, no vault**. The synced set is the entire committed
`<repo>/.cco/` (`project.yml`, `claude/**`, `mcp.json`, `setup.sh`, `mcp-packages.txt`, authored
`packs/`, `secrets.env.example`) **minus** the gitignored `secrets.env`.

```
Usage: cco sync [target] [--from <src>] [--all] [--dry-run [--dump]]
                [--auto-approve|--check]

Positional = target; --from = source. The **current repo (cwd)** is the other
endpoint by default — cwd-anchored, like the rest of the CLI.

| Command                          | Source       | Targets                     |
|----------------------------------|--------------|-----------------------------|
| cco sync                         | current repo | all other member repos      |
| cco sync <repo>                  | current repo | only <repo>                 |
| cco sync --from <repo>           | <repo>       | the current repo (cwd)      |
| cco sync <repoA> --from <repoB>  | <repoB>      | only <repoA>                |
| cco sync --from <repo> --all     | <repo>       | all other member repos      |

Without an explicit target, `--from` syncs into the member repo you are standing
in (a "pull into here" — including a not-yet-initialised repo already known to the
index). `--all` overrides that to broadcast. Bare `cco sync` broadcasts from the
cwd. Running `--from` from a cwd that is not a member (and without `--all`) is an
error — there is no implicit target.

Options:
  --all                Broadcast to all other members (with --from, or to
                       broadcast from an explicit source)
  --dry-run            Preview the change summary, copy nothing
  --dump               With --dry-run: write each target's full diff to
                       <target>/.cco/.tmp/sync-<source>.diff (clean: cco clean --tmp)
  --auto-approve       Skip the confirmation prompt
  --check              Exit-code only (for your own CI/hooks)

Examples:
  cco sync                      # Copy the cwd's .cco/ to all member repos
  cco sync frontend             # Only the frontend repo
  cd frontend && cco sync --from backend   # Pull backend's .cco/ into frontend
  cco sync --from backend --all            # Broadcast backend's .cco/ to all
  cco sync --dry-run --dump     # Write full per-target diffs to .cco/.tmp/
```

**Output**: by default `cco sync` shows a **compact per-file change summary** (each
file listed once as `+ new` or `~ modified` with line counts), not the full diff —
so the confirm prompt stays readable. The complete unified diff is one
`cco sync --dry-run --dump` away, written per target under `<target>/.cco/.tmp/`
and removable with `cco clean --tmp`.

**Behavior**: resolve source + targets via the index, compute a truthful summary, and (unless
`--auto-approve`) show it and ask to confirm. On confirm, copy the source set into each target
**with the clobber-guard**: a target without `.cco/project.yml` (code-only member) simply
receives a copy; a target whose `project.yml` `name` matches the source converges; a target
that **hosts a different project** is **skipped with a warning** — never clobbered, with no
`--force` override. To re-home such a repo, de-init its `.cco/` then sync, or re-init with
`--sync`. Targets' git branches are irrelevant — sync is a filesystem copy; commit each repo
with your normal git flow.

Divergence is allowed and visible: `cco start` uses the chosen source and prints a non-blocking
notice ("project repos have divergent .cco; started from <repo>; run `cco sync` to converge").

---

### 3.22 Project sharing — by construction (no publish/install/update)

A project's config is **not** published or installed. The committed `<repo>/.cco/` rides each
repo's own git remote (Axis 1+2 by construction): clone the repo and you have the project's
config. There is therefore **no `cco project publish`, no `cco project install`, and no
`cco project update`**.

- **Get a shared project**: `git clone` the repo, then `cco start` (the `.cco/` is already
  present), or `cco init --migrate` / `cco project import` to bootstrap a repo that lacks one.
- **Update a shared project**: `git pull` the repo — the `.cco/` changes arrive as ordinary
  commits (`git log -- .cco/` isolates config history). To converge a project's
  config-bearing repos on this machine, run `cco sync` (§3.21b).
- **Framework defaults** still flow into projects via `cco update --sync` (§3.16); upstream
  pack/template updates via `cco update --check` + `cco pack/template update`.

---

### 3.23 `cco <res> internalize`

Sever a **referenced resource's** external coupling — one intent, per-resource mechanism. For a
**pack** or **template**, it cuts the upstream `url` so the resource becomes an authored local
source. (A **project** Case-C disconnect — `<repo>/.cco` → `~/.cco/projects` — is post-v1.)

```
Usage: cco <res> internalize <name> [--as <name>]

Arguments:
  res                  pack | template
  name                 Resource to internalize

Options:
  --as <name>          Fork under a new name (keeps the original tracked)

Examples:
  cco pack internalize my-docs-pack
  cco pack internalize team-rules --as team-rules-local
```

After internalizing a pack/template:
- The resource becomes a fully local authored **source** (no upstream `url`)
- Upstream updates (`cco pack/template update`) are no longer checked or available
- Your customizations are preserved

The inverse is `cco project add … --url` (adopt a coordinate) or `cco pack publish` (publish
yours). Caching a referenced pack (keeping its coordinate) is separate — the opt-in resolve
prompt or `export --bundle-packs`; there is no `vendor` verb in v1.

---

### 3.25 `cco project add` / `cco project coords`

Edit a project's referenced ids (repos/mounts/llms/packs) and keep their coordinates
consistent across the project's units. Operates on the cwd's `<repo>/.cco/project.yml`.

#### `cco project add <type> <name> [OPTIONS]`

Add a reference and, in one call, **embed its coordinate** in `project.yml` and optionally
register its local path in the index (`--path`). Packs are embedded with
`cco project add pack` — the legacy `add-pack` / `remove-pack` verbs were removed (no alias).

```
Usage: cco project add repo|mount|llms|pack <name> [OPTIONS]

Options:
  --url <url>          Coordinate URL (auto-derived from `origin` when --path is a clone)
  --ref <ref>          Git ref / branch for repos and packs
  --variant <v>        llms variant (e.g. full)
  --readonly           Mount: record `readonly: true` — states the default
  --writable           Mount: record `readonly: false` (exclusive with --readonly)
  --path <path>        Also register this name → local path in the index

Examples:
  cco project add repo backend --url git@github.com:org/backend.git --path ~/dev/backend
  cco project add mount assets --path ~/shared/assets --writable
  cco project add llms react --url https://react.dev/llms-full.txt --variant full
  cco project add pack shared-pack --url https://github.com/org/cco-sharing.git --ref v1.0
  cco project add pack react-guidelines              # project-local authored pack (no url)
```

**An extra mount is read-only by default, and `--writable` is the only CLI spelling of
the opposite** (ADR-0059 D12). The flags are a pair, not a toggle over a default that
could change: `--readonly` records that default explicitly, `--writable` records
`readonly: false`, passing both is an error, and passing neither writes no `readonly`
key at all — the default lives in the code. `--mount <src>:rw` on `cco start` expresses
the same thing for an ad-hoc mount (ADR-0027 D2).

#### `cco project coords [--diff] [--sync --from <unit>]`

Check (and optionally reconcile) coordinate consistency across your projects (ADR-0016 D3).
The STATE index is global-flat (one logical name → one path), so a name's `url` coordinate
should match in every manifest. The lookup is derived on demand by scanning the indexed
projects' `project.yml` — nothing is persisted. `--sync` requires an explicit `--from` (it
never auto-elects a source) and edits the committed `project.yml` files (preview + confirm).

```
Usage: cco project coords [--diff] [--sync --from <unit>] [-y]

  (none)               Print the full derived name → url lookup
  --diff               Print only the names whose url diverges across units (read-only)
  --sync --from <unit> Adopt <unit>'s url for each divergent name across all units
  -y, --yes            Confirm --sync non-interactively

Examples:
  cco project coords
  cco project coords --diff
  cco project coords --sync --from backend
```

> Share-readiness (every referenced id has a reachable, machine-agnostic coordinate) is
> verified by `cco project validate` (§3.14).

---

### 3.26 `cco pack publish` / `cco template publish`

Publish a pack (or template) to a remote **sharing repo** (a git repo holding `packs/` +
`templates/`, discovered structure-based — no `manifest.yml`). Publishing is
**sync-before-publish**: a subsequent publish does a 3-way merge against the recorded STATE
base (aborts on conflict — "run `cco pack update` first"), never a blind overwrite.

```
Usage: cco pack publish <name> [<remote>] [OPTIONS]
       cco template publish <name> [<remote>] [OPTIONS]

Arguments:
  name                 Pack/template to publish
  remote               Remote name or direct URL (default: re-derived from the DATA remotes registry)

Options:
  --message <msg>      Commit message (default: "publish pack <name>")
  --dry-run            Show what would be published, don't push
  --force              Overwrite remote version without confirmation
  --token <token>      Auth token for HTTPS remotes

Examples:
  cco pack publish react-guidelines alberghi
  cco pack publish react-guidelines                  # re-derives the target from the registry
  cco pack publish react-guidelines --dry-run
```

The remote argument is resolved in order: registered remote name, direct URL, or the publish
target re-derived on demand by reverse-looking-up the resource's `url` in the DATA `remotes`
registry. On publish, the pushed tree is recorded as the new STATE merge base.

> **Templates**: `cco template publish|install|export|import` mirror the pack path and govern
> the **template artifact's** distribution (a reusable library). The **scaffolded output** of a
> template stays one-shot — no coordinate back, no auto-update.

---

### 3.27 `cco pack internalize`

Convert a pack to fully self-contained and locally owned (see also the unified
`cco <res> internalize`, §3.23).

```
Usage: cco pack internalize <name> [--as <new-name>]

Examples:
  cco pack internalize my-docs-pack
  cco pack internalize team-rules --as team-rules-local   # fork, leaving the original linked
```

Performs two independent operations as needed:

1. **Knowledge source internalization**: If `pack.yml` has a `knowledge.source`
   field pointing to an external directory, copies the referenced files into the
   pack's own `knowledge/` directory and removes the `source:` field from
   `pack.yml`. The original source path is not preserved.

2. **Sharing-repo disconnection**: If the pack was installed from a remote sharing
   repo (its DATA `source` records an upstream `url`), cuts the upstream coordinate so the
   pack becomes a local authored source. After disconnection, the pack will no longer receive
   updates via `cco pack update` — it becomes a fully local pack.

If neither condition applies, the command reports that the pack is already
self-contained.

---

### 3.28 `cco remote`

Manage named **sharing-repo** endpoints for publishing and installing packs/templates. The
de-tokenized registry lives in DATA (`<data>/cco/remotes`); the token is isolated in STATE
(`<state>/cco/remotes-token`, 0600, never synced).

#### `cco remote add <name> <url> [--token <token>]`

Register a named sharing-repo endpoint. Names must be lowercase alphanumeric with hyphens.
Use `--token` to save an auth token for HTTPS repos.

```
Usage: cco remote add <name> <url> [--token <token>]

Examples:
  cco remote add team git@github.com:my-org/cco-config.git
  cco remote add team https://github.com/my-org/cco-config.git --token ghp_xxx
```

#### `cco remote remove <name> [-y]`

Unregister a remote and its saved token (if any). Previews and confirms first
(ADR-0029 D2). **Host-only** — it cascades into the 0600 token store, which never
crosses into a container session (see §3.2).

```
Usage: cco remote remove <name> [-y]

Options:
  -y, --yes            Skip the confirmation prompt

Examples:
  cco remote remove team
  cco remote remove team -y
```

#### Listing remotes → `cco list remotes`

The per-noun `cco remote list` verb was **removed** (ADR-0029 D1) → use
`cco list remotes` (remotes with a saved token show `[token]`). The old verb
prints a one-line redirect.

```
cco list remotes
```

#### `cco remote rename <old> <new> [-y]`

Rename a registered remote, re-keying its url-registry entry **and** migrating any saved
auth token, so url and token survive under the new name. Previews and confirms first.
**Host-only** — see §3.13c for the rename family and §3.2 for why the token cascade keeps
it off the container.

```
Usage: cco remote rename <old> <new> [-y]

Options:
  -y, --yes            Skip the confirmation prompt
```

#### `cco remote set-token <name> <token>`

Save or update an auth token for a registered remote. The token is stored in STATE
(`<state>/cco/remotes-token`, 0600, never synced) and used automatically for HTTPS operations.

```
Usage: cco remote set-token <name> <token>

Examples:
  cco remote set-token team ghp_xxx
```

#### `cco remote remove-token <name>`

Remove the saved auth token for a remote.

```
Usage: cco remote remove-token <name>

Examples:
  cco remote remove-token team
```

---

### 3.30 `cco template`

Manage project and pack templates. Native templates ship with the tool in `templates/`; user templates are stored in `~/.cco/templates/` and take priority over native ones with the same name. Templates can also be shared via a sharing repo (`cco template publish|install|export|import`, §3.26 — the full 2×2 mirrors packs).

> **Removed**: there is no `cco manifest` / `manifest.yml`. Sharing-repo discovery is
> structure-based (a sharing repo holds `packs/` + `templates/`, discovered via `git ls-tree`).

Templates mirror packs: **create · install · update · publish · export · import ·
internalize · show · remove · validate** (ADR-0029 D3). Listing is unified under
`cco list templates` (the per-noun `cco template list` was removed).

#### Listing templates → `cco list templates`

```
cco list templates           # native + user templates, grouped by kind
```

The bare per-kind view is the **rich** one, not the compact `KIND · NAME · STATUS ·
TAGS` index (add `--tag`/`--sort` to get that instead — §3.5b): two headings,
`Project templates:` and `Pack templates:`, each row `<name>  (native|user)` plus the
`template.yml` description for project templates. In a container session it needs
`read-global` or higher — templates are a personal-global resource, so `read-project`
refuses it by name rather than printing an empty list. The old
`cco template list [--project|--pack]` verb prints a one-line redirect.

#### `cco template update <name> [--all] [--force]`

Update an installed template from its recorded remote source (the pack-`update`
analogue; supersedes the never-built "future `cco template sync`" idea). Re-clones
the source coordinate, re-installs, and refreshes the STATE `installed_commit`.

```
Usage: cco template update <name> [--force]
       cco template update --all [--force]

Examples:
  cco template update my-stack          # update one template
  cco template update --all             # every template with a remote source
```

#### `cco template validate [name] [--all]`

Structural validation of a template tree (kind marker + expected config tree) —
the pack-`validate` analogue. With no name (or `--all`), validates every user
template. Output is greppable like `cco project`/`pack validate` (a
"<name>: <reason>" line per finding + a `validate: N issue(s)` summary, no inline
symbols; a missing config tree is a warning, a missing kind marker an error).

```
Usage: cco template validate [name] [--all]

Examples:
  cco template validate my-stack
  cco template validate --all
```

#### `cco template show <name>`

Show template details (files, description).

```
Usage: cco template show <name>

Examples:
  cco template show base
  cco template show config-editor
```

#### `cco template create <name> --project|--pack`

Create a new user template by copying a base template. User templates are stored in `~/.cco/templates/` and take priority over native templates with the same name.

```
Usage: cco template create <name> --project|--pack

Examples:
  cco template create my-stack --project
  cco template create my-pack-layout --pack
```

#### `cco template remove <name> [-y]`

Remove a user template and its id-keyed internal state (DATA provenance, STATE
merge base, tag binding). Previews the cascade and confirms first (ADR-0029 D2);
native templates cannot be removed.

```
Usage: cco template remove <name> [-y]

Options:
  -y, --yes            Skip the confirmation prompt

Examples:
  cco template remove my-stack          # preview + confirm
  cco template remove my-stack -y       # skip the prompt
```

---

### 3.31 `cco clean`

Remove files generated or left behind by the framework. Supports multiple cleanup
categories that can be combined.

```
Usage: cco clean [CATEGORY] [OPTIONS]

Categories (combinable):
  (default)          Remove .bak backup files created by cco update
  --bak              Explicitly select the .bak category (same as the default)
  --new              Remove .new files created by cco update --sync (New-file option)
  --tmp              Remove .tmp/ directories (left by cco start --dry-run --dump)
  --generated        Remove the generated docker-compose.yml (regenerated by cco start)
  --all              All categories: .bak + .new + .tmp + generated compose

Scope options:
  --project <name>   Scope to a specific project only
  --dry-run          Show what would be removed without deleting

Examples:
  cco clean                         # Remove .bak files (global + all projects)
  cco clean --tmp                   # Remove .tmp/ dirs from all projects
  cco clean --generated             # Remove the generated docker-compose.yml from all projects
  cco clean --all                   # Remove all generated/temporary files
  cco clean --dry-run               # Preview everything that would be removed
  cco clean --project myapp         # Clean .bak files from a specific project
  cco clean --all --project myapp   # All categories, single project
  cco clean --tmp --dry-run         # Preview .tmp removal
```

**Default is conservative:** with no category flag, `cco clean` removes only `.bak` files (recoverable
merge fall-backs). Dry-run artifacts (`--tmp`) and the generated compose (`--generated`) are left in
place — select them explicitly or use `--all`. When the default finds nothing, `cco clean` prints a
discoverability hint pointing at the other categories.

**Scope is index-based, not cwd-based:** without `--project`, `cco clean` cleans the global config plus
**every project in the machine-local index** — the same regardless of which directory you run it from.
`--project <name>` scopes to one project. A project not yet in the index (created without `cco resolve`)
is silently skipped by the global scope; run `cco resolve` to register it.

**Note:** the merge ancestors (`base/` in STATE) are never removed by `cco clean`. They store the
diff/merge ancestors required for `cco update` discovery and `--sync` to function correctly.
The generated compose and overlays live in CACHE (`<cache>/cco/projects/<id>/`), regenerated by `cco start`.

### 3.32 `cco llms`

Manage llms.txt framework documentation. Downloads, stores, and serves official
framework docs to coding agents during sessions.

The downloaded **content** is cached per machine in CACHE (`~/.cache/cco/llms/<name>/`,
re-fetchable). The llms **coordinate** (`url` + `variant`) is config and is embedded per-unit
in the versioned manifest — referenced from packs (`pack.yml`) and projects (`project.yml`)
via the `llms:` section.

#### `cco llms install <url>`

```
Usage: cco llms install <url> [OPTIONS]

Options:
  --name <name>        Override the auto-detected framework name (skips confirmation)
  --variant <v>        Force variant: full, medium, small, index (default: auto)
  --pack <pack>        Add reference to this pack's pack.yml
  --project <project>  Add reference to this project's project.yml
  --force              Overwrite an existing entry with the same name

Examples:
  cco llms install https://svelte.dev/docs/svelte/llms.txt
  cco llms install https://shadcn-svelte.com/llms.txt --name shadcn-svelte
  cco llms install https://svelte.dev/llms.txt --variant medium --pack my-pack
```

Auto-detects available variants (`llms-full.txt`, `llms-medium.txt`, etc.) and
downloads the best one (default: `full`). Always downloads the index `llms.txt`
if available. The cache-state (etag, resolved URL, download timestamp) is kept alongside the
content in CACHE; the `url`/`variant` coordinate is written into the referencing manifest.

#### Listing llms entries → `cco list llms`

The per-noun `cco llms list` verb was **removed** (ADR-0029 D1) → use `cco list
llms` (variant, line count, download date, source URL, and which packs/projects
reference each entry). The old verb prints a one-line redirect.

```
cco list llms
```

#### `cco llms show <name>`

```
Usage: cco llms show <name>
```

Shows detailed information: source URL, variant, download date, files with line
counts, and usage by packs/projects.

#### `cco llms update [<name>] [--all]`

```
Usage: cco llms update [<name>] [--all]

Examples:
  cco llms update svelte          # Update one entry
  cco llms update --all           # Update all installed entries
```

Re-downloads from source URLs. Reports line count changes. `cco update` also
checks llms freshness and suggests `cco llms update --all` when entries are
older than 30 days.

#### `cco llms rename <old-name> <new-name>`

```
Usage: cco llms rename <old-name> <new-name>
```

Renames an installed llms entry (directory and YAML references in packs/projects).

#### `cco llms remove <name> [-y] [--force]`

```
Usage: cco llms remove <name> [-y] [--force]

Options:
  -y, --yes            Skip the confirmation prompt
  --force              Remove even if still referenced by a pack/project
                       (overrides the referenced block; implies -y)
```

Removes an llms entry. Previews and confirms first (ADR-0029 D2); a still-referenced
entry needs `--force`. Non-interactive without `-y` → die.

---

### 3.33 `cco docs [<topic>]`

Browse the **bundled user documentation** on the host — read-only, offline, and
always matched to your **installed** cco version (the npm package ships
`docs/users/`).

```
Usage: cco docs [<topic>]

  (no args)     List the available user-doc topics
  <topic>       Open the matching guide (path or name under docs/users,
                e.g. `cco docs reference/cli` or `cco docs cli`)
```

- Uses your `$PAGER` (default `less`) when interactive; falls back to plain
  output in pipes/CI.
- The same `docs/users/` tree is published to the project's GitHub Pages site
  (which tracks latest-on-`main`); `cco docs` shows the version you have
  installed — web is for discovery, local is version-accurate.

---

### 3.34 Developer execution mode (`--dev`)

A **global flag** (not a subcommand) for hacking on cco itself while keeping the published
CLI intact on the same machine. `--dev` forks the **code identity** — which image a session
runs — together with the **internal buckets** (STATE/DATA/CACHE), and leaves **configuration
shared**: `~/.cco` and `<repo>/.cco` are the same stores either way, because configuration is
what a dev run is testing *against*, not something dev mode should fork too. See
[ADR-0060](../../maintainers/engineering/decisions/0060-developer-execution-mode.md) for the
full rationale.

```
cco --dev <command>          # engage dev mode; resolve the dev clone (see below) and run it there
cco --dev=<path> <command>   # engage dev mode against a specific clone
CCO_DEV=1 cco <command>      # equivalent env toggle
```

**What forks, what doesn't:**

| | Dev mode | Published |
|---|---|---|
| Docker image | `<repo>-dev` (see mapping below) | `claude-orchestrator:latest` |
| STATE / DATA / CACHE | isolated under `~/.cco-devsandbox` | your real machine-local state |
| `~/.cco`, `<repo>/.cco`, `project.yml` | **shared** — never forked, never rewritten | same |

**Target resolution** — when the binary you invoked is not itself sitting inside the dev
clone, `--dev` resolves which clone to run and hands off to it. First match wins, in order:

1. `--dev=<path>`
2. `$CCO_DEV_REPO`
3. walking up from `$PWD` to the nearest enclosing cco clone — this is what makes a
   worktree-per-agent setup work with no per-worktree configuration
4. `~/.cco/dev-repo` — a one-line file holding the path

If none resolve, cco dies naming all four. Once resolved, cco hands the whole process to
that clone's own `bin/cco` — every dev-mode behavior from that point on is defined by the
target clone's code, never by the binary you originally typed.

**Image mapping** — the Docker image cco uses is mapped onto its dev twin by appending
`-dev` to the **repository** part of the name and keeping the tag: `claude-orchestrator:latest`
becomes `claude-orchestrator-dev:latest`. This is applied to the default image, and separately
to a `docker.image` a project has pinned in its `project.yml` — the committed file itself is
never rewritten, so pinning a dev-mapped image never requires a config change. An explicit
`CCO_IMAGE_NAME` always wins over the mapping. If the mapped image doesn't exist, `cco` dies
rather than silently falling back to the published image — that fallback would run published
code inside what you believe is a dev session. Build the dev image with `cco --dev build`.

⚠ **No default moves.** Outside `--dev`, `IMAGE_NAME` still resolves to
`claude-orchestrator:latest` exactly as before, and nothing about a normal session changes.

**In-container**: `--dev` (and its aliases below) refuse with exit 2, naming the host — a
session owns neither the image tag nor the internal buckets it would need to fork.

**Legacy aliases**: `--dev-sandbox` and `--dev-sandbox-seed` are now **aliases of `--dev`**,
each emitting a one-line note that it has been superseded. ⚠ This is a **behavior change** to
a previously documented flag: `--dev-sandbox` used to isolate only the internal buckets, while
`~/.cco` and the image stayed shared with the published binary; under `--dev` the image now
forks too. If you relied on `--dev-sandbox` isolating buckets alone, that half-identity no
longer exists — use `--dev` and expect the image to fork with it.

- Equivalent env toggles: `CCO_DEV_SANDBOX=1` (set automatically by `--dev`) and
  `CCO_DEV_SANDBOX_SEED=1` (the legacy `--dev-sandbox-seed`'s one-shot copy of your real
  STATE+DATA into the sandbox, still honored). The sandbox root is `~/.cco-devsandbox` by
  default, overridable with `CCO_DEV_SANDBOX_ROOT=<abs-path>`.
- Never clobbers an explicit `CCO_STATE_HOME`/`CCO_DATA_HOME`/`CCO_CACHE_HOME` override;
  host-only (a real session's mounted buckets are never redirected); OFF by default is a
  strict no-op.
- `cco whoami` reports when the bucket sandbox is active, with the redirected bucket paths —
  so a dev session is never mistaken for the real one.

**Running the clone without `--dev`**: if you invoke a cco clone's own `bin/cco` directly
without `--dev`, cco prints a one-line note on every invocation — running clone code against
the real image is exactly the mirror-image collision `--dev` exists to prevent (it's also how
you legitimately build the real image from your clone, so cco only notes this, it never
refuses or auto-engages).

---

## 4. Project Configuration Format (project.yml)

`project.yml` lives in `<repo>/.cco/project.yml` and is **machine-agnostic**: it carries
**logical names + coordinates** only — never real local paths. Each `repos:`/`llms:`/`packs:`/
`extra_mounts:` entry carries its coordinate inline (`url`/`ref`/`variant`), identical across
the project's config-bearing repos. Absolute paths come from the machine-local index
(`<state>/cco/index`, set with `cco resolve`/`cco path`); there are no `@local` markers and no
per-repo `local-paths.yml`.

```yaml
name: projectA
repos:                   # all members by logical name + machine-agnostic coordinate
  - name: backend
    url: git@github.com:org/backend.git   # OPTIONAL bootstrap pointer (clone source for other PCs)
    ref: main                             # OPTIONAL ref to check out on auto-clone (default: remote default branch)
  - name: frontend
    url: git@github.com:org/frontend.git
llms:                    # referenced docs by name + coordinate (content → CACHE, re-fetched)
  - name: react
    url: https://react.dev/llms-full.txt  # MANDATORY for llms
    variant: full
extra_mounts:            # auxiliary mounts by logical name (coordinate OPTIONAL)
  - name: shared-assets
    url: git@github.com:org/assets.git
    target: /workspace/assets             # OPTIONAL; default /workspace/<name>
    readonly: true
entry: backend           # OPTIONAL tie-breaker for `cco start projectA`; not a privilege
packs:                   # referenced by name + OPTIONAL coordinate
  - name: shared-pack
    url: https://github.com/org/cco-sharing.git   # coordinate → the pack's sharing repo
    ref: v1.0                                      #   url absent → project-local authored pack in <repo>/.cco/packs/
```

The host repo is **not** written in the file — it is the invoking repo at runtime. Per-user
tags are **not** here either (they live in the DATA registry, never published). See
[project-yaml.md](../configuration/reference/project-yaml.md) for the complete field reference and knowledge pack format.

---

## 5. Generated docker-compose.yml

The CLI generates the docker-compose file from `project.yml` into CACHE
(`<cache>/cco/projects/<id>/docker-compose.yml`), never into the committed `<repo>/.cco/`. Mount
sources are **host-absolute** (config, state, and cache live under three roots, so a single
`--project-directory` anchor no longer suffices). The generated file includes a header comment:

```yaml
# AUTO-GENERATED by cco CLI from project.yml
# Manual edits will be overwritten on next `cco start`
# To customize, edit project.yml instead

services:
  claude:
    image: claude-orchestrator:latest
    container_name: cc-my-saas-platform   # cosmetic — `run --rm` discards it
    labels:
      cco.project: "my-saas-platform"     # the session-identity contract (§3.6)
    stdin_open: true
    tty: true
    environment:
      - PROJECT_NAME=my-saas-platform
      - TEAMMATE_MODE=tmux
      - CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS=1
      - NODE_ENV=development
      - DATABASE_URL=postgresql://postgres:postgres@postgres:5432/myapp
    volumes:
      # Auth: preferences + MCP servers (writable, synced from host)
      - /home/me/.local/state/cco/claude.json:/home/claude/.claude.json
      # Auth: OAuth credentials (seeded from macOS Keychain, auto-refreshed by Claude)
      - /home/me/.local/state/cco/.credentials.json:/home/claude/.claude/.credentials.json
      # Global config (~/.cco)
      - /home/me/.cco/.claude/settings.json:/home/claude/.claude/settings.json:ro
      - /home/me/.cco/.claude/CLAUDE.md:/home/claude/.claude/CLAUDE.md:ro
      - /home/me/.cco/.claude/rules:/home/claude/.claude/rules:ro
      - /home/me/.cco/.claude/agents:/home/claude/.claude/agents:ro
      - /home/me/.cco/.claude/skills:/home/claude/.claude/skills:ro
      # Project config (the invoking repo's <repo>/.cco/claude/) — no generated overlay:
      # the session context is injected via the CCO_SESSION_CONTEXT env var (above), not a file
      - /home/me/dev/backend/.cco/claude:/workspace/.claude
      # Session transcripts, every cwd key (STATE; enables /resume across rebuilds)
      - /home/me/.local/state/cco/projects/projectA/session/claude-state:/home/claude/.claude/projects
      # Memory (STATE; machine-local, no sync in v1; separate from transcripts)
      - /home/me/.local/state/cco/projects/projectA/session/memory:/home/claude/.claude/projects/-workspace/memory
      # Global MCP servers (optional, merged into ~/.claude.json by entrypoint)
      # - /home/me/.cco/.claude/mcp.json:/home/claude/.claude/mcp-global.json:ro
      # Project MCP servers (optional, Claude Code expands ${VAR} natively)
      # - /home/me/dev/backend/.cco/mcp.json:/workspace/.mcp.json:ro
      # Project setup script (optional, executed by entrypoint at runtime)
      # - /home/me/dev/backend/.cco/setup.sh:/workspace/setup.sh:ro
      # Project MCP packages (optional, installed by entrypoint at runtime)
      # - /home/me/dev/backend/.cco/mcp-packages.txt:/workspace/mcp-packages.txt:ro
      # Repositories (paths from the machine-local index)
      - /home/me/dev/backend:/workspace/backend
      - /home/me/dev/frontend:/workspace/frontend
      - /home/me/dev/shared-libs:/workspace/shared-libs
      # Extra mounts
      - /home/me/documents/api-specs:/workspace/docs/api-specs:ro
      # Git identity
      - /home/me/.gitconfig:/home/claude/.gitconfig:ro
      # Docker socket
      - /var/run/docker.sock:/var/run/docker.sock
    ports:
      - "3000:3000"
      - "4000:4000"
      - "5432:5432"
      - "6379:6379"
    networks:
      - cc-my-saas
    working_dir: /workspace

networks:
  cc-my-saas:
    name: cc-my-saas
    driver: bridge
```

> **Note**: Container paths are unchanged — only the host-side mount **sources** move to the
> `~/.cco` / STATE / CACHE roots. Conditional mounts (Global MCP, Project MCP, setup.sh,
> mcp-packages.txt) are only included when the corresponding file exists. They are shown
> commented out above for reference.

---

## 6. Docker Socket Security

When `docker.mount_socket: true` is set in `project.yml`, the orchestrator deploys a filtering proxy (`cco-docker-proxy`) between Claude and the Docker socket. Claude interacts with Docker through the proxy; the real socket is inaccessible.

### How it works

1. `cco start` generates the proxy `policy.json` from `project.yml` docker settings into CACHE (`<cache>/cco/projects/<id>/managed/policy.json`, overlaid `:ro`)
2. The entrypoint starts `cco-docker-proxy` as root, listening on `/var/run/docker-proxy.sock`
3. The real socket (`/var/run/docker.sock`) is locked to `chmod 600` (root-only)
4. `DOCKER_HOST` is set to the proxy socket — all Docker CLI commands go through the proxy

### Configuration

All settings are in `project.yml` under the `docker` key. See [project-yaml.md](../configuration/reference/project-yaml.md) for the full field reference.

| Section | Controls |
|---------|----------|
| `docker.containers` | Which containers Claude can see/create (policy, name prefix, labels) |
| `docker.mounts` | Which host paths Claude can mount (policy, allowed paths, force readonly) |
| `docker.security` | Privileged mode, root user, capabilities, resource limits, max containers |

### Default security posture

When `mount_socket: true` with no additional settings:

- **Container policy**: `project_only` — Claude sees only containers with the project prefix
- **Mount policy**: `project_only` — only project repo directories can be mounted
- **Privileged**: blocked
- **Sensitive mounts**: `/var/run/docker.sock`, `/etc/shadow`, `/etc/sudoers` always denied
- **Network**: only `cc-<project>-*` networks can be created
- **Resources**: 4GB memory, 4 CPUs, 10 containers max (defaults)

### Proxy failure behavior

If the proxy fails to start, the real socket remains locked (`chmod 600`). Docker commands will fail rather than fall back to unfiltered access.

---

## 7. Error Handling

| Scenario | Behavior |
|----------|----------|
| Project not found | `Error: Project 'foo' not found. Run 'cco list project' to see available projects.` |
| Session already running | `Error: Project 'foo' already has a running session. Run 'cco stop foo' first.` |
| Repo path doesn't exist | `Error: Repository path ~/projects/foo does not exist.` |
| Docker image not built | `Error: Docker image 'claude-orchestrator:latest' not found. Run 'cco build' first.` |
| Docker not running | `Error: Docker daemon is not running. Start Docker Desktop.` |
| Port conflict | `Error: Port 3000 is already in use. Stop the conflicting service or use --port to remap.` |
| Repo already initialized | `Error: this repo already has a .cco/ (run 'cco start' or 'cco join'/'cco forget' to change it)` |
| Malformed secrets.env | `Warning: secrets.env:3: skipping malformed line (expected KEY=VALUE)` |

---

## 8. MCP Server Configuration

### 8.1 Project MCP (`mcp.json`)

Each project can include a `mcp.json` file using Claude Code's native `.mcp.json` format:

```json
{
  "mcpServers": {
    "github": {
      "type": "stdio",
      "command": "npx",
      "args": ["-y", "@modelcontextprotocol/server-github"],
      "env": {
        "GITHUB_TOKEN": "${GITHUB_TOKEN}"
      }
    }
  }
}
```

The `${VAR}` placeholders are expanded **natively by Claude Code** inside the container. The env vars must be available in the container environment via `~/.cco/secrets.env` (global), the project's `<repo>/.cco/secrets.env`, `project.yml` `docker.env`, or `--env` CLI flags.

**Important**: If a `${VAR}` reference in `mcp.json` cannot be resolved (env var not set), Claude Code will fail to parse the entire file and show "No MCP servers configured".

### 8.2 Global MCP (`~/.cco/.claude/mcp.json`)

MCP servers defined here are available in all projects. The entrypoint merges global and project MCP servers into `~/.claude.json` at container startup using `jq`. This ensures MCP servers are available via the user-scope mechanism (most reliable).

### 8.3 Secrets (`~/.cco/secrets.env`)

```bash
# ~/.cco/secrets.env — global secrets, gitignored
GITHUB_TOKEN=ghp_...
LINEAR_API_KEY=lin_api_...
```

Loaded by `cco start` and `cco new` as runtime `-e` flags. Never written to `docker-compose.yml`.

---

## 9. Shell Completion (Future)

Bash/Zsh completion for:
- `cco start <TAB>` → list project names
- `cco join <TAB>` → list projects available to join
- `cco stop <TAB>` → list running sessions

Not in v1 scope but trivial to add later.
