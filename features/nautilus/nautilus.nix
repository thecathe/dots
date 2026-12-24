# nautilus: the Nautilus file manager and gvfs.
{
  features.nixos.nautilus = {
    description = "The Nautilus file manager and gvfs.";
    modules = [./_nixos.nix];
  };
}
