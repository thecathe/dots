# group's behaviour against real git repositories in a throwaway directory: a
# group with members, one a group itself, the selection git's own way
# (submodule.<name>.active, the submodule.active pathspecs, a recorded url),
# clone in place, the refusals. It builds the same script the module installs.
{inputs}: let
  pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
  group = import ../modules/home/group/package.nix {inherit pkgs;};
in {
  group = pkgs.runCommand "group-behaviour" {nativeBuildInputs = [group pkgs.git pkgs.jq];} ''
    bash ${./group-test.sh}
    touch $out
  '';
}
