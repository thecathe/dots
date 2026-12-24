# waydroid: Waydroid, Android in a container (started by hand).
{
  features.nixos.waydroid = {
    description = "Waydroid, Android in a container (started by hand).";
    modules = [./_nixos.nix];
  };
}
