# fonts: the font packages every host shares (_fonts.nix, also `dots.lib.fonts`) and
# their NixOS configuration.
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.nixos.fonts = ./_nixos.nix;
}
