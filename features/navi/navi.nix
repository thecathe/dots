# navi: cheatsheets, keyboard shortcuts included (_home/cheats).
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.homeManager.navi = ./_home;
}
