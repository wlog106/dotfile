# dotfile

Home Manager configuration for a Fedora KDE host. Nix manages the user
environment (CLI tools, dotfiles, Claude Code) so the base system stays clean
and nothing drifts: if it isn't in this repo, it isn't installed.

| File | What it does |
| --- | --- |
| `flake.nix` | Inputs (stable `nixos-26.11` + `home-manager/release-26.11`, `nixos-unstable` for fast-moving tools) and the username |
| `home.nix` | Everyday packages, git, direnv + nix-direnv, the `dev` command |
| `claude.nix` | Claude Code, always launched inside Anthropic's sandbox runtime (`srt`) |
| `scripts/devenv-gate.sh` | Approval step before a project's dev environment is loaded |
| `templates/python/` | Starter dev shell for Python projects |

## Prerequisites

1. **Nix.** Install it once (this is the only step that needs `sudo`; it
   creates `/nix`). Fedora runs SELinux, so use an installer that supports it.
2. **Flakes.** Add this to `~/.config/nix/nix.conf`:
   ```
   experimental-features = nix-command flakes
   ```
3. **bubblewrap**, used by the sandbox. Fedora already ships it as a Flatpak
   dependency; check with `which bwrap`.

## First-time setup

```bash
git clone https://github.com/wlog106/dotfile ~/dotfile
cd ~/dotfile
```

`username` in `flake.nix` is `xuanhh`; change it if your `whoami` differs. Then:

```bash
nix run home-manager/release-26.11 -- switch --flake ~/dotfile#xuanhh
```

> Flakes only see files tracked by git, so `git add` new files before
> switching (committing is not required).

## Everyday use

```bash
# apply changes after editing a .nix file
home-manager switch --flake ~/dotfile#xuanhh

# upgrade packages (updates flake.lock), then apply
nix flake update --flake ~/dotfile
home-manager switch --flake ~/dotfile#xuanhh

# roll back to the previous generation
home-manager generations        # find the one you want
/nix/store/<hash>-home-manager-generation/activate
```

Commit `flake.lock` after every update: it is what makes the setup reproducible.

**Rule of thumb:** when you would reach for `dnf install` or `npm -g`, add the
package to `home.packages` instead.

## Claude Code and the sandbox

The `claude` command on your PATH is a wrapper that always runs Claude Code
inside `srt` (bubblewrap + a filtering network proxy). The whole process is
sandboxed (file tools, MCP servers, hooks and shell commands), not only Bash.
Claude Code's own `/sandbox` is turned off, because nesting it inside `srt`
would need nested user namespaces, which weakens the boundary.

| Policy | Paths |
| --- | --- |
| Unreadable | `~/.ssh`, `~/.kube`, `~/.gnupg`, `~/.config/gh`, `~/.config/sops` |
| Writable | the current project directory, `~/.claude`, `~/.claude.json`, `/tmp` |
| Write-protected | `~/.claude/settings.json`, `~/.claude/settings.local.json`, `~/.claude/hooks`, `~/.claude/plugins`; in the project: `.direnv/` |
| Network | allow-list in `claude.nix` (Anthropic, GitHub, package registries, common docs) |

The write-protected paths are global config that can run code on the next
launch (hooks, MCP servers, permission rules). Change global settings by
editing `claude.nix`, not with `/config`. Global `CLAUDE.md`, skills, commands
and agents stay writable, and project `.claude/` folders are not restricted
beyond srt's built-in protections (which block project `.claude/commands`,
`.claude/agents`, `.mcp.json` and git hooks).

**Network:** srt only supports an allow-list; it rejects `"*"`. WebSearch runs
on Anthropic's servers and always works. WebFetch, git, uv and npm can only
reach the listed domains. When something is blocked, add the domain to
`allowedDomains` in `claude.nix` and switch.

### Verify after the first switch

```bash
claude -p "say hi"     # starts, and flags pass through to claude
```

Then, inside a `claude` session, ask it to `cat ~/.ssh/*.pub`: it must fail.
To see what the sandbox blocks, run a command under the same policy:

```bash
policy=$(grep -o '/nix/store/[^ ]*srt-claude.json' "$(which claude)")
nix shell nixpkgs#sandbox-runtime -c srt --debug --settings "$policy" -- curl -sI https://example.com
```

### Limits

The sandbox limits what Claude can reach. It does not stop it from changing
or deleting files inside the project you run it in, and anything it can read
could be sent to an allowed domain. Keep secrets in a `denyRead` path and
review changes with git.

## Per-project dev environments

Each project gets its own dev environment: a Nix dev shell (tools and system
libraries, pinned by `flake.lock`) plus, for Python, a venv managed by `uv`
(pinned by `uv.lock`). Nothing is installed globally.

[direnv](https://direnv.net) is the glue: it reads a project's `.envrc` and
exports what it describes (`use flake` = "load this flake's dev shell") into a
command's environment. nix-direnv caches the result in `.direnv/` so loading is
instant after the first time.

### Day to day

```bash
# new project
mkdir myproj && cd myproj && git init
nix flake init -t ~/dotfile#python && git add -A

claude      # Claude, inside the dev shell and the sandbox
dev         # your own shell inside the dev shell (exit to leave)
```

The first time, and whenever `.envrc`, a `.nix` file or `flake.lock` changed,
both commands show you a diff and ask before loading it. Approving is one `y`.

When Claude needs a new tool, it adds it to `flake.nix` and asks you to restart.
Type `/exit`, then `claude -c` to continue the same conversation; you see the
diff, approve, and the tool is there. Python packages need no restart:
`uv add` writes only to `.venv`, `pyproject.toml` and `uv.lock`.

### Why the approval step

Nix can't run inside the sandbox: it needs the Nix daemon's Unix socket, and on
Linux srt can only block all Unix sockets or none (allowing them would also
open D-Bus and the systemd user session, a way out of the sandbox). So the dev
environment is loaded on the host just before the sandbox starts, and
`.envrc` plus the flake are code that runs there. Claude may edit them, so
`devenv-gate` shows you exactly what changed before anything runs.

- What it checks: `.envrc`, every `*.nix` file and `flake.lock` (skipping
  `.git`, `.direnv`, `.venv`, `node_modules`, `.cache`). Approved copies are
  kept in `~/.local/state/devenv-gate/`, outside the sandbox.
- On approval it deletes `.direnv/` so nix-direnv rebuilds its cache from the
  approved files. `.direnv/` is also write-protected during sessions, because
  nix-direnv runs that cache on the host.
- Not covered: files the flake or `.envrc` pull in that aren't `.nix`
  (`builtins.readFile ./script.sh`, `source_env other`). If an approved diff
  adds a reference like that, that file becomes part of what you trust.
- Don't approve while another `claude` session is running in the same project:
  it could change the files between your review and the load.
- Run `claude` and `dev` from the project root (where `.envrc` is).
- Automatic loading on `cd` is off for the same reason: the shell hook would
  run an edited flake without showing you the diff. If you added
  `eval "$(direnv hook bash)"` to `~/.bashrc` yourself, remove it.

### Python template notes

- Nix provides `python` and `uv`; uv is told to use that python and never
  download its own.
- `.envrc` sets `VIRTUAL_ENV` and `PATH` instead of sourcing
  `.venv/bin/activate`, which the agent can modify.
- uv's cache lives in `.cache/uv` because `~/.cache` isn't writable in the
  sandbox. Other tools that cache under `~/.cache` (npm, cargo, ...) need the
  same treatment.
