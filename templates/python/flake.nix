{
  description = "Python project: Nix provides python + uv, uv manages packages";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-26.11";

  outputs = { nixpkgs, ... }:
    let
      pkgs = nixpkgs.legacyPackages.x86_64-linux;
      python = pkgs.python3;
    in {
      devShells.x86_64-linux.default = pkgs.mkShell {
        packages = [
          python
          pkgs.uv
          # add native tools and libraries here (e.g. pkgs.postgresql)
        ];
        env = {
          # use this python, never one uv downloads on its own
          UV_PYTHON = "${python}/bin/python";
          UV_PYTHON_DOWNLOADS = "never";
        };
        # No shellHook: this file is evaluated outside the agent sandbox.
      };
    };
}
