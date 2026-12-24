# niri-firefox-reopen's behaviour (features/niri/_home/niri/firefox-reopen.sh), built the
# way the module builds it but with stand-ins for `niri`, `dotool` and `notify-send`
# (all from checks/niri-firefox-reopen-stub.sh): they serve canned window lists and
# record what was asked of them. A real build and run, but nothing touches a
# compositor or a keyboard: see niri-firefox-reopen-test.sh for the cases.
{inputs}: let
  pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
  stub = name:
    pkgs.writeShellScriptBin name (builtins.readFile ./niri-firefox-reopen-stub.sh);
  script = import ../features/niri/_home/niri/firefox-reopen.nix {
    inherit pkgs;
    niri = stub "niri";
    dotool = stub "dotool";
    libnotify = stub "notify-send";
  };
in {
  niri-firefox-reopen = pkgs.runCommand "niri-firefox-reopen-behaviour" {nativeBuildInputs = [script pkgs.jq];} ''
    bash ${./niri-firefox-reopen-test.sh}
    touch $out
  '';
}
