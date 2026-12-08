{
  description = "Home Manager config (Fedora KDE host)";

  inputs = {
    # Stable base: upgrade deliberately, once per release
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";
    home-manager = {
      url = "github:nix-community/home-manager/release-26.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Unstable only for fast-moving tools (claude-code, sandbox-runtime)
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixos-unstable";
  };

  outputs = { nixpkgs, nixpkgs-unstable, home-manager, ... }:
    let
      # CHANGE THIS to your Linux username (the output of `whoami`)
      username = "xuanhh";

      system = "x86_64-linux";
      # claude-code is unfree; allow only that one package
      unfree = pkg: builtins.elem (nixpkgs.lib.getName pkg) [ "claude-code" ];
      pkgs = import nixpkgs {
        inherit system;
        config.allowUnfreePredicate = unfree;
      };
      unstable = import nixpkgs-unstable {
        inherit system;
        config.allowUnfreePredicate = unfree;
      };
    in {
      homeConfigurations.${username} = home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        extraSpecialArgs = { inherit unstable username; };
        modules = [ ./home.nix ./claude.nix ];
      };

      # `nix flake init -t ~/dotfile#python` in a new project
      templates.python = {
        path = ./templates/python;
        description = "Python dev shell (python + uv) wired for direnv and the sandboxed claude";
      };
    };
}
