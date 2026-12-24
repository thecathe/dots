# dots.repos: every git repository under one directory at a glance. The `repos`
# CLI (repos.sh) prints a table or JSON of each repository's branch, how far it
# is ahead of and behind its upstream, its changed paths, its local branches
# (merged into the integration branch or not) and its worktrees, and does the
# few safe things a menu wants: fetch, delete a merged branch, remove a clean
# worktree. The DMS bar widget that shows the same, with actions, is
# features/dank/_home/repos-menu.nix (plugins/dotsRepos); it reads the CLI's JSON.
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
        too. Each submodule checked out on this machine's clone (its directory
        holds a repository: `git submodule foreach` visits it whether or not git
        has initialised it) is listed right after its superproject as
        `<owner>/<name>/<path>`, and a fetch, pull or push of the superproject,
        bare or named, covers it as well. Submodules of submodules count too,
        at any depth (`<owner>/<name>/a/b` is `b` inside `a`), and a push takes
        each repository after everything under it. Which submodules a clone has
        checked out is that clone's own choice, so machines can carry different
        ones.
      '';
    };

    nestedOwners = lib.mkOption {
      type = lib.types.listOf (lib.types.strMatching "[^/]+");
      default = [];
      example = ["thecathe"];
      description = ''
        Owners whose every repository counts as named in `nested`: the
        submodules checked out in any of their repositories are listed, fetched,
        pulled and pushed with it, without naming each repository. For an owner
        whose submodules are all their own work. **Limitation:** it goes by the
        owner of the repository holding the submodule, not by where the
        submodule points, so a submodule of someone else's repository inside
        one of these is counted too (a push to it would be refused by its
        remote, a pull would pull it). List that submodule's ID
        (`<owner>/<name>/<path>`) in `exclude` to leave it out.
      '';
    };

    extra = lib.mkOption {
      type = lib.types.attrsOf (lib.types.strMatching "/.+");
      default = {};
      example = lib.literalExpression ''{"thecathe/workspaces" = "''${config.home.homeDirectory}/workspaces";}'';
      description = ''
        Repositories that do not live at `<root>/<owner>/<name>`, each declared
        as the ID it is to have (`<owner>/<name>`) and its absolute directory.
        The ID is what everything else reads: the owner filter and the menu's
        grouping take its owner, `exclude`, `integrationBranch` and `nested`
        name it, and `repos path ID` finds it. A listed one is an ordinary
        repository (fetched, pulled and pushed with the rest, its submodules
        counted when it is in `nested`). A directory that is not a repository
        on a machine is skipped there, so one declaration serves every host; an
        entry replaces a repository of the same ID under `root`. Give it the
        owner it has on its remote, so that the `owners` filter keeps it.
      '';
    };

    bump = lib.mkOption {
      type = lib.types.bool;
      default = true;
      example = false;
      description = ''
        Whether `repos push` makes each group record the pushed heads of its
        members kept like clones (`ignore = all` and `update = none` in its
        `.gitmodules`, the `group` CLI's layout), whose new commits git does not
        show. Each such member is pushed first, then its group commits the new
        head (one `chore: bump PATH to ABC1234` commit of that path only) and is
        pushed, and so on outward, so a group's record never lags behind what
        its members have pushed. Only a head that is on a remote and follows the
        recorded commit is recorded; other submodules are never touched.
        `repos push --bump`/`--no-bump` overrides this for one run, and `repos
        bump` records one level without pushing whatever this says. On by
        default: a repository with no kept members (every one outside such a
        group) is pushed exactly as without it. The package built on its own
        (`package.nix` with no arguments) leaves it off.
      '';
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = import ./package.nix {
        inherit pkgs;
        inherit (cfg) root exclude owners nested nestedOwners extra bump;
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
    assertions = let
      malformed = lib.filter (id: builtins.match "[^/]+/[^/]+" id == null) (lib.attrNames cfg.extra);
    in [
      {
        assertion = malformed == [];
        message = "dots.repos.extra: every name must be `<owner>/<name>`; not so: ${lib.concatStringsSep ", " malformed}";
      }
    ];
    home.packages = [cfg.package];
  };
}
