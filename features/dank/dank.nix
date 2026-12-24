# dank: DankMaterialShell, the bar, launcher and desktop shell, with dots' plugins
# (curated menu, services and repositories menus, the dictation indicator), search,
# calendar and display profiles. Its settings files stay in modules/home/dank/, where
# DMS edits them through the checkout (dots.checkout).
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.homeManager.dank = ./_home;
}
