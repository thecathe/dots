# dots.group: the `group` CLI, for a repository that gathers other repositories
# as submodules (a group), possibly inside another: the tree of members, which
# of them this machine carries (git's own `submodule.<name>.active`), and
# cloning the ones selected but not here. With a store it also keeps what each
# host carries, so that a new clone gets it back. group.sh is the program; the
# `repos` CLI (modules/home/repos) lists, pulls and pushes the repositories it
# leaves checked out.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.dots.group;
in {
  options.dots.group = {
    enable = lib.mkEnableOption "the group CLI, over repositories that hold other repositories as submodules";

    store = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching "/.+");
      default = null;
      example = lib.literalExpression ''"''${config.home.homeDirectory}/Documents/git/thecathe/groups"'';
      description = ''
        A directory in which `group` keeps what each host carries: one file per
        host, `hosts/<host>.conf`, in git-config syntax (`[group "owner/name"]`,
        `carry = member`). In practice a private repository of its own, so that
        host names stay out of the groups' (possibly public) repositories: a
        host writes only its own file, `group select` and `group deselect` commit
        it, `repos push` publishes it, and `group sync` on a new clone restores
        the choice from it. Unset, `group` works from git's state alone.
      '';
    };

    host = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "nixos";
      description = ''
        The name this machine's file in the store has. Unset, `group` uses the
        machine's hostname (`uname -n`) when it runs.
      '';
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = import ./package.nix {
        inherit pkgs;
        inherit (cfg) store host;
      };
      defaultText = lib.literalMD "the `group` CLI built from group.sh";
      description = "The `group` CLI.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [cfg.package];
  };
}
