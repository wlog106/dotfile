{ pkgs, unstable, lib, ... }:
let
  home = "~";

  # Policy for the WHOLE Claude Code process (file tools, MCP servers, hooks, bash).
  srtSettings = pkgs.writeText "srt-claude.json" (builtins.toJSON {
    network = {
      # Open network: protection comes from denyRead (secrets stay unreadable).
      # UNVERIFIED that srt accepts "*" as "everything": test with
      #   srt --debug --settings <this file> curl -sI https://example.com
      # If it doesn't, list the domains you need instead.
      allowedDomains = [ "*" ];
      allowLocalBinding = false;
    };
    filesystem = {
      denyRead = [
        "${home}/.ssh" "${home}/.kube" "${home}/.gnupg"
        "${home}/.config/gh" "${home}/.config/sops"
      ];
      # Minimum set from the Claude Code docs: project dir, its config, /tmp
      allowWrite = [ "." "${home}/.claude" "${home}/.claude.json" "/tmp" ];
      # Only block what would EXECUTE code on a future launch (settings can
      # define hooks, MCP servers and permission rules). CLAUDE.md, skills,
      # commands and agents stay writable: they're instructions, not code.
      # (Linux: literal paths, applied only if they exist at launch.)
      denyWrite = [
        "${home}/.claude/settings.json"
        "${home}/.claude/settings.local.json"
        "${home}/.claude/hooks"
        "${home}/.claude/plugins"
        # The project's dev environment is evaluated by the wrapper OUTSIDE
        # srt on the next launch (direnv runs .envrc, nix-direnv evaluates the
        # flake, including any shellHook). If the agent could edit these, it
        # could run code unsandboxed. direnv re-asks for `direnv allow` when
        # .envrc changes, but NOT when flake.nix/flake.lock change.
        # Relative to the directory claude is started in.
        "./.envrc"
        "./flake.nix"
        "./flake.lock"
      ];
    };
  });

  # The ONLY `claude` on your PATH: always launched inside srt, and inside the
  # project's direnv environment (nix dev shell + venv) when it has an .envrc.
  claude = pkgs.writeShellScriptBin "claude" ''
    mkdir -p "$HOME/.claude/hooks" "$HOME/.claude/plugins"
    [ -f "$HOME/.claude/settings.local.json" ] || echo '{}' > "$HOME/.claude/settings.local.json"
    [ -f "$HOME/.claude.json" ] || echo '{}' > "$HOME/.claude.json"
    # srt needs socat + ripgrep on PATH; bwrap comes from Fedora (/usr/bin/bwrap)
    export PATH=${lib.makeBinPath [ pkgs.socat pkgs.ripgrep ]}:$PATH
    # Load the environment on the host first: nix can't run inside srt (the
    # daemon socket is blocked). With no .envrc above $PWD this is a no-op;
    # an .envrc that isn't `direnv allow`ed makes this fail instead of loading.
    exec ${pkgs.direnv}/bin/direnv exec "$PWD" \
      ${unstable.sandbox-runtime}/bin/srt --settings ${srtSettings} \
      ${unstable.claude-code}/bin/claude "$@"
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
