# Customizing the Environment

> Guide to extension mechanisms for customizing the development environment in the container.

---

## Overview

claude-orchestrator offers five complementary mechanisms to customize the container environment without modifying the framework itself:

| Mechanism | Scope | When | What |
|-----------|-------|------|------|
| `~/.cco/setup-build.sh` | All projects | `cco build` (build time) | System packages, heavy dependencies |
| `~/.cco/setup.sh` | All projects | `cco start` (runtime) | Dotfiles, aliases, tmux config, light tools |
| `<repo>/.cco/setup.sh` | Single project | `cco start` (runtime) | Light setup, per-project dependencies |
| `<repo>/.cco/mcp-packages.txt` | Single project | `cco start` (runtime) | npm packages for MCP servers |
| `docker.image` in project.yml | Single project | `cco start` | Fully custom Docker image |

---

## Global Build-Time Setup

**File**: `~/.cco/setup-build.sh`

Executed once during `cco build` as a step in the Dockerfile. Runs as **root**. Changes are baked into the Docker image and available in all projects with zero startup cost.

### When to Use It

- Installation of apt packages needed in all projects
- System tools (Terraform, kubectl, Chromium, etc.)
- Heavy dependencies that require significant download time

### Valid Operations

- `apt-get update && apt-get install -y <packages>`
- Downloading and installing binary tools
- Adding apt repositories
- Compiling from source

### Invalid Operations (use `setup.sh` instead)

- Modifying `~/.tmux.conf`, `~/.bashrc`, `~/.vimrc` (overwritten by mounts at runtime)
- Setting shell aliases or functions
- Any user-level configuration

### Example

```bash
#!/bin/bash
# ~/.cco/setup-build.sh

# Install Chromium for Playwright MCP
apt-get update && apt-get install -y chromium && rm -rf /var/lib/apt/lists/*

# Install Terraform
curl -fsSL https://releases.hashicorp.com/terraform/1.7.0/terraform_1.7.0_linux_amd64.zip \
    -o /tmp/terraform.zip && unzip /tmp/terraform.zip -d /usr/local/bin/ && rm /tmp/terraform.zip
```

### Notes

- Changes require `cco build` to take effect
- Runs as root — full system access
- The `claude` user does not exist yet at this stage (created later in Dockerfile)
- Files written to `/home/claude/` during build may be overwritten by volume mounts at runtime

---

## Global Runtime Setup

**File**: `~/.cco/setup.sh`

Executed at every `cco start`, **before** the project setup script. Runs as user `claude` inside the container.

### When to Use It

- Dotfiles and user configuration (`~/.tmux.conf`, `~/.bashrc`, `~/.vimrc`)
- Shell aliases and functions
- tmux keybindings
- Lightweight pip/npm packages needed in all projects
- git config overrides

### Valid Operations

- Writing/appending to dotfiles in `~/.` or `/home/claude/`
- `tmux` commands (e.g., `tmux bind-key ...`)
- `pip3 install --user --break-system-packages <lightweight-package>` — the base image is
  a PEP 668 "externally managed" Debian, so a bare `pip3 install` (with or without
  `--user`) is refused. `python3 -m venv` needs `python3.11-venv`, which only
  `setup-build.sh` can install
- `git config --global <key> <value>`

### Invalid Operations (use `setup-build.sh` instead)

- `apt-get install` (requires root — this script runs as `claude`, and the image ships no `sudo`)
- Heavy downloads or compilations
- System-level configuration

### Example

```bash
#!/bin/bash
# ~/.cco/setup.sh

# Add tmux keybinding for all projects
tmux bind-key C-a send-prefix 2>/dev/null || true

# Shell aliases (append only if not already present)
grep -q 'alias ll=' ~/.bashrc 2>/dev/null || echo 'alias ll="ls -la"' >> ~/.bashrc

# Git config
git config --global rerere.enabled true
```

### Notes

