# dots.group: the `group` CLI, for a repository that gathers other repositories
# as submodules (a group), possibly inside another: the tree of members, which
# of them this machine carries (git's own `submodule.<name>.active`), and
# cloning the ones selected but not here. group.sh is the program; the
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

    package = lib.mkOption {
      type = lib.types.package;
      default = import ./package.nix {inherit pkgs;};
      defaultText = lib.literalMD "the `group` CLI built from group.sh";
      description = "The `group` CLI.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [cfg.package];
  };
}
