# dots.epi: the `epi` CLI, quick notes written as cards into a forester forest
# of their own (github.com/thecathe/epi). epi is a flake of its own and
# private, so dots does not take it as an input (dots is public, and its lock
# file would name an input that its consumers and its CI cannot fetch): the
# host that enables this supplies the package, from an input of its own.
# The forest's path is the host's too; epi holds no default, and neither does
# this module.
{
  config,
  lib,
  ...
}: let
  cfg = config.dots.epi;
in {
  options.dots.epi = {
    enable = lib.mkEnableOption "the epi CLI, quick notes written into a forester forest";

    package = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      example = lib.literalExpression "inputs.epi.packages.\${pkgs.stdenv.hostPlatform.system}.default";
      description = ''
        The epi package to install. There is no default, because dots does not
        take epi as an input: the host supplies it from an input of its own.
      '';
    };

    forest = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching "/.+");
      default = null;
      example = lib.literalExpression ''"''${config.home.homeDirectory}/notes-forest"'';
      description = ''
        The absolute path of the forest epi writes into, made once with
        `epi init`. It is set as `EPI_FOREST` for login shells and for the
        systemd user session, so that a program the compositor starts outside
        any shell sees it too.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.package != null;
        message = "dots.epi.enable is set but dots.epi.package is not: dots does not take epi as an input, so the host must supply the package.";
      }
      {
        assertion = cfg.forest != null;
        message = "dots.epi.enable is set but dots.epi.forest is not: give the path of the forest epi writes into.";
      }
    ];

    home.packages = lib.optional (cfg.package != null) cfg.package;
    home.sessionVariables = lib.optionalAttrs (cfg.forest != null) {EPI_FOREST = cfg.forest;};
    systemd.user.sessionVariables = lib.optionalAttrs (cfg.forest != null) {EPI_FOREST = cfg.forest;};
  };
}
