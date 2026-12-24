# repos: the `repos` command and its dots.repos options (the bar menu over it is
# dank's).
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.homeManager.repos = ./_home;
}
