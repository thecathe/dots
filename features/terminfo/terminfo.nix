# terminfo: kitty's terminfo where ssh and sudo need it, for the user (home-manager)
# and for root (NixOS).
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.nixos.terminfo = ./_nixos.nix;
  flake.modules.homeManager.terminfo = ./_home.nix;
}
