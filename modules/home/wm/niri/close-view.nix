# niri-close-view, built from close-view.sh (which says what it is for). Its own file so
# that checks/niri-close-view.nix builds exactly the script the module installs, with
# stand-ins for what it talks to: `niri` (queries and the event stream) and `socat` (the
# burst of focus moves sent to niri's socket).
#
# `niri` is the compositor's own package in the module, so the `niri msg` client and the
# running compositor are the same version (as for niri-move-column). `gaps` is the gap
# between windows, read from config.kdl.
{
  pkgs,
  niri,
  gaps,
  socat ? pkgs.socat,
}:
pkgs.writeShellApplication {
  name = "niri-close-view";
  runtimeInputs = [niri socat pkgs.jq pkgs.coreutils pkgs.util-linux];
  runtimeEnv.NIRI_GAPS = gaps;
  text = builtins.readFile ./close-view.sh;
}
