# dots.repos: every git repository under one directory at a glance. The `repos`
# CLI (repos.sh) prints a table or JSON of each repository's branch, how far it
# is ahead of and behind its upstream, its changed paths, its local branches
# (merged into the integration branch or not) and its worktrees, and does the
# few safe things a menu wants: fetch, delete a merged branch, remove a clean
# worktree. The DMS bar widget that shows the same, with actions, is
# modules/home/dank/repos-menu.nix (plugins/dotsRepos); it reads the CLI's JSON.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.dots.repos;
in {
  options.dots.repos = {
    enable = lib.mkEnableOption "the repos CLI and, with DMS, the repositories bar menu";

    root = lib.mkOption {
      type = lib.types.str;
      default = "${config.home.homeDirectory}/Documents/git";
      defaultText = lib.literalExpression ''"''${config.home.homeDirectory}/Documents/git"'';
      description = "The directory holding the repositories, laid out as `<root>/<owner>/<name>`.";
    };

    integrationBranch = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = {};
      example = {"thecathe/ocaml-forester" = "redirect-meta";};
      description = ''
        The branch finished work is merged into, per repository (`<owner>/<name>`),
        for repositories where it is not `main` (or `master`). Branches are
        reported as merged or not against it.
      '';
    };

    exclude = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      example = ["facebook/infer"];
      description = "Repositories (`<owner>/<name>`) to leave out, e.g. a huge checkout that is slow to status.";
    };

    owners = lib.mkOption {
      type = lib.types.listOf (lib.types.strMatching "[^/]+");
      default = [];
      example = ["thecathe"];
      description = ''
        Only list the repositories of these owners (the directory under `root`).
        Empty, the default, lists every owner. This is what the menu, the
        `repos` table and a bare `repos fetch` cover; `exclude` still removes
        single repositories from what is left. A repository named to `repos`
        explicitly (`repos path owner/name`) is found whatever this says.
      '';
    };

    nested = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      example = ["thecathe/latex-papers"];
      description = ''
        Repositories (`<owner>/<name>`) whose submodules count as repositories
        too. Each submodule checked out on this machine's clone (initialised and
        populated) is listed right after its superproject as
        `<owner>/<name>/<path>`, and a fetch, pull or push of the superproject,
        bare or named, covers it as well. Which submodules a clone has checked
        out is that clone's own choice (`git submodule init`/`deinit`), so
        machines can carry different ones.
      '';
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = import ./package.nix {
        inherit pkgs;
        inherit (cfg) root exclude owners nested;
        integration = cfg.integrationBranch;
      };
      defaultText = lib.literalMD "the `repos` CLI built from the options above";
      description = "The `repos` CLI; the DMS menu runs this one.";
    };

    hoverDelayMs = lib.mkOption {
      type = lib.types.ints.between 0 10000;
      default = 250;
      example = 600;
      description = ''
        How long, in milliseconds, the pointer must rest on the bar pill before
        it grows to the overview of counts (and checks the repositories again if
        the last check is old). A pointer sweeping past does nothing; `0` shows
        the overview at once. Read by the DMS menu only.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [cfg.package];
  };
}
