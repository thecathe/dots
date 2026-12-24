# stylix: the gruvbox theme applied across the system (NixOS) and the user's programs
# (home-manager). On NixOS stylix's own module brings its home-manager module in; see
# features/flake/module-sets.nix.
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.nixos.stylix = ./_nixos.nix;
  flake.modules.homeManager.stylix = ./_home.nix;
}
