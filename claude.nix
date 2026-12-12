{ pkgs, unstable, lib, ... }:
let
  home = "~";

  # Policy for the WHOLE Claude Code process (file tools, MCP servers, hooks, bash).
  srtSettings = pkgs.writeText "srt-claude.json" (builtins.toJSON {
    network = {
      # srt is allow-list only: its config validation rejects "*" and
      # top-level wildcards like "*.com". WebSearch runs on Anthropic's
      # servers and works regardless; this list is what WebFetch, git, uv,
      # npm etc. can reach. Add domains as you need them (`srt --debug`
      # shows what got blocked).
      allowedDomains = [
        # Claude Code itself (API, sign-in, token refresh)
        "api.anthropic.com"
        "claude.ai"
        "platform.claude.com"
        # code and packages
        "github.com"
        "*.github.com"
        "*.githubusercontent.com"
        "gitlab.com"
        "pypi.org"
        "files.pythonhosted.org"
        "registry.npmjs.org"
        "crates.io"
        "static.crates.io"
        "proxy.golang.org"
        "sum.golang.org"
        "cache.nixos.org"
        # documentation
        "docs.python.org"
        "*.readthedocs.io"
        "developer.mozilla.org"
        "man7.org"
        "kernel.org"
        "*.kernel.org"
        "wiki.nixos.org"
        "nixos.org"
        "search.nixos.org"
        "*.wikipedia.org"
        "stackoverflow.com"
        "*.stackexchange.com"
      ];
      # Required by srt's schema. Denied entries win over allowedDomains; we
      # don't need any, because anything not allowed above is already denied
      # (the CLI has no "ask" fallback).
      deniedDomains = [ ];
      allowLocalBinding = false;
    };
    filesystem = {
      denyRead = [
        "${home}/.ssh"
        "${home}/.kube"
        "${home}/.gnupg"
        "${home}/.config/gh"
        "${home}/.config/sops"
      ];
      # Minimum set from the Claude Code docs: project dir, its config, /tmp
      allowWrite = [ "." "${home}/.claude" "${home}/.claude.json" "/tmp" ];
      # Only block what would EXECUTE code on a future launch (settings can
      # define hooks, MCP servers and permission rules). CLAUDE.md, skills,
      # commands and agents stay writable: they're instructions, not code.
      denyWrite = [
        "${home}/.claude/settings.json"
        "${home}/.claude/settings.local.json"
        "${home}/.claude/hooks"
        "${home}/.claude/plugins"
      ];
    };
  });

  agentNotes = pkgs.writeText "claude-sandbox-notes.md" ''
    ## Sandbox and dev environment

    This session runs inside an OS sandbox (srt), usually started from the
    project's Nix dev shell (`nix develop`).

    - `nix` commands do not work here (no access to the Nix daemon). Don't try
      `nix develop`, `nix shell` or `nix flake lock`.
    - To add a tool or system library, add it to the dev shell's `packages` in
      `flake.nix`, then ask the user to exit, run `nix develop` again and
      continue with `claude -c`.
    - Python packages: use `uv add` / `uv run`, never `pip install`.
    - Network access is limited to an allow-list. If a fetch is blocked, tell
      the user which domain was needed.
  '';

  # The ONLY `claude` on your PATH: always launched inside srt, with whatever
  # environment you start it from (e.g. inside `nix develop`).
  claude = pkgs.writeShellScriptBin "claude" ''
    mkdir -p "$HOME/.claude/hooks" "$HOME/.claude/plugins"
    [ -f "$HOME/.claude/settings.local.json" ] || echo '{}' > "$HOME/.claude/settings.local.json"
    [ -f "$HOME/.claude.json" ] || echo '{}' > "$HOME/.claude.json"
    # srt needs socat + ripgrep on PATH; bwrap comes from Fedora (/usr/bin/bwrap)
    export PATH=${lib.makeBinPath [ pkgs.socat pkgs.ripgrep ]}:$PATH
    # `--` stops srt from parsing claude's flags as its own (-c, -d, -s).
    exec ${unstable.sandbox-runtime}/bin/srt --settings ${srtSettings} -- \
      ${unstable.claude-code}/bin/claude --append-system-prompt-file ${agentNotes} "$@"
  '';
in {
  home.packages = [ claude ];

  # Read-only symlink into the Nix store: edit here, not via /config.
  home.file.".claude/settings.json".text = builtins.toJSON {
    env.DISABLE_AUTOUPDATER = "1";   # Nix pins the version, not the updater

    # The outer srt boundary already covers bash. Nesting bubblewrap inside it
    # would need allowNestedUserNamespaces, which weakens the boundary.
    sandbox.enabled = false;
    # No permissions.* rules: srt enforces the boundary at the OS level.
  };
}
