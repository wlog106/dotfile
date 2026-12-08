# AGENTS.md

Instructions for AI coding agents working in this repository.

## What this repo is

A Home Manager flake for one user on a Fedora KDE host. It is not a NixOS
system config: there is no `nixosConfigurations`, and nothing here may touch
the base system.

- `flake.nix`: inputs and the `username` variable. Stable `nixos-26.11` is the
  base; `nixpkgs-unstable` is passed to modules as `unstable` and is used only
  for fast-moving tools (`claude-code`, `sandbox-runtime`).
- `home.nix`: general packages and programs.
- `claude.nix`: the sandboxed `claude` wrapper and Claude Code settings.
- `scripts/devenv-gate.sh`: shows a diff of a project's `.envrc`/`*.nix`/
  `flake.lock` and asks for approval before loading it on the host. Used by
  `claude` and `dev`. Do not add ways to skip the prompt.
- `templates/python/`: per-project dev shell template
  (`nix flake init -t ~/dotfile#python`). Keep it free of `shellHook`: it is
  evaluated outside the agent sandbox.

## Rules

- **Security boundary.** Do not weaken the srt policy in `claude.nix`
  (`denyRead`, `denyWrite`, `allowWrite`), do not set
  `allowNestedUserNamespaces` or `enableWeakerNestedSandbox`, and do not
  re-enable Claude Code's built-in `sandbox` inside srt, unless the user asks
  for that exact change. Point out the security impact when proposing it.
- **Never apply changes.** Do not run `home-manager switch`. Edit the files and
  let the user review and apply them.
- **`git add` new files.** Flakes only see git-tracked files, so stage any
  new `.nix` file before evaluating.
- **Check before handing back.** Evaluate, don't build:
  `nix eval --raw .#homeConfigurations.xuanhh.config.home.stateVersion`.
  For package attributes, `nix eval` on the package's `version`.
- **Home Manager options move.** Confirm option names against the
  `release-26.11` module source or the evaluation output, not memory. For
  example `programs.git.userName` has been replaced by
  `programs.git.settings.user.name`.
- **Do not change `home.stateVersion`.** It records the starting release, not
  the current one.
- **Unfree packages** are allowed one by one in the `unfree` predicate in
  `flake.nix`; never set `allowUnfree = true`.
- **Network allow-list.** srt rejects `"*"` and top-level wildcards; add
  specific domains or `*.example.com` patterns only.
- **srt argument parsing.** Keep the `--` before the wrapped command in the
  `claude` wrapper, or srt eats claude's `-c`/`-d`/`-s` flags.
- **Keep the README in sync** when commands, files or the sandbox policy change.

## Style

- Two-space indentation, one attribute per line for lists longer than a line.
- Comment the *why* for anything security-related.
