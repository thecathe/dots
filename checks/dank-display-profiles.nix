# dank-display-profiles' behaviour (features/dank/_home/display-profiles.sh), built the way the
# module builds it but with a stand-in `dms` (checks/dank-display-profiles-stub.sh) that serves a
# list of profiles and records what it is asked to do. A real build and run, but no DMS: see
# dank-display-profiles-test.sh for the cases.
{inputs}: let
  pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
  stubDms = pkgs.writeShellScriptBin "dms" (builtins.readFile ./dank-display-profiles-stub.sh);
  script = import ../features/dank/_home/display-profiles.nix {
    inherit pkgs;
    dms = "${stubDms}/bin/dms";
  };
in {
  dank-display-profiles = pkgs.runCommand "dank-display-profiles-behaviour" {nativeBuildInputs = [script pkgs.jq];} ''
    bash ${./dank-display-profiles-test.sh}
    touch $out
  '';
}
