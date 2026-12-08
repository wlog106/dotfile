{ pkgs, username, ... }:
let
  gate = pkgs.callPackage ./scripts/devenv-gate.nix { };

  # `dev`: open your shell inside the current project's dev environment,
  # after the same approval step `claude` uses.
  dev = pkgs.writeShellScriptBin "dev" ''
    if [ ! -f .envrc ]; then
      echo "dev: no .envrc here. New project: nix flake init -t ~/dotfile#python" >&2
      exit 1
    fi
    exec ${gate}/bin/devenv-gate "''${SHELL:-bash}"
  '';
in {
  home.username = username;
  home.homeDirectory = "/home/${username}";
  # Set once to the release you start on (26.11), then never change it,
  # even when you later upgrade the nixpkgs/home-manager inputs.
  home.stateVersion = "26.11";

  programs.home-manager.enable = true;

  # Everyday CLI tools live here instead of dnf
  home.packages = with pkgs; [
    ripgrep fd jq
    dev
    # kubectl k9s kubernetes-helm   # add your DevOps tools as you go
  ];

  # direnv + nix-direnv load per-project dev shells; `dev` and `claude` call
  # them through devenv-gate.
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
    # No automatic loading on `cd`: the shell hook would evaluate a flake the
    # sandboxed agent edited, on the host, without showing you the diff.
    enableBashIntegration = false;
    enableZshIntegration = false;
    enableFishIntegration = false;
    enableNushellIntegration = false;
  };

  programs.git = {
    enable = true;
    settings.user = {
      name = "Hsuan-Hao Hsu";
      # email = "...";
    };
  };
}
