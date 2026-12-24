# group's behaviour against real git repositories in a throwaway directory. It
# builds the same script the module installs.
#
# group: a group with members, one a group itself, the selection git's own way
# (submodule.<name>.active, the submodule.active pathspecs, a recorded url),
# clone in place, the store, pins, the refusals.
#
# group-tree: the verbs that change the tree (new, add, remove, drop, move,
# publish, with a stand-in for gh) and the whole-group push, pull and fetch
# through `repos` (built from the same tree), references included.
#
# group-doctor: `group doctor` under a throwaway $HOME, with two hosts in the
# store (a group one of them names otherwise: renamed), Claude Code folders,
# mention files, the prose of dots.group.prose (what is history by a page's
# structure, what is not), the `rebuild` aliases and a registry. `group-tree`
# also holds what `move` says of prose and of a `rebuild` alias.
#
# group-rewrite: what `group move` and `group doctor --fix` rewrite in the
# directories of dots.group.rewrite (a workspaces repository: VS Code
# workspaces, their manifest, the nvim session tree) under a throwaway $HOME,
# and the manifest url that follows a repository renamed.
#
# group-claude: what they do with Claude Code's project folders (rename, merge,
# the open-session check, against real processes) under a throwaway $HOME and a
# throwaway Claude directory.
#
# group-claudejson: what they do with Claude Code's own ~/.claude.json (its
# `projects` keys and `githubRepoPaths` lists follow, nothing else changes, no value
# is printed; left for an open session or a key at the new place, merged with
# --merge-claude, found for a hand move by the clone's name) under a throwaway
# $HOME.
#
# group-doctor-git: the `gitfile` kind of `group doctor` (a submodule or linked worktree
# whose `.git` file points nowhere, found and mended, checked, never guessed) and the
# `halfgroup` kind (a `group-` repository holding submodules not kept like clones),
# with real repositories under a throwaway $HOME.
{inputs}: let
  pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
  group = import ../features/group/_home/package.nix {inherit pkgs;};
  repos = import ../features/repos/_home/package.nix {inherit pkgs;};
in {
  group = pkgs.runCommand "group-behaviour" {nativeBuildInputs = [group pkgs.git pkgs.jq];} ''
    bash ${./group-test.sh}
    touch $out
  '';
  group-tree = pkgs.runCommand "group-tree-behaviour" {nativeBuildInputs = [group repos pkgs.git pkgs.jq];} ''
    bash ${./group-tree-test.sh}
    touch $out
  '';
  group-doctor = pkgs.runCommand "group-doctor-behaviour" {nativeBuildInputs = [group repos pkgs.git pkgs.jq];} ''
    bash ${./group-doctor-test.sh}
    touch $out
  '';
  group-rewrite = pkgs.runCommand "group-rewrite-behaviour" {nativeBuildInputs = [group repos pkgs.git pkgs.jq];} ''
    bash ${./group-rewrite-test.sh}
    touch $out
  '';
  group-claude = pkgs.runCommand "group-claude-behaviour" {nativeBuildInputs = [group repos pkgs.git pkgs.jq];} ''
    bash ${./group-claude-test.sh}
    touch $out
  '';
  group-claudejson = pkgs.runCommand "group-claudejson-behaviour" {nativeBuildInputs = [group repos pkgs.git pkgs.jq];} ''
    bash ${./group-claudejson-test.sh}
    touch $out
  '';
  group-doctor-git = pkgs.runCommand "group-doctor-git-behaviour" {nativeBuildInputs = [group repos pkgs.git pkgs.jq];} ''
    bash ${./group-doctor-git-test.sh}
    touch $out
  '';
}