- Executed **at every `cco start`** — must be idempotent
- Runs as user `claude` (not root) — cannot install system packages
- Executes before the project `setup.sh`, so project config can override global
- If the file doesn't exist, it is simply ignored

---

## Per-Project Setup Script

**File**: `<repo>/.cco/setup.sh`

Executed by the entrypoint at every container startup (`cco start`), after the global runtime setup. Runs as user `claude`.

### When to Use It

- Light dependencies specific to a project
- Setup that doesn't justify a full image rebuild
- Installation of Python packages, Ruby gems, or other non-apt tools

### Example

```bash
#!/bin/bash
# <repo>/.cco/setup.sh  (ml-project)

# Install Python ML dependencies (user scope — the script runs as `claude`)
pip3 install --quiet --user --break-system-packages pandas numpy scikit-learn

# Put a project tool on PATH without touching a system directory
grep -q 'shared-libs/bin' ~/.bashrc 2>/dev/null \
    || echo 'export PATH="/workspace/shared-libs/bin:$PATH"' >> ~/.bashrc
```

> Do not write into `/usr/local/bin`: it is root-owned and the script has no `sudo`.
> `~/.local/bin` **is** writable and on `PATH`, but it is the bind-mounted Claude Code
> install directory shared by every project — anything you drop there is visible to your
> other sessions and is discarded by `cco build --no-cache`. Prefer `PATH` edits, or a
> path inside the repo.

### Notes

- Executed **at every `cco start`** — must be idempotent
- Runs as user `claude` — can install user-level packages, but not system packages
- For heavy dependencies, prefer `~/.cco/setup-build.sh` or a custom image
- If the file doesn't exist, it is simply ignored

---

## Per-Project MCP Packages

**File**: `<repo>/.cco/mcp-packages.txt`

npm packages installed globally at container startup. Useful for MCP servers specific to a project.

### When to Use It

- MCP servers needed only for a specific project
- When you don't want to include the package in the base image

### Example

```
# <repo>/.cco/mcp-packages.txt  (devops-toolkit)
@anthropic/mcp-server-playwright
@modelcontextprotocol/server-postgres
```

### Notes

- One package per line; empty lines and comments (`#`) are ignored
- Installed at every `cco start` (slows startup if many packages)
- For packages used in all projects, prefer `~/.cco/mcp-packages.txt` (installed at build time with `cco build`)

### Comparison with Global mcp-packages.txt

| File | Installed When | Available In |
|------|---|---|
| `~/.cco/mcp-packages.txt` | `cco build` (build time) | All projects |
| `<repo>/.cco/mcp-packages.txt` | `cco start` (runtime) | That project only |

---

## Custom Docker Image

**Field**: `docker.image` in `project.yml`

Allows a project to use a completely customized Docker image instead of `claude-orchestrator:latest`.

### When to Use It

- Very heavy dependencies that would slow down `setup.sh` too much
- Completely different toolchain (e.g., project with Go stack + Kubernetes)
- Maximum environment control, zero startup penalty

### Configuration

```yaml
# <repo>/.cco/project.yml  (devops-toolkit)
name: devops-toolkit

docker:
  image: claude-orchestrator-devops:latest
```

### Building the Custom Image

Start from the claude-orchestrator base image to maintain compatibility with entrypoint, hooks, and configuration:

```dockerfile
# <repo>/.cco/Dockerfile  (devops-toolkit)
FROM claude-orchestrator:latest

# Heavy project-specific dependencies
RUN apt-get update && apt-get install -y \
    chromium ansible terraform kubectl \
    && rm -rf /var/lib/apt/lists/*

# Additional MCP servers
RUN npm install -g @anthropic/mcp-server-playwright
```

Build:

```bash
docker build -t claude-orchestrator-devops:latest \
  -f <repo>/.cco/Dockerfile .
```

### What the identity check reports for a derived image

`cco start` checks that the image a session will run was built by the same cco that is launching it
(`cco docs reference/cli` §3.2). It reads that identity from two labels on the image, and it reads
them from **the image your project pins** — so on a project with `docker.image`, your derived image is
the one being asked, not the base.

