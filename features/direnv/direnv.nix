# direnv: direnv with nix-direnv.
{
  features.nixos.direnv = {
    description = "direnv with nix-direnv.";
    modules = [./_nixos.nix];
  };
}
