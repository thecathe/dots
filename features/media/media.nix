# media: the music player and the thumbnail generators (dots.media), and Immich and
# Meelo, each behind a switch of its own.
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.nixos.media = ./_nixos;
}
