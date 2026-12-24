# The logic of `dictation-ctl supervise` (features/dictation/_home), run in the Nix sandbox
# against a stand-in for voxtype that models the daemon as it was measured with the real
# binary. The real daemon, a virtual microphone and the built script together are tested by
# hand (the rig in the devlog, dots/voice-dictation/phase3/); this one covers what that
# cannot make the real daemon do, such as losing a start request, and guards the decisions
# against later edits.
{inputs}: let
  pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
  fakeVoxtype = pkgs.writeShellScriptBin "voxtype" (builtins.readFile ./dictation-ctl/fake-voxtype.sh);
  ctl = pkgs.callPackage ../features/dictation/_home/session.nix {
    voxtype = fakeVoxtype;
    subdir = "dictation";
  };
in {
  dictation-ctl-logic =
    pkgs.runCommand "dictation-ctl-logic" {
      nativeBuildInputs = [pkgs.coreutils pkgs.gnugrep pkgs.gnused];
    } ''
      export CTL=${ctl}/bin/dictation-ctl VOXTYPE=${fakeVoxtype}/bin/voxtype
      bash ${./dictation-ctl/test.sh}
      touch $out
    '';
}
