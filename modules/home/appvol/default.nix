# dots.appvol: the `appvol` command, the volume of each application's sound set
# by name and remembered (appvol.sh). WirePlumber remembers a level per
# application and gives it to each new stream of that application; this sets one
# without the sound having to play, which is what a notification needs. The
# module only installs the command; package.nix does not depend on dots.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.dots.appvol;
in {
  options.dots.appvol = {
    enable = lib.mkEnableOption "the appvol command: the volume of each application's sound, set by name and remembered by WirePlumber";

    package = lib.mkOption {
      type = lib.types.package;
      default = import ./package.nix {inherit pkgs;};
      defaultText = lib.literalMD "the command built by `modules/home/appvol/package.nix`";
      description = "The `appvol` command.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [cfg.package];
  };
}
