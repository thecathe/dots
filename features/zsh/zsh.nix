# zsh: zsh as the system shell, with dots' defaults (the user's zsh is the shell
# feature's).
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.nixos.zsh = ./_nixos.nix;
}