Docker decides whether a `FROM` inherits the base image's labels, and the two possible answers say
different things:

- **If the labels are inherited**, your derived image reports the identity of
  `claude-orchestrator:latest` **as it was when you built the derivation**. That is a correct
  statement about the cco code inside your image — the base is where all of it comes from — but it is
  *not* a statement about your own layers, and it does not go stale when you change your own
  `Dockerfile`. It does go stale when you rebuild the base and do not rebuild the derivation, which is
  what the note below is about.
- **If they are not inherited**, your derived image carries no cco identity and the check says it
  **cannot tell** — a `⚠` at the start-time pause, never a block.

One case does stop a start: an installed (npm/Homebrew) cco whose **inherited** label names a
different cco release than the CLI. That is the intended behavior — the session would be run by the
older orchestrator baked into the base — and the fix is the same as the note below: `cco build` the
base, then rebuild your derived image. `cco start <project> --force` starts anyway.

### Notes

- Always use `FROM claude-orchestrator:latest` as the base to maintain compatibility
- After a `cco build` of the base image, rebuild your custom images as well
- The custom image receives the same mounts and environment variables as the base image

---

## Execution Order

Setup mechanisms execute in this order at `cco start`:

1. Docker socket GID fix, and the socket proxy when `mount_socket: true` (entrypoint)
2. Internal-store privilege boundary lock-down (entrypoint)
3. MCP server injection into `~/.claude.json` (entrypoint)
4. GitHub authentication, when `GITHUB_TOKEN` is present (entrypoint)
5. **Global runtime setup** (`~/.cco/setup.sh`) — as user `claude`
6. **Project setup** (`<repo>/.cco/setup.sh`) — as user `claude`
7. **Project MCP packages** (`<repo>/.cco/mcp-packages.txt`) — `npm install -g` as `claude`
8. Claude Code native install / re-pin into the persistent CACHE mount, on first start or
   a channel change (ADR-0039 — the binary is not baked into the image)
9. Launch Claude (inside tmux unless `--teammate-mode` says otherwise)

This means project setup can override global setup when needed.

---

## Decision Matrix

Which mechanism to use based on your needs:

| Need | Recommended Mechanism | Rationale |
|---|---|---|
| apt package for all projects | `~/.cco/setup-build.sh` | Single rebuild, fast startup |
| tmux config / dotfiles for all projects | `~/.cco/setup.sh` | Applies at every start, no rebuild |
| Shell aliases for all projects | `~/.cco/setup.sh` | Runtime, user-level |
| apt package for one project | Custom image (or `~/.cco/setup-build.sh` if every project can carry it) | `setup.sh` runs as `claude` and the image has no `sudo`, so apt is not available at runtime |
| apt package for one project (heavy) | Custom image | Zero startup penalty |
| npm MCP server for all projects | `~/.cco/mcp-packages.txt` | Pre-installed at build |
| npm MCP server for one project | `<repo>/.cco/mcp-packages.txt` | Runtime, no rebuild |
| pip/gem dependencies for one project | `<repo>/.cco/setup.sh` | Runtime installation |
| Completely different toolchain | `docker.image` in project.yml | Full control |

### General Rule

- **Build time** (`setup-build.sh`, custom image, `~/.cco/mcp-packages.txt`): for heavy or system-level dependencies — upfront cost, instant startup
- **Runtime** (`setup.sh`, per-project setup, per-project mcp-packages): for lightweight or user-level config — no rebuild, but runs each session

---

## File Layout

```
~/.cco/
  setup-build.sh             # Global script (build time, root)
  setup.sh                   # Global script (runtime, user claude)
  mcp-packages.txt           # Global MCP packages (build time)

<repo>/.cco/
  setup.sh                   # Per-project script (runtime, user claude)
  mcp-packages.txt           # Per-project MCP packages (runtime)
  project.yml                # docker.image for custom image
```

All these files are optional. If not present, they are simply ignored.
