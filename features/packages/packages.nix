# packages: dots' general-purpose package list (dots.packages), and the defaults the
# home set gives other features' options.
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.homeManager.packages = ./_home.nix;
}
