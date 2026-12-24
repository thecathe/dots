# checkout: dots.checkout, where the mutable working copy of dots is. Imported by the
# features that write into it.
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.homeManager.checkout = ./_home.nix;
}
