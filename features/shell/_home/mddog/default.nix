# mddog (github:qu8n/mddog) and its configuration (config.toml). A function of the
# flake's inputs that returns the module: shell.nix imports it with them, so the
# package comes from dots' own `mddog` input.
{inputs}: {
  config,
  lib,
  pkgs,
  ...
}: let
  mddogPkg = inputs.mddog.packages.${pkgs.stdenv.hostPlatform.system}.default;
in {
  config = lib.mkIf config.dots.shell.enable {
    xdg.configFile."mddog/config.toml".source = ./config.toml;
    home.packages = [mddogPkg];
  };
}
