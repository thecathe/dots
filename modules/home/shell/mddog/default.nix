{
  config,
  lib,
  dotsInputs,
  pkgs,
  ...
}: let
  mddogPkg = dotsInputs.mddog.packages.${pkgs.stdenv.hostPlatform.system}.default;
in {
  config = lib.mkIf config.dots.shell.enable {
    xdg.configFile."mddog/config.toml".source = ./config.toml;
    home.packages = [mddogPkg];
  };
}
