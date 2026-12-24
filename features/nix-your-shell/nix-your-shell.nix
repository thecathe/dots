# nix-your-shell: zsh stays the shell inside nix-shell and nix develop.
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.homeManager.nix-your-shell = ./_home.nix;
}
