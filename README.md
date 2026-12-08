# dotfile

Home Manager configuration for a Fedora KDE host. Nix manages the user
environment (CLI tools, dotfiles, Claude Code) so the base system stays clean
and nothing drifts: if it isn't in this repo, it isn't installed.

| File | What it does |
| --- | --- |
| `flake.nix` | Inputs (stable `nixos-26.11` + `home-manager/release-26.11`, `nixos-unstable` for fast-moving tools) and the username |
| `home.nix` | Everyday packages, git, direnv + nix-direnv |
| `claude.nix` | Claude Code, always launched inside Anthropic's sandbox runtime (`srt`) |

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
| Write-protected | `~/.claude/settings.json`, `~/.claude/settings.local.json`, `~/.claude/hooks`, `~/.claude/plugins`; in the project: `.envrc`, `flake.nix`, `flake.lock` |
| Network | open (`allowedDomains = [ "*" ]`) |

The write-protected paths are global config that can run code on the next
launch (hooks, MCP servers, permission rules). Change global settings by
editing `claude.nix`, not with `/config`. Global `CLAUDE.md`, skills, commands
and agents stay writable, and project `.claude/` folders are not restricted
beyond srt's built-in protections (which block project `.claude/commands`,
`.claude/agents`, `.mcp.json` and git hooks).

The project's `.envrc`, `flake.nix` and `flake.lock` are write-protected
because the wrapper loads them outside the sandbox (see below).

### Verify after the first switch

```bash
# open network actually works ("*" as a wildcard is not yet verified).
# Uses the same policy file the wrapper uses.
policy=$(grep -o '/nix/store/[^ ]*srt-claude.json' "$(which claude)")
nix shell nixpkgs#sandbox-runtime -c srt --debug --settings "$policy" curl -sI https://example.com

# arguments pass through the wrapper
claude -p "say hi"
```

Then, inside a `claude` session, ask it to `cat ~/.ssh/*.pub`: it must fail.
If `"*"` turns out not to work, replace it with an explicit domain list in
`claude.nix`; `srt --debug` shows which domains get blocked.

### Limits

The sandbox limits what Claude can reach. It does not stop it from changing
or deleting files inside the project you run it in, and with an open network
anything it can read could be sent out. Keep secrets in a `denyRead` path and
review changes with git.

## Per-project dev environments

Each project gets its own Nix dev shell, loaded by direnv. Nothing is
installed globally, and Claude Code runs inside the same environment.

### New Python project

```bash
mkdir myproj && cd myproj && git init
nix flake init -t ~/dotfile#python   # flake.nix, .envrc, .gitignore
git add -A && direnv allow
uv init                              # pyproject.toml
uv add requests                      # creates .venv and uv.lock
```

Nix provides `python` and `uv` (pinned by `flake.lock`); `uv` manages Python
packages in `.venv` (pinned by `uv.lock`). Commit both lock files.

### How `claude` uses it

The wrapper runs `direnv exec "$PWD" srt ... claude`, so every session starts
with the dev shell and venv on `PATH`, however you launch it:

1. direnv loads `.envrc` (and nix-direnv the flake) **on the host**, because
   nix can't run inside the sandbox.
2. srt starts with that environment; Claude's `python`, `uv`, `pytest` are the
   project's, and `VIRTUAL_ENV` points at `.venv`.

Consequences:

- **An `.envrc` you haven't `direnv allow`ed stops `claude` from starting.**
  That is on purpose; review it, then allow it.
- **Claude can't change the dev shell.** `.envrc`, `flake.nix` and
  `flake.lock` are write-protected, since they run outside the sandbox on the
  next launch (direnv re-asks for approval when `.envrc` changes, but not for
  the flake). To add a tool, edit `flake.nix` yourself (or let Claude propose
  the diff in chat), then restart `claude`.
- **Python packages are fine:** `uv add`/`uv sync` write only to `.venv`,
  `pyproject.toml` and `uv.lock`. The template keeps uv's cache in
  `.cache/uv` because `~/.cache` isn't writable in the sandbox. Other tools
  that cache under `~/.cache` (npm, cargo, ...) need the same treatment.
- **The template never sources `.venv/bin/activate`**, which the agent can
  modify; it only sets `VIRTUAL_ENV` and `PATH`.
- The environment is captured at launch. After changing the flake, restart
  `claude`.
- Write-protection only applies to files that exist when `claude` starts, in
  the directory it starts in. Start `claude` from the project root.
