# fonts: the font packages every host shares (_fonts.nix, also `dots.lib.fonts`) and
# their NixOS configuration.
{
  features.nixos.fonts = {
    description = "dots' font packages.";
    modules = [./_nixos.nix];
  };
}
