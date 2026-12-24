# identity: who the machine's dots user is (dots.user), the same options for NixOS
# and home-manager.
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.nixos.identity = ./_shared.nix;
  flake.modules.homeManager.identity = ./_shared.nix;
}
