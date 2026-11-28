# niri-close-window, built from close-window.sh (which says what it is for). Its own file
# so that checks/niri-close-view.nix builds exactly the script the module installs, with a
# stand-in `niri`.
{
  pkgs,
  niri,
}:
pkgs.writeShellApplication {
  name = "niri-close-window";
  runtimeInputs = [niri pkgs.util-linux];
  text = builtins.readFile ./close-window.sh;
}
