# niri: the niri compositor, system-wide (NixOS), and its configuration and helper
# scripts for the user (home-manager; the area is called `wm`).
{
  features.home.niri = {
    description = "The niri window manager configuration.";
    modules = [./_home];
  };

  features.nixos.niri = {
    description = "The niri compositor (the system side).";
    modules = [./_nixos.nix];
  };
}
