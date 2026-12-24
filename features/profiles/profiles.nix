# profiles: named bundles behind dots.profile.<name>.enable (base, gnome, office,
# gaming), off by default; a NixOS profile and the home profile of the same name are
# separate switches.
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.nixos.profiles = ./_nixos;
  flake.modules.homeManager.profiles = ./_home;
}
