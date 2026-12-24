# Context & Settings Hierarchy

> Version: 1.1.0
> Status: v1.1 — Merged from context.md + context-loading.md
> Related: [architecture.md](../../../maintainers/foundation/design/architecture.md) | [spec.md](../../../maintainers/foundation/analysis/spec.md)

Complete reference for the context hierarchy, settings resolution, configuration
files, and the full loading lifecycle — from `cco start` through session runtime.

---

## 1. Overview

Claude Code loads configuration from multiple locations with a fixed precedence. The orchestrator maps its four-tier config (managed → global → project → repo) onto Claude Code's native hierarchy so that everything "just works" without hacks. See [scope-design.md](../../../maintainers/configuration/scope-hierarchy/design/design-scope-hierarchy.md) for the complete design document.

---

## 2. Settings Precedence

Claude Code resolves settings from highest to lowest precedence:

```
1. Managed settings       ← /etc/claude-code/managed-settings.json  ← OUR MANAGED (hooks, env, deny)
2. Command-line args      ← --dangerously-skip-permissions
3. Local project settings ← /workspace/.claude/settings.local.json (optional)
4. Shared project         ← /workspace/.claude/settings.json       ← OUR PROJECT
5. User settings          ← ~/.claude/settings.json                ← OUR USER (preferences)
```

**Implication**: Managed settings have the highest priority — hooks and env vars are always active. Project settings override user settings. This is correct behavior — a project can tighten or loosen rules defined globally.

---

## 3. Memory (CLAUDE.md) Resolution

### 3.1 Always Loaded

These files are loaded into Claude's context when the session starts:

| File | Container Path | Source | Tier |
|------|---------------|--------|------|
| Managed CLAUDE.md | `/etc/claude-code/CLAUDE.md` | `defaults/managed/CLAUDE.md` (in image) | Managed |
| Managed rules | `/etc/claude-code/.claude/rules/*.md` | `defaults/managed/.claude/rules/*.md` (in image) | Managed |
| User CLAUDE.md | `~/.claude/CLAUDE.md` | `~/.cco/.claude/CLAUDE.md` | User |
| User rules | `~/.claude/rules/*.md` | `~/.cco/.claude/rules/*.md` | User |
| Project CLAUDE.md | `/workspace/.claude/CLAUDE.md` | `<repo>/.cco/claude/CLAUDE.md` | Project |
| Project rules | `/workspace/.claude/rules/*.md` | `<repo>/.cco/claude/rules/*.md` | Project |

### 3.2 Loaded On-Demand

These files are loaded when Claude reads files in the corresponding directories:

| File | Container Path | Source |
|------|---------------|--------|
| Repo CLAUDE.md | `/workspace/<repo>/.claude/CLAUDE.md` | Lives in the repo itself |
| Repo rules | `/workspace/<repo>/.claude/rules/*.md` | Lives in the repo itself |
| Nested CLAUDE.md | `/workspace/<repo>/subdir/CLAUDE.md` | Lives in the repo itself |

### 3.2b The Four `.claude` Scopes — Where to Put Config (ADR-0024 D4)

In the decentralized model a session sees **four distinct `.claude` trees**, each with a different *reach*. Choose where to place a rule/agent/skill/CLAUDE.md by the audience it should reach — not by convenience:

