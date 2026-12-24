# nixd: dots.nixd, the flake and configuration nixd completes options from, read by
# the editors' Nix support.
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.homeManager.nixd = ./_home.nix;
}
