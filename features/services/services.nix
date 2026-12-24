# services: dots.services, things switched on and off by hand (the shared options),
# the `services` command over them (home-manager) and the polkit rule that lets the
# user switch their system units (NixOS).
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.nixos.services = ./_shared.nix;
  flake.modules.nixos.services-system = ./_nixos.nix;
  flake.modules.homeManager.services = ./_shared.nix;
  flake.modules.homeManager.services-cli = ./_home;
}
