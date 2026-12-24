# epi: the `epi` command, quick notes into a forester forest; the host supplies the
# package.
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.homeManager.epi = ./_home.nix;
}
