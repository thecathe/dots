# dank-display-profiles, built from display-profiles.sh (which says what it is for). Its own
# file so that checks/dank-display-profiles.nix builds exactly the script the module installs,
# with a stand-in for the one program it calls: `dms`.
{
  pkgs,
  dms,
}:
pkgs.writeShellApplication {
  name = "dank-display-profiles";
  runtimeInputs = [pkgs.jq pkgs.gnused pkgs.coreutils];
  runtimeEnv.DANK_DMS = dms;
  text = builtins.readFile ./display-profiles.sh;
}
