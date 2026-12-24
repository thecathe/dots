# shell: zsh, starship and its layers, kitty, tmux, direnv, zoxide and mddog. The
# tracked alias and directory files stay in modules/home/shell/zsh/, read from the
# checkout (dots.checkout), where a second user's repository provides its own.
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.homeManager.shell = ./_home;
}
