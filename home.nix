{ pkgs, username, ... }: {
  home.username = username;
  home.homeDirectory = "/home/${username}";
  # Set once to the release you start on (26.11), then never change it,
  # even when you later upgrade the nixpkgs/home-manager inputs.
  home.stateVersion = "26.11";

  programs.home-manager.enable = true;

  # Everyday CLI tools live here instead of dnf
  home.packages = with pkgs; [
    ripgrep fd jq
    # kubectl k9s kubernetes-helm   # add your DevOps tools as you go
  ];

  # Per-project dev shells: `echo "use flake" > .envrc && direnv allow`
  programs.direnv = {
    enable = true;
    nix-direnv.enable = true;
  };

  programs.git = {
    enable = true;
    settings.user = {
      name = "Hsuan-Hao Hsu";
      # email = "...";
    };
  };
}
