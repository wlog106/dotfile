{ writeShellApplication, coreutils, findutils, diffutils, direnv }:

writeShellApplication {
  name = "devenv-gate";
  runtimeInputs = [ coreutils findutils diffutils direnv ];
  text = builtins.readFile ./devenv-gate.sh;
}
