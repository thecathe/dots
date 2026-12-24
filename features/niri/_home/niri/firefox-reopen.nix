# niri-firefox-reopen, built from firefox-reopen.sh (which says what it is for). Its
# own file so that checks/niri-firefox-reopen.nix builds exactly the script the module
# installs, with stand-ins for the three things it talks to: `niri`, `dotool` (the
# key presses) and `notify-send`.
#
# `niri` is the compositor's own package in the module, so the `niri msg` client
# and the running compositor are the same version (as for niri-move-column).
# `firefox` is not an input: the script starts whichever one the session has, as
# the Mod+B bind does.
{
  pkgs,
  niri,
  dotool ? pkgs.dotool,
  libnotify ? pkgs.libnotify,
}:
pkgs.writeShellApplication {
  name = "niri-firefox-reopen";
  runtimeInputs = [niri dotool libnotify pkgs.jq pkgs.gnugrep pkgs.gnused pkgs.coreutils];
  text = builtins.readFile ./firefox-reopen.sh;
}
