# `dictation-ctl`: the three keys of continuous dictation and the supervisor behind
# them (see dictation-ctl.sh for what each does and why). Called with callPackage from
# default.nix, which passes the voxtype the daemon runs and the name of the runtime
# subdirectory that the daemon's output hook shares with the script.
{
  writeShellApplication,
  coreutils,
  jq,
  libnotify,
  systemd,
  voxtype,
  subdir,
  # Not called `unit`: callPackage fills any argument named like a package from nixpkgs,
  # and nixpkgs has one called `unit` (NGINX Unit), which silently replaced the default.
  sessionUnit ? "voxtype-session.service",
}:
writeShellApplication {
  name = "dictation-ctl";
  runtimeInputs = [coreutils jq libnotify];
  # DICTATION_SYSTEMCTL lets a test stand in for systemd; nothing else reads it.
  text =
    ''
      voxtype="${voxtype}/bin/voxtype"
      systemctl="''${DICTATION_SYSTEMCTL:-${systemd}/bin/systemctl}"
      unit="${sessionUnit}"
      subdir="${subdir}"
    ''
    + builtins.readFile ./dictation-ctl.sh;
}
