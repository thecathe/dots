# niri-close-view's behaviour (modules/home/wm/niri/close-view.sh), built the way the module
# builds it but with stand-ins for `niri` (a canned event stream and canned queries) and
# `socat` (which records the burst of focus moves it is given), both from
# checks/niri-close-view-stub.sh. A real build and run, but nothing touches a compositor:
# see niri-close-view-test.sh for the cases.
{inputs}: let
  pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
  stub = name:
    pkgs.writeShellScriptBin name (builtins.readFile ./niri-close-view-stub.sh);
  script = import ../modules/home/wm/niri/close-view.nix {
    inherit pkgs;
    niri = stub "niri";
    socat = stub "socat";
    gaps = "12";
  };
in {
  niri-close-view = pkgs.runCommand "niri-close-view-behaviour" {nativeBuildInputs = [script pkgs.jq];} ''
    bash ${./niri-close-view-test.sh}
    touch $out
  '';
}
