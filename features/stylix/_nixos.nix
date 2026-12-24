{
  config,
  lib,
  pkgs,
  ...
}: {
  options.dots.stylix.enable = lib.mkEnableOption "stylix theming (the system side)" // {default = true;};

  config = lib.mkIf config.dots.stylix.enable {
    # nixosModules.default imports stylix's NixOS module; it has to be enabled at this level
    # for the home-manager side (features/stylix/_home.nix) to get its options.
    stylix = {
      enable = true;
      base16Scheme = "${pkgs.base16-schemes}/share/themes/gruvbox-dark-hard.yaml";
    };
  };
}
