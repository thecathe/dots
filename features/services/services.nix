# services: dots.services, things switched on and off by hand (the shared options),
# the `services` command over them (home-manager) and the polkit rule that lets the
# user switch their system units (NixOS).
{
  features.home.services = {
    description = "`dots.services`, things switched on and off by hand, and the `services` command wherever there is one.";
    modules = [
      ./_shared.nix
      ./_home
    ];
  };

  features.nixos.services = {
    description = "`dots.services`, things switched on and off by hand, with the rule that lets the user switch them without a password.";
    modules = [
      ./_shared.nix
      ./_nixos.nix
    ];
    needs = ["identity"];
  };
}