| `.claude` scope | Host source | Container path | Reach (who sees it) |
|---|---|---|---|
| **Repo-native** | `<repo>/.claude/` | `/workspace/<repo>/.claude/` | **Cross-cutting** — every project that mounts this repo, *and* native Claude Code use in the repo. cco never touches or syncs it. |
| **Project (invoking repo's)** | `<repo>/.cco/claude/` | `/workspace/.claude/` | **This project only, across all its repos.** Belongs to the project the invoking repo hosts; does **not** leak into another project's session. |
| **Global** | `~/.cco/.claude/` | `~/.claude/` | **All of the user's projects** on this machine. |
| **Managed** | `defaults/managed/` (baked in image) | `/etc/claude-code/` | All sessions, **non-overridable, highest priority** — framework policy. |

**Placement by intended reach:**
- Convention that belongs to one codebase regardless of which project mounts it → **repo-native** `<repo>/.claude/`.
- Convention for *this* project that may span several of its repos → **project** `<repo>/.cco/claude/`.
- Personal convention you want in every project → **global** `~/.cco/.claude/`.
- Framework-enforced, non-overridable policy → **managed** (maintainers only; updated via `cco build`).

Only the **invoking** repo's `.cco/claude/` becomes the session's project scope (ADR-0005). A *referenced* repo's `.cco/claude/` is **not** mounted as project scope — so one project's cross-repo config never leaks into another project's session. Its repo-native `<repo>/.claude/`, however, is still loaded on-demand because the repo is mounted at `/workspace/<repo>/`.

### 3.3 Imports (@path syntax)

CLAUDE.md files support `@path/to/file` imports. Paths resolve relative to the file containing the import.

**Example** — project CLAUDE.md importing repo-specific docs:
```markdown
# Project: My SaaS Platform

See @backend-api/README.md for API overview.
See @frontend-app/docs/architecture.md for frontend architecture.
```

This works because the repos are subdirectories of `/workspace/`.

### 3.4 Knowledge Packs

Knowledge packs extend the context hierarchy with reusable documentation (conventions, business overviews, guidelines) and can also contribute project-level skills, agents, and rules.

**Load path** (automatic via SessionStart hook — no CLAUDE.md edit needed):
```
cco start
  ├── mounts knowledge dirs → /workspace/.claude/packs/<name>/  (:ro)
  ├── mounts pack rules → /workspace/.claude/rules/<file>.md  (:ro, per file)
  ├── mounts pack agents → /workspace/.claude/agents/<file>.md  (:ro, per file)
  ├── mounts pack skills → /workspace/.claude/skills/<name>/  (:ro, per dir)
  └── computes the session context (knowledge/llms file lists + project summary),
      base64-encoded into the CCO_SESSION_CONTEXT env var  (no file — ADR-0042)

session-context.sh (SessionStart hook)
  └── decodes CCO_SESSION_CONTEXT → injects knowledge/llms sections into additionalContext

Pack knowledge files: read on-demand by Claude when relevant
Pack skills/agents/rules: available from project startup (mounted read-only)
```

| Layer | Container Path | Loader |
|-------|---------------|--------|
| Pack knowledge | `/workspace/.claude/packs/<name>/` | Mounted `:ro` by `cco start` |
| Knowledge/llms context | injected (no file) | `CCO_SESSION_CONTEXT` env var (base64); the SessionStart hook decodes it into `additionalContext` |
| Pack skills | `/workspace/.claude/skills/<s>/` | Mounted `:ro` by `cco start` |
| Pack agents | `/workspace/.claude/agents/*.md` | Mounted `:ro` by `cco start` (per file) |
| Pack rules | `/workspace/.claude/rules/*.md` | Mounted `:ro` by `cco start` (per file) |

Packs are activated by listing them in `project.yml`. No CLAUDE.md edit is required — the `session-context.sh` hook injects the knowledge file list into `additionalContext` automatically.

See [CLI.md §4.2](../../reference/cli.md) for pack definition format. See [Loading Lifecycle](#12-loading-lifecycle) below for the full loading sequence.

### LLMs.txt Framework Documentation

Official framework documentation (llms.txt files) installed via `cco llms install` are mounted read-only at `/workspace/.claude/llms/<name>/`. They are listed in the `llms` section of the injected session context (the `CCO_SESSION_CONTEXT` env var — no file) and surfaced via the `session-context.sh` hook.

| Resource | Container Path | Mount Mode |
|----------|---------------|------------|
| LLMs docs | `/workspace/.claude/llms/<name>/` | `:ro` (read-only) |

Unlike knowledge files which are read in full, llms.txt files can be very large (10K+ lines). The managed rule `use-official-docs.md` instructs agents to read them selectively using offset/limit.

See [project-yaml.md § LLMs.txt](../../configuration/reference/project-yaml.md#llmstxt--framework-documentation) for configuration schema.

---

## 4. File Specifications

### 4.1 Managed Settings (`/etc/claude-code/managed-settings.json`)

Framework infrastructure — baked into the Docker image, non-overridable.

```json
{
  "$schema": "https://json.schemastore.org/claude-code-settings.json",
  "env": { "CLAUDE_CODE_EXPERIMENTAL_AGENT_TEAMS": "1" },
  "hooks": {
    "SessionStart": [{ "hooks": [{ "type": "command", "command": "/usr/local/bin/cco-hooks/session-context.sh", "timeout": 10 }] }],
    "SubagentStart": [{ "hooks": [{ "type": "command", "command": "/usr/local/bin/cco-hooks/subagent-context.sh", "timeout": 5 }] }],
    "PreCompact": [{ "hooks": [{ "type": "command", "command": "/usr/local/bin/cco-hooks/precompact.sh", "timeout": 5 }] }],
    "UserPromptSubmit": [{ "hooks": [{ "type": "command", "command": "/usr/local/bin/cco-hooks/prompt-submit.sh", "timeout": 5 }] }]
  },
  "statusLine": { "type": "command", "command": "/usr/local/bin/cco-hooks/statusline.sh" },
  "permissions": { "deny": ["Read(~/.claude.json)", "Read(~/.ssh/*)"] }
}
```

**Notes**:
- Hooks always execute — managed hooks cannot be disabled by user or project settings
- `deny` protects auth token and SSH keys from accidental reads
- SessionStart hook uses a catch-all (no matcher) to fire on all session events (startup, clear, etc.)
- Updated only via `cco build` (baked in Docker image)

### 4.1b User Settings (`~/.cco/.claude/settings.json`)

User preferences — copied once by `cco init`, fully customizable.

```json
{
  "$schema": "https://json.schemastore.org/claude-code-settings.json",
  "permissions": {
    "allow": [
      "Bash(git *)", "Bash(npm *)", "Bash(npx *)", "Bash(node *)",
      "Bash(python3 *)", "Bash(pip *)", "Bash(docker *)", "Bash(docker compose *)",
      "Bash(tmux *)", "Bash(cat *)", "Bash(ls *)", "Bash(find *)",
      "Bash(grep *)", "Bash(rg *)", "Bash(head *)", "Bash(tail *)",
      "Bash(wc *)", "Bash(sort *)", "Bash(mkdir *)", "Bash(cp *)",
      "Bash(mv *)", "Bash(rm *)", "Bash(chmod *)", "Bash(curl *)",
      "Bash(wget *)", "Bash(jq *)",
      "Read", "Edit", "Write", "WebFetch", "WebSearch", "Task"
    ]
  },
  "attribution": {
    "commit": "Co-Authored-By: Claude <noreply@anthropic.com>",
    "pr": "Generated with Claude Code"
  },
  "teammateMode": "tmux",
  "cleanupPeriodDays": 30,
  "enableAllProjectMcpServers": true,
  "alwaysThinkingEnabled": true
}
```

**Notes**:
- The `allow` list is comprehensive to avoid any prompt even if bypass mode is not active
- `teammateMode` defaults to `"tmux"` — user can override to `"auto"` for iTerm2
- `enableAllProjectMcpServers` trusts all project MCP servers (safe in containerized environment)
- `alwaysThinkingEnabled` enables extended thinking for better reasoning on complex tasks
- User can freely modify this file — changes persist across sessions

### 4.2 Global CLAUDE.md (`~/.cco/.claude/CLAUDE.md`)

Copied once from `defaults/global/.claude/CLAUDE.md` by `cco init`, then user-owned and
never overwritten. The shipped default is deliberately short — it delegates the detail to
`~/.cco/.claude/rules/` (§4.3) instead of restating it, so the two cannot diverge:

- **How to Work** — follow the active rules; project-level rules win over global ones for
  that project; clarify scope and phase before starting.
- **Communication Style** — concise and direct, structured findings, trade-offs with any
  options, a summary at the end of each phase.

The file itself is the source of truth for its wording — read
`defaults/global/.claude/CLAUDE.md` (the shipped default) or `~/.cco/.claude/CLAUDE.md`
(your copy, which you are free to rewrite).

### 4.3 Global Rules

Modular rule files in `~/.cco/.claude/rules/`, copied once from
`defaults/global/.claude/rules/` by `cco init` and user-owned thereafter. Claude Code
loads every `*.md` under a `rules/` directory at user scope, so a rule applies to every
project on this machine:

| File | Covers |
|------|--------|
| `workflow.md` | Phase principles and per-phase behaviour (Analysis → Design → Implementation → Documentation), plus the testing approach |
| `git-practices.md` | Branch strategy, conventional commits, commit frequency |
| `documentation.md` | Where docs live, roadmap as SSOT, ADRs, Mermaid-only diagrams |
| `language.md` | Language for communication vs. documentation vs. code comments |

Add your own by dropping a `.md` file into `~/.cco/.claude/rules/` — no registration step.
`cco update --diff`/`--sync` surfaces changes the framework makes to its own defaults;
your edits are never overwritten.

### 4.4 Project CLAUDE.md Template (`templates/project/base/.claude/CLAUDE.md`)

```markdown
# Project: {{PROJECT_NAME}}

## Overview
{{DESCRIPTION}}

<!-- Run /init-workspace after starting the first session to auto-populate
     this file from your repositories and knowledge packs. -->

## Repositories

## Project-Specific Instructions

## Architecture

## Infrastructure

## Key Commands
```

Only `{{PROJECT_NAME}}` and `{{DESCRIPTION}}` are interpolated at scaffold time. The
per-repo sections are left empty on purpose: `/init-workspace` fills them in from the
injected session context (§3.4), which already carries the repo list and descriptions —
the template does not loop over repos itself.

### 4.5 Project Settings Template (`templates/project/base/.claude/settings.json`)

```json
{
  "$schema": "https://json.schemastore.org/claude-code-settings.json"
}
```

Empty by default — inherits everything from global. Projects add overrides as needed:

```json
{
  "$schema": "https://json.schemastore.org/claude-code-settings.json",
  "permissions": {
    "deny": [
      "Read(./.env)",
      "Read(./.env.*)",
      "Read(./secrets/**)"
    ]
  }
}
```

---

## 5. Auto Memory

### 5.1 How Auto Memory Works

Claude Code stores auto memory at:
```
~/.claude/projects/<project-identifier>/memory/
├── MEMORY.md          # Index, first 200 lines loaded at startup
├── debugging.md       # Topic files, loaded on demand
└── patterns.md
```

The `<project-identifier>` is the session's working directory path with every
non-alphanumeric character replaced by `-` — a session at `/workspace` therefore writes
under `-workspace`. For **auto memory** the key is derived from the enclosing git
repository when there is one (so all worktrees and subdirectories of a repo share one
memory directory); `/workspace` is not a git repo, so the directory itself is used.

### 5.2 Isolation and Persistence Strategy

Auto memory and session transcripts are **machine-local STATE** (ADR-0009) — not config, never committed to a repo, and **not synced across machines in v1**. Each project's state lives under the per-machine STATE bucket, keyed by the project identity `<id>` (the `project.yml` `name`):

```
~/.local/state/cco/projects/<id>/
├── session/claude-state/ ← session transcripts → mounted to ~/.claude/projects/
│   ├── -workspace/             ← the session started at the WORKDIR
│   │   └── memory/             ← auto memory (its own mount, see below)
│   └── -workspace-<repo>/      ← a subagent, teammate, worktree or background
│       └── ...                   session started from a different directory
└── session/memory/       ← auto memory → mounted to ~/.claude/projects/-workspace/memory/
    ├── MEMORY.md
    └── ...
```

**Mount in docker-compose** (host sources are host-absolute, resolved by `cco start`):
```yaml
volumes:
  - <state>/cco/projects/<id>/session/claude-state:/home/claude/.claude/projects
  - <state>/cco/projects/<id>/session/memory:/home/claude/.claude/projects/-workspace/memory
```

Claude Code keys per-project state by the directory a session starts in, so one cco project produces several keys: `/workspace` becomes `-workspace`, and a subagent, agent-team teammate, worktree or background session started inside a repo gets its own. cco mounts the whole `projects/` tree (ADR-0055), so **every** key persists and `/resume` finds all of them — even after `cco build --no-cache`. The child `memory/` mount captures auto memory written by Claude Code. Since only one project's container runs at a time (or they use different container names), there's no conflict.

> Memory is **machine-local** (ADR-0009). Cross-PC / cross-team sync of state (memory and transcripts) is a deferred opt-in feature, not part of v1. The old vault auto-commit of `memory/` is removed.

---

## 6. Subagents

### 6.1 Resolution

Claude Code loads subagents from (highest to lowest priority):
1. `/etc/claude-code/.claude/agents/` — Managed-level (not used — agents belong in User tier)
2. `/workspace/.claude/agents/` — Project-level (our `<repo>/.cco/claude/agents/` + pack agents)
3. `~/.claude/agents/` — User-level (our `~/.cco/.claude/agents/`)

Project agents take precedence over user agents with the same name. See [scope-design.md §3.4](../../../maintainers/configuration/scope-hierarchy/design/design-scope-hierarchy.md) for details.

### 6.2 Default Agents

See [SUBAGENTS.md](../../integration/guides/subagents.md) for full specifications.

---

## 7. Skills

### 7.1 Resolution

Claude Code discovers skills from (highest priority first):
1. `/etc/claude-code/.claude/skills/` — Managed/Enterprise (our `defaults/managed/.claude/skills/`, baked in image)
2. `~/.claude/skills/` — User-level (our `~/.cco/.claude/skills/`)
3. `/workspace/.claude/skills/` — Project-level
4. `/workspace/<repo>/.claude/skills/` — Repo-level (on-demand)

When skills share the same name across levels, higher-priority locations win.

### 7.2 Skill Format

Each skill is a **directory** containing a `SKILL.md` file (required). The directory name becomes the skill name if `name` is not set in frontmatter. Supporting files (templates, scripts, examples) can be placed alongside `SKILL.md`.

```
skills/
  analyze/
    SKILL.md        # Required — main instructions + frontmatter
  deploy/
    SKILL.md
    scripts/
      deploy.sh     # Supporting file referenced from SKILL.md
```

`SKILL.md` uses YAML frontmatter:
```markdown
---
name: my-skill
description: What this skill does and when to use it
disable-model-invocation: true   # Optional: only user can invoke via /my-skill
allowed-tools: Read, Grep        # Optional: restrict tools during skill execution
context: fork                    # Optional: run in isolated subagent
---

Skill instructions here. Use $ARGUMENTS for user input.
```

### 7.3 Managed Skills

Managed skills live in `defaults/managed/.claude/skills/`, baked into the Docker image at `/etc/claude-code/.claude/skills/`. They are non-overridable (enterprise-level priority) and updated only via `cco build`.

| Skill | Command | Context | Purpose |
|-------|---------|---------|---------|
| `init-workspace/SKILL.md` | `/init-workspace` | inline | Initialize or refresh project CLAUDE.md from the injected session context |

### 7.4 User Skills

User skills live in `defaults/global/.claude/skills/`, copied once to `~/.cco/.claude/skills/` by `cco init`. They are user-owned — freely customizable and never overwritten. They are mounted read-only at `~/.claude/skills/` inside the container, available in all projects.

| Skill | Command | Context | Purpose |
|-------|---------|---------|---------|
| `analyze/SKILL.md` | `/analyze` | `fork` (Explore) | Structured codebase analysis, runs in isolated read-only context |
| `design/SKILL.md` | `/design` | `fork` (Plan) | Design mode with implementation planning template |
| `review/SKILL.md` | `/review` | inline | Code review with security/performance/correctness checklist |
| `commit/SKILL.md` | `/commit` | inline | Conventional commit (manual-only, `disable-model-invocation`) |

### 7.5 Project-Specific Skills

Projects can add custom skills in `<repo>/.cco/claude/skills/`. They appear at
`/workspace/.claude/skills/`, **read-only by default**: the project `.claude` tree is
mounted `:ro` unless the session's `claude_access` makes the project axis writable
(ADR-0049 — the authoring tree follows `cco_access` unless you set `claude_access`
explicitly). Author them on the host, or start the session with a `claude_access` that
grants project authoring. Skills specifically keep that default — the class
`entries.skills` is `ro` (ADR-0057), because a skill encodes *your* intent rather than
something the session's own work makes stale. `CLAUDE.md` is the one entry of that tree
that does **not** follow it: it is `ask` by default, so it is writable behind a prompt.

**Note**: for skills, User > Project — user-level skills take
precedence over project-level skills with the same name. Packs can add new skills but
cannot override existing global ones. See [scope-design.md §3.5](../../../maintainers/configuration/scope-hierarchy/design/design-scope-hierarchy.md) for details.

---

## 8. MCP Servers

### 8.1 Overview

MCP (Model Context Protocol) servers extend Claude Code with external tool access (GitHub, databases, etc.). The orchestrator supports MCP at two levels:

- **Global MCP** — Available in all projects, configured in `~/.cco/.claude/mcp.json`
- **Project MCP** — Specific to a project, configured in `<repo>/.cco/mcp.json`

### 8.2 Configuration

#### Project-Level MCP

Each project can have a `mcp.json` file (Claude Code's native `.mcp.json` format):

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

The `${VAR}` syntax is expanded **natively by Claude Code** inside the container. The env vars must be available in the container environment, provided through:
1. `~/.cco/secrets.env` — Global secrets, loaded as `-e` flags at runtime (gitignored)
2. `<repo>/.cco/secrets.env` — Project secrets, committed-repo gitignored (only the in-repo exception)
3. `project.yml` `docker.env` — Project-specific env vars in the compose `environment:` section
4. `cco start --env KEY=VAL` — Ad-hoc per-session env vars

The CLI mounts `mcp.json` directly at `/workspace/.mcp.json` (read-only). No intermediate substitution step is needed.

#### Global-Level MCP

`~/.cco/.claude/mcp.json` defines MCP servers available in all projects. It is mounted
read-only at `~/.claude/mcp-global.json`; at container startup the entrypoint resets
`mcpServers` in `~/.claude.json` and merges the global, project and managed MCP configs
into it with `jq`. `~/.claude.json` itself is a **read-write bind from machine-local
STATE** (`<state>/cco/claude.json`, shared by every project) — not a copied seed — so
preferences and session metadata persist across sessions. Defaults ship in
`defaults/global/.claude/mcp.json` (empty, user-owned after init).

### 8.3 Authentication / Secrets

Secrets are managed through a layered system (all gitignored):

| Layer | File | Scope |
|-------|------|-------|
| Global secrets | `~/.cco/secrets.env` | All projects |
| Project secrets | `<repo>/.cco/secrets.env` | One project (committed-repo gitignored) |
| Project env | `project.yml` `docker.env` | One project |
| CLI flag | `cco start --env KEY=VAL` | One session |

`~/.cco/secrets.env` format:
```bash
# Global secrets — DO NOT COMMIT
GITHUB_TOKEN=ghp_...
LINEAR_API_KEY=lin_api_...
```

Secrets are injected at runtime via `docker compose run -e` flags — they never appear in `docker-compose.yml` or other generated files.

### 8.4 Pre-Installing MCP Server Packages

Stdio MCP servers require npm packages. By default, `npx -y` downloads them on first use (slow). For faster startup, pre-install in the Docker image:

```bash
# Option A: Via ~/.cco/mcp-packages.txt (one package per line)
echo "@modelcontextprotocol/server-github" > ~/.cco/mcp-packages.txt
cco build

# Option B: Via CLI flag
cco build --mcp-packages "@modelcontextprotocol/server-github @modelcontextprotocol/server-postgres"
```

The Dockerfile uses `ARG MCP_PACKAGES` to conditionally run `npm install -g`.

### 8.5 MCP Transport Types

| Type | Where it runs | Requirements |
|------|--------------|-------------|
| `stdio` | Child process in container | npm package must be installed (or npx-able) |
| `sse` / `http` | Remote server | Network access (already available via bridge NAT) |

### 8.6 Security Notes

- Tokens are passed as container env vars via `-e` flags (from `secrets.env`) and scoped to MCP processes via the `env` field in `.mcp.json`
- `~/.cco/secrets.env` and `<repo>/.cco/secrets.env` are gitignored (the project `secrets.env` is the only in-repo exception, ignored by `<repo>/.cco/.gitignore`)
- `mcp.json` files may be committed (they contain `${VAR}` references, not actual tokens)
- Network-level isolation between Claude and MCP processes is not implemented (they share the same container); for sensitive environments, use remote MCP servers behind an auth proxy

---

## 9. Configuration Checklist

When creating a new project, these files should be configured:

Paths are relative to the invoking repo's committed `<repo>/.cco/`, except the two
machine-local STATE entries at the end (created for you on first run).

| File | Required | Purpose |
|------|----------|---------|
| `project.yml` | ✅ | Defines repos, extra mounts, ports, auth, access |
| `claude/CLAUDE.md` | ✅ | Project instructions |
| `claude/settings.json` | ❌ | Override global settings |
| `claude/rules/*.md` | ❌ | Project-specific rules |
| `claude/agents/*.md` | ❌ | Project-specific subagents |
| `claude/skills/*/SKILL.md` | ❌ | Project-specific skills |
| `mcp.json` | ❌ | MCP server configuration |
| `secrets.env` | ❌ | Project secrets (gitignored; masked out of every session mount) |
| `<state>/cco/projects/<id>/session/claude-state/` | auto | Created in STATE on first run; holds session transcripts |
| `<state>/cco/projects/<id>/docker-compose.yml` | auto | Generated by CLI from project.yml (STATE) |

---

## 10. Hooks

### 10.1 Overview

Claude Code hooks are shell commands that execute automatically at specific lifecycle points (session start, before/after tool use, session end, etc.). Hooks are configured in `settings.json` and can be defined at managed, user, or project level. All matching hooks from all levels execute (additive merge).

The orchestrator's built-in hooks are defined in `managed-settings.json` (Managed tier) — they are guaranteed to always execute and cannot be disabled by user or project settings.

### 10.2 Built-in Hooks

#### SessionStart — Project Context Injection

Script: `/usr/local/bin/cco-hooks/session-context.sh`

Uses a catch-all matcher (no `"matcher"` field) — fires on all SessionStart events (startup, clear, etc.).

At session startup, this hook injects two things, from two different sources:

**Filesystem-side metadata it discovers itself** —
- **Project name** — from the `PROJECT_NAME` env var
- **Teammate mode** — from the `TEAMMATE_MODE` env var
- **MCP servers** — count and names from the merged `~/.claude.json`
- **Global/project skills and agents** — by listing `~/.claude/skills|agents` and `/workspace/.claude/skills|agents`

**The host-computed session context**, decoded from `CCO_SESSION_CONTEXT` and appended
**verbatim**: repos and read-only mounts (with descriptions), packs, the knowledge and
llms indexes with their instructional preambles, the optional host↔container path map,
and the wrapped-`cco` access declaration. The hook does **not** scan `/workspace/*/` for
repos — `project.yml` is the sole authority on session resources, so a git-backed
read-only mount is never mislabelled as a repository.

Claude receives all of it as `additionalContext`, so it knows what's available without needing to explore. Knowledge packs are injected automatically — no `@import` in CLAUDE.md required.

#### SubagentStart — Condensed Context for Subagents

Script: `/usr/local/bin/cco-hooks/subagent-context.sh`

Injects a condensed version of the project context into subagents (teammates, forked skills). Reduces token budget by only providing essential information (project name, repos, active packs).

#### UserPromptSubmit — Per-Prompt Reminder

Script: `/usr/local/bin/cco-hooks/prompt-submit.sh`

Fires on every prompt you submit. Re-injects a short reminder to check the active rules,
the git status, and existing documentation before acting — the counterweight to context
drift over a long session.

#### PreCompact — Compaction Guidance

Script: `/usr/local/bin/cco-hooks/precompact.sh`

Fires before Claude Code compacts the conversation context. Provides hints on what to preserve during compaction (project context, key decisions, active task state).

### 10.3 Adding Project-Specific Hooks

Projects can add their own hooks in `<repo>/.cco/claude/settings.json`. Claude Code merges project-level hooks with managed and user hooks (all execute). Example:

```json
{
  "hooks": {
    "PostToolUse": [
      {
        "matcher": "Write|Edit",
        "hooks": [
          {
            "type": "command",
            "command": "npx eslint --fix $TOOL_INPUT"
          }
        ]
      }
    ]
  }
}
```

Available hook events: `SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `PostToolUseFailure`, `Stop`, `SubagentStart`, `SubagentStop`, `Notification`, `SessionEnd`.

### 10.4 Hook Scripts Location

Hook scripts baked into the image live at `/usr/local/bin/cco-hooks/`. Source files are in `config/hooks/` in the orchestrator repo. They are copied into the Docker image at build time.

| Script | Hook Event | Purpose |
|--------|-----------|---------|
| `session-context.sh` | SessionStart | Inject project context (MCP/skills/agents + the host-computed session context) |
| `subagent-context.sh` | SubagentStart | Condensed context for subagents |
| `prompt-submit.sh` | UserPromptSubmit | Per-prompt reminder (rules, git status, existing docs) |
| `precompact.sh` | PreCompact | Guide context compaction |
| `statusline.sh` | StatusLine | Display `[project] model \| ctx used/max (XX%) \| 5h XX% left \| 7d XX% left \| $cost` (plus an auth-expiry tag when the OAuth token is close to expiring) |

---

## 11. Attribution & StatusLine

### 11.1 Attribution

Git commit and PR attribution is configured in global `settings.json`:

```json
{
  "attribution": {
    "commit": "Co-Authored-By: Claude <noreply@anthropic.com>",
    "pr": "Generated with Claude Code"
  }
}
```

Projects can override or disable attribution by setting empty strings in their `.claude/settings.json`:
```json
{ "attribution": { "commit": "", "pr": "" } }
```

### 11.2 StatusLine

A custom status line shows project info in Claude Code's status bar:

```
[devops-toolkit] Opus 5.6 | ctx 300k/1M (30%) | 5h 76% left | 7d 58% left | $0.42
```

- `ctx` — tokens in context over the model's **full** context window. It is not relative to the auto-compact window, so with auto-compact at 500k on a 1M model, compaction happens around 50%.
- `5h` / `7d` — what is **left** of your claude.ai session and weekly limits. Shown only on plans that have them, and only after the session's first response.
- `$` — estimated session cost.

Script: `/usr/local/bin/cco-hooks/statusline.sh` (baked into Docker image). Reads project name from env var and session data from stdin JSON.

---

## 12. Loading Lifecycle

End-to-end sequence of every context component, from `cco start` on the host
through on-demand loading during the session.

```mermaid
graph TD
    subgraph HOST ["HOST — cco start &lt;project&gt;"]
        H1["reads &lt;repo&gt;/.cco/project.yml"]
        H2["generates docker-compose.yml in STATE"]
        H3["computes session context (knowledge/llms + summary) → CCO_SESSION_CONTEXT env var (base64, no file)"]
        H5[mounts repo .cco/claude + pack/overlay resources via docker-compose volumes]
        H6[docker compose run --rm claude]
        H1 --> H2 --> H3 --> H5 --> H6
    end

    subgraph ENTRY ["CONTAINER STARTUP — entrypoint.sh"]
        E1["fix docker socket GID + start the socket proxy (when mounted)"]
        E2["lock the cco-svc internal-store boundary"]
        E3["merge mcp-global.json + .mcp.json + .managed/*.json → ~/.claude.json (bound rw from STATE)"]
        E4["run global then project setup.sh, install project MCP packages"]
        E5["install/re-pin Claude Code natively into the persistent CACHE mount (ADR-0039)"]
        E6["exec gosu claude: tmux → claude"]
        E1 --> E2 --> E3 --> E4 --> E5 --> E6
    end

    subgraph LAUNCH ["CLAUDE CODE LAUNCH"]
        L1["~/.claude/settings.json (user)"]
        L2["~/.claude/CLAUDE.md (user)"]
        L3["~/.claude/rules/*.md (user)"]
        L4["~/.claude/agents/*.md (user)"]
        L5["/workspace/.claude/settings.json (project)"]
        L6["/workspace/.claude/CLAUDE.md (project)"]
        L7["/workspace/.claude/rules/*.md (project)"]
        L8["/workspace/.claude/agents/*.md (project)"]
    end

    subgraph HOOK ["SESSION START HOOK — session-context.sh"]
        K1[injects repo list → additionalContext]
        K2[injects MCP server list → additionalContext]
        K3[decodes CCO_SESSION_CONTEXT → injects knowledge/llms sections → additionalContext]
    end

    subgraph DEMAND ["ON-DEMAND — during session"]
        D1["/workspace/&lt;repo&gt;/.claude/CLAUDE.md (repo nested)"]
        D2["/workspace/.claude/packs/&lt;name&gt;/&lt;file&gt; (pack knowledge)"]
        D3["~/.claude/projects/-workspace/memory/ (auto memory)"]
    end

    subgraph USER ["USER INVOCATION"]
        U1["skills: ~/.claude/skills/ and /workspace/.claude/skills/"]
    end

    HOST --> ENTRY --> LAUNCH --> HOOK --> DEMAND --> USER
```

---

## 13. Component Reference

Complete map of every context component: where it lives on the host, where it
appears in the container, when it activates, and what loads it.

Host origins are **host-absolute** sources resolved by `cco start`: project config from the invoking `<repo>/.cco/`, global config from `~/.cco/`, generated overlays from CACHE (`<cache>/cco/projects/<id>/`), and session state from STATE (`<state>/cco/projects/<id>/`).

| Component | Container path | Host origin | When active | Loader |
|-----------|---------------|-------------|-------------|--------|
| Global settings | `~/.claude/settings.json` | `~/.cco/.claude/settings.json` | Claude launch | Claude Code (user scope) |
| Global CLAUDE.md | `~/.claude/CLAUDE.md` | `~/.cco/.claude/CLAUDE.md` | Claude launch | Claude Code |
| Global rules | `~/.claude/rules/*.md` | `~/.cco/.claude/rules/` | Claude launch | Claude Code |
| Global agents | `~/.claude/agents/*.md` | `~/.cco/.claude/agents/` | Claude launch | Claude Code |
| Global skills | `~/.claude/skills/*/` | `~/.cco/.claude/skills/` | User invocation `/skill` | Claude Code |
| Project settings | `/workspace/.claude/settings.json` | `<repo>/.cco/claude/settings.json` | Claude launch | Claude Code (project scope) |
| Project CLAUDE.md | `/workspace/.claude/CLAUDE.md` | `<repo>/.cco/claude/CLAUDE.md` | Claude launch | Claude Code |
| Project rules | `/workspace/.claude/rules/*.md` | `<repo>/.cco/claude/rules/` | Claude launch | Claude Code |
| Project agents | `/workspace/.claude/agents/*.md` | `<repo>/.cco/claude/agents/` | Claude launch | Claude Code |
| Project skills | `/workspace/.claude/skills/*/` | `<repo>/.cco/claude/skills/` | User invocation `/skill` | Claude Code |
| Pack knowledge | `/workspace/.claude/packs/<name>/<file>` | `~/.cco/packs/<name>/knowledge/` (`:ro` mount) | On-demand (Claude reads when relevant) | Claude Code |
| Pack skills | `/workspace/.claude/skills/<s>/` | `~/.cco/packs/<name>/skills/` (mounted `:ro`) | User invocation `/skill` | Claude Code |
| Pack agents | `/workspace/.claude/agents/*.md` | `~/.cco/packs/<name>/agents/` (mounted `:ro`, per file) | Claude launch | Claude Code |
| Pack rules | `/workspace/.claude/rules/*.md` | `~/.cco/packs/<name>/rules/` (mounted `:ro`, per file) | Claude launch | Claude Code |
| Session context | injected (no file) | computed host-side by `lib/session-context.sh` from `project.yml` + packs/llms | Hook injection of `knowledge`/`llms` sections (automatic) | `session-context.sh` via the `CCO_SESSION_CONTEXT` env var (base64) |
| project.yml | `/workspace/project.yml` | `<repo>/.cco/project.yml` (`:ro` mount, always) | On-demand (read by `/init-workspace`) | Claude Code (via skill) |
| Repo CLAUDE.md | `/workspace/<repo>/.claude/CLAUDE.md` | Repo itself (`<repo>/.claude/`) | On-demand (nested project) | Claude Code |
| SessionStart hook | `/usr/local/bin/cco-hooks/session-context.sh` | `config/hooks/session-context.sh` (baked at build) | Immediately after launch | Claude Code hooks |
| MCP servers | `~/.claude.json` (merged) | `~/.cco/.claude/mcp.json` + `<repo>/.cco/mcp.json` | MCP init (Claude launch) | `entrypoint.sh` (jq merge) |
| Auth state / preferences | `~/.claude.json` | `<state>/cco/claude.json` (rw; re-synced from the host `~/.claude.json` when the host copy is newer) | Claude launch | `cco start` (host sync) + `entrypoint.sh` (MCP merge) |
| OAuth credentials | `~/.claude/.credentials.json` | `<state>/cco/.credentials.json` (rw; seeded from the macOS Keychain) | Claude launch | `cco start` (Keychain seeding, macOS + `auth.method: oauth`) |
| Auto memory | `~/.claude/projects/-workspace/memory/` | `<state>/cco/projects/<id>/session/memory/` | Claude launch (prime 200 lines) | Claude Code |
| Session transcripts | `~/.claude/projects/` (every cwd key) | `<state>/cco/projects/<id>/session/claude-state/` | `/resume` command | Claude Code |
| Project workflow saves | `/workspace/.claude/workflows/` | `<state>/cco/projects/<id>/workflows/` when the project `.claude` tree is read-only; the repo itself under `--claude-access all` | `/workflows` save | Claude Code |
| Global secrets | Container env vars | `~/.cco/secrets.env` | Container start (`-e` flags) | `cco start` / compose env |
| Project secrets | Container env vars | `<repo>/.cco/secrets.env` | Container start (`-e` flags) | `cco start` / compose env |
| Git config | `~/.gitconfig` | `~/.gitconfig` on host | Git operations | Docker volume mount (`:ro`) |

> **Known limitation — where a workflow is saved.** The `Project workflow saves` row above applies to
> the **project** tree. A session whose working directory is inside a repo — a subagent or teammate you
> start there, a worktree or background session — saves to that **repo's** own
> `<repo>/.claude/workflows/` instead, which is read-only unless you raise `claude_access`, and
> `/workspace/.claude/workflows/` is not a fallback for it (Claude Code only searches between the
> working directory and the repository root). Save from `/workspace`, or raise `claude_access`, until
> this lane is closed.

> **No SSH keys are mounted.** `cco start` binds `~/.gitconfig` only — the commit
> identity, not the credentials — and managed settings additionally deny
> `Read(~/.ssh/*)`. Git over SSH therefore does not work from inside a session: push
> over HTTPS with `GITHUB_TOKEN` (the entrypoint runs `gh auth setup-git` for you — see
> the [authentication guide](../../integration/guides/authentication.md)), or push from
> the host.

---

## 14. Detailed Notes

### Global vs Project scope

Claude Code has two configuration scopes:
- **User scope** (`~/.claude/`): always loaded, affects all sessions
- **Project scope** (`/workspace/.claude/`): loaded for the current workspace, overrides user scope

The orchestrator maps these to:
- `~/.cco/.claude/` → user scope (same for every project)
- `<repo>/.cco/claude/` → project scope (per-project, committed in the repo that hosts the project)

### Session context — knowledge/llms injection

The session context is computed host-side by `lib/session-context.sh` at
`cco start` time and passed to the container as the base64 `CCO_SESSION_CONTEXT`
env var — **there is no `workspace.yml` file** (ADR-0042). The `session-context.sh`
SessionStart hook decodes it, renders an instructional preamble around the
`knowledge` and `llms` lists, and injects the result into `additionalContext`.
This is automatic and immutable — it does not depend on any `@import` in CLAUDE.md.

The `knowledge` section lists each available file with its description, e.g.
`- /workspace/.claude/packs/<name>/file.md — <description>`, and the hook renders
it into an instructional block ("The following knowledge files are available. Read
them proactively when relevant to the current task…").

### Knowledge pack files

Pack knowledge files are mounted `:ro` from the host (external workspace or
pack's own `knowledge/` directory). They are available at
`/workspace/.claude/packs/<pack-name>/`. Claude reads them on-demand when relevant —
the descriptions in the `knowledge` section of the injected session context guide this decision.

### Pack skills / agents / rules

Like knowledge, skills/agents/rules from packs are delivered via **read-only
Docker volume mounts** — never copied to the project directory. Individual file
mounts (one per rule/agent file, one directory per skill) solve the Docker
mount-shadowing problem without physical copying. This eliminates the
`.pack-manifest` mechanism and ensures zero file duplication (see ADR-14).

### Session context (retires `workspace.yml`)

Computed idempotently at `cco start` and injected as the `CCO_SESSION_CONTEXT`
env var — no file is written into any tree (ADR-0042, INV-2). It provides the
project summary + repos/packs/knowledge/llms the `/init-workspace` skill reads
from its own context. Repo/mount descriptions are authored directly in
`project.yml` (the single structured source, INV-3), not round-tripped through a
generated file.

### project.yml mount

`project.yml` is mounted **read-only** at `/workspace/project.yml` — always, at every
access level — so `/init-workspace` and any other reader can consult the authoritative,
structured resource list. Writing descriptions back into it is a separate capability: it
goes through the repo's own `<repo>/.cco/project.yml`, which is writable only when the
session has `cco_access ≥ edit-project` (a normal session overlays the committed `.cco`
tree read-only). The skill checks that level before offering the write-back.

### Auto memory

Each project gets isolated auto memory: `<state>/cco/projects/<id>/session/memory/`
(machine-local STATE, ADR-0009) is mounted at `~/.claude/projects/-workspace/memory/`.
Claude Code loads the first 200 lines of `MEMORY.md` into every session's system prompt.
Memory is not committed to a repo and is not synced across machines in v1.

The path `-workspace` (with a leading dash) matches Claude Code's internal
key for `/workspace` directory sessions.

### SessionStart hook

`session-context.sh` runs once when Claude Code starts a session. It injects:
1. Project name and teammate mode
2. MCP server names from `~/.claude.json`
3. Available skills and agents, discovered by listing the user and project scopes
4. The host-computed `CCO_SESSION_CONTEXT`, decoded and appended verbatim — repos and
   read-only mounts (from `project.yml`, not a filesystem scan), packs, and the
   `knowledge`/`llms` sections with the instructional preambles `lib/session-context.sh`
   rendered host-side

The hook output (`hookSpecificOutput.additionalContext`) appears in Claude's
context but is not part of the conversation history.

---

## 15. Troubleshooting

| Symptom | Likely cause | Fix |
|---------|-------------|-----|
| Pack files not in context | `knowledge` section of the injected context missing or empty | Verify the pack is listed in `project.yml` `packs:` and its `pack.yml` has `knowledge.files:`; confirm `CCO_SESSION_CONTEXT` is set at startup |
| `/init-workspace` skill not found | Docker image outdated | Run `cco build` to rebuild the image; the skill is baked in at `/etc/claude-code/.claude/skills/init-workspace/SKILL.md` |
| Repo not visible at `/workspace/<name>/` | The repo name is not bound to a path on this machine, or the bound path is gone | `project.yml` carries logical names + coordinates, never host paths — run `cco resolve <project>` to bind them (or `cco resolve --scan <dir>`), and check `cco project show <name>` |
| MCP server not loaded | mcp.json missing or bad JSON | Check `~/.cco/.claude/mcp.json`; run `cco start` and look for merge errors |
| Auto memory not persisting | `memory/` dir not created or not mounted | Run `cco start`; check that `<state>/cco/projects/<id>/session/memory/` exists and is mounted |
| Context too large | Too many repos or large knowledge files | Reduce pack files; use `/compress` periodically |
