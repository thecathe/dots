# media: the music player and the thumbnail generators. Immich and Meelo sit beside
# them as features of their own.
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.nixos.media = ./_nixos;
  flake.modules.nixos.immich = ./_nixos/immich;
  flake.modules.nixos.meelo = ./_nixos/meelo;
}
