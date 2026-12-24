# dots.group: the `group` CLI, for a repository that gathers other repositories
# as submodules (a group), possibly inside another: the tree of members, which
# of them this machine carries (git's own `submodule.<name>.active`), and
# cloning the ones selected but not here. With a store it also keeps what each
# host carries, so that a new clone gets it back. group.sh is the program; the
# `repos` CLI (features/repos/_home) lists, pulls and pushes the repositories it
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
      example = lib.literalExpression ''"''${config.home.homeDirectory}/Documents/git/thecathe/hosts"'';
      description = ''
        A directory in which `group` keeps what each host carries: one file per
        host (`storeFile`), in git-config syntax (`[group "owner/name"]`,
        `carry = member`). In practice a private repository, such as the hosts
        flake (the file is not Nix and nothing imports it, so changing it needs
        no rebuild), so that host names stay out of the groups' (possibly
        public) repositories: a host writes only its own file, `group select`
        and `group deselect` commit it (that file alone), `repos push` publishes
        it, and `group sync` on a new clone restores the choice from it. Unset,
        `group` works from git's state alone.
      '';
    };

    storeFile = lib.mkOption {
      # POSIX extended regular expressions: a brace is a bracket of its own.
      type = lib.types.nullOr (lib.types.strMatching "([^/].*)?[{]host[}].*");
      default = null;
      example = "{host}/groups.conf";
      description = ''
        Where in the store each host's file is, `{host}` standing for the host's
        name (once). Unset, `hosts/{host}.conf`.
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

    mentions = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      example = lib.literalExpression ''
        [
          "''${config.home.homeDirectory}/Documents/git/thecathe/hosts"
          "''${config.home.homeDirectory}/Documents/git/thecathe/devlog/registry.toml"
        ]
      '';
      description = ''
        Files and directories that name repositories by their place: after
        `group move`, each line in them that still names the old place (its
        path, or its `repos` ID) is listed, to be updated by hand.
      '';
    };

    rewrite = lib.mkOption {
      type = lib.types.listOf (lib.types.strMatching "/.+");
      default = [];
      example = lib.literalExpression ''["''${config.home.homeDirectory}/workspaces"]'';
      description = ''
        Git repositories whose files name repositories by their place, in the
        layout of the workspaces repository (`vscode/*.code-workspace` folders,
        `vscode/manifest.json` repos keys, `nvim/<path under ~>/NAME.json`
        sessions). `group move` rewrites what names the old place to the new
        one, moves the nvim folder with it, and commits those files alone, as
        one commit; `group doctor --fix` does the same for a repository moved
        by hand, taking the old place from the manifest's keys. Nothing is
        written while a file it would touch has uncommitted changes. Apart from
        `mentions`, which only lists. A host that has not moved its clones yet
        sees these files name places it does not have, until it moves them (or
        runs `group doctor --fix`).
      '';
    };

    prose = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [];
      example = lib.literalExpression ''
        [
          "''${config.home.homeDirectory}/Documents/git/thecathe/devlog"
          "''${config.home.homeDirectory}/.claude/projects/*/memory"
        ]
      '';
      description = ''
        Files and directories of text (the Markdown and plain text files in
        them) that name repositories by their place: a devlog, the notes Claude
        Code keeps per project. `group doctor --prose` reads them and lists the
        lines that are meant to be true now and name a place a repository has
        left (it is gone from there and cloned elsewhere under the same name),
        `index.md` pages first. What is history, by the page's structure, is
        left alone: a heading with a date in it and what is under it, a
        paragraph, list item or table row that begins with a date, a line with
        a date before the place on it, and a line that says
        `group doctor: ignore`. An entry may hold `*`, expanded when the
        command runs. `group move` counts, for the place it left, the pages
        here that still name it. Nothing in them is ever rewritten: unlike
        `rewrite`, this is text for a person, and unlike `mentions` it is read
        by what it means.
      '';
    };

    publishPrefix = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching "[A-Za-z0-9_.-]+");
      default = null;
      example = "group-";
      description = ''
        What `group publish` puts before a group's folder name to name its
        GitHub repository (`research` becomes `group-research`), so that a
        group does not take the name a project of the same name wants. Only a
        group (a directory with a .gitmodules) gets it, never twice; `--name`
        overrides. Unset, the folder's name alone. `group rename` renames a
        repository published before.
      '';
    };

    registry = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching "/.+");
      default = null;
      example = lib.literalExpression ''"''${config.home.homeDirectory}/Documents/git/thecathe/devlog/registry.toml"'';
      description = ''
        A file with a `[repos."owner/name"]` table for each repository whose
        facts cannot be read from the repository itself (the registry of a
        devlog). `group doctor` wants an entry there for every group with a
        remote, and `group publish` adds one. Unset, `group` neither checks nor
        writes a registry. (This was read from the devlog module's clone
        directory until that module left dots; a host that has such a registry
        sets this to it.)
      '';
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = import ./package.nix {
        inherit pkgs;
        inherit (cfg) store storeFile host mentions registry publishPrefix rewrite prose;
        # References and group actions go through `repos` (where, --only):
        # the one dots.repos installs, with its root, when it is on.
        repos =
          if config.dots.repos.enable or false
          then lib.getExe config.dots.repos.package
          else null;
        reposRoot =
          if config.dots.repos.enable or false
          then config.dots.repos.root
          else null;
      };
      defaultText = lib.literalMD "the `group` CLI built from group.sh";
      description = "The `group` CLI.";
    };
  };

  config = lib.mkIf cfg.enable {
    home.packages = [cfg.package];
  };
}
