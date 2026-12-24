# dictation: voice dictation into the focused window (dots.dictation), with its
# session supervisor and key binds.
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.homeManager.dictation = ./_home;
}
