# git: git, system-wide (NixOS) and the user's configuration (home-manager).
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.nixos.git = ./_nixos.nix;
  flake.modules.homeManager.git = ./_home.nix;
}
