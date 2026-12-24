# niri: the niri compositor, system-wide (NixOS), and its configuration and helper
# scripts for the user (home-manager; the area is called `wm`).
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.nixos.niri = ./_nixos.nix;
  flake.modules.homeManager.wm = ./_home;
}
