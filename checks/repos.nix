# repos' behaviour against real git repositories under a throwaway root:
# discovery, every reported field, the refusals (unmerged branch, dirty
# worktree), fetch from a bare origin, the config file. It builds the same
# script the module installs. A real build, not an evaluation, but it only runs
# git on a few tiny repositories.
#
# repos-owners-option is the other half: that the `owners` filter travels from
# package.nix's argument, through its JSON file, to the CLI (the bash check
# drives the script with environment overrides and hand-written config files
# instead). The root is overridden, the owners are the baked ones.
#
# repos-extra-option is the same for `extra`: a repository outside the root,
# declared with its ID, listed by the package built with it.
#
# repos-nested-owners-option: `nestedOwners` likewise, with a submodule that
# only the owner's being named makes appear.
#
# repos-bump-option: `bump` likewise: a push with the package built with it
# makes a group record its kept member's pushed head, and pushes that.
{inputs}: let
  pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
  withNestedOwners = import ../features/repos/_home/package.nix {
    inherit pkgs;
    nestedOwners = ["q"];
  };
  withBump = import ../features/repos/_home/package.nix {
    inherit pkgs;
    bump = true;
    nestedOwners = ["q"];
  };
  withExtra = import ../features/repos/_home/package.nix {
    inherit pkgs;
    # The build directory of a Nix sandbox, where the check makes it.
    extra."q/elsewhere" = "/build/elsewhere";
  };
  repos = import ../features/repos/_home/package.nix {inherit pkgs;};
  owned = import ../features/repos/_home/package.nix {
    inherit pkgs;
    owners = ["q"];
  };
in {
  repos = pkgs.runCommand "repos-behaviour" {nativeBuildInputs = [repos pkgs.git pkgs.jq];} ''
    bash ${./repos-test.sh}
    touch $out
  '';

  repos-owners-option = pkgs.runCommand "repos-owners-option" {nativeBuildInputs = [owned pkgs.git pkgs.jq];} ''
    export HOME=$TMPDIR
    mkdir -p g/o g/q
    git init -q g/o/a
    git init -q g/q/b
    got=$(REPOS_ROOT=$PWD/g repos --json | jq -r '.repos | map(.id) | join(",")')
    if [ "$got" != "q/b" ]; then
      echo "listed: $got" >&2
      echo "wanted: q/b (only the owner the package was built with)" >&2
      exit 1
    fi
    touch $out
  '';

  repos-extra-option = pkgs.runCommand "repos-extra-option" {nativeBuildInputs = [withExtra pkgs.git pkgs.jq];} ''
    export HOME=$TMPDIR
    if [ "$NIX_BUILD_TOP" != /build ]; then
      echo "the build directory is $NIX_BUILD_TOP: the extra repository is declared at /build/elsewhere" >&2
      exit 1
    fi
    mkdir -p g/o
    git init -q g/o/a
    git init -q /build/elsewhere
    got=$(REPOS_ROOT=$PWD/g repos --json | jq -r '.repos | map(.id + "=" + .path) | join(",")')
    want="o/a=$PWD/g/o/a,q/elsewhere=/build/elsewhere"
    if [ "$got" != "$want" ]; then
      echo "listed: $got" >&2
      echo "wanted: $want (the extra repository the package was built with)" >&2
      exit 1
    fi
    touch $out
  '';

  repos-nested-owners-option = pkgs.runCommand "repos-nested-owners-option" {nativeBuildInputs = [withNestedOwners pkgs.git pkgs.jq];} ''
    export HOME=$TMPDIR
    git config --global protocol.file.allow always
    git config --global user.name tester
    git config --global user.email tester@example.invalid
    git config --global init.defaultBranch main
    git init -q lib
    echo 1 >lib/f
    git -C lib add f
    git -C lib commit -q -m one
    mkdir -p g/q g/o
    git init -q g/q/a
    git -C g/q/a submodule add -q "$PWD/lib" sub
    git -C g/q/a commit -q -m sub
    git init -q g/o/b
    git -C g/o/b submodule add -q "$PWD/lib" sub
    git -C g/o/b commit -q -m sub
    got=$(REPOS_ROOT=$PWD/g repos --json | jq -r '.repos | map(.id) | join(",")')
    want="o/b,q/a,q/a/sub"
    if [ "$got" != "$want" ]; then
      echo "listed: $got" >&2
      echo "wanted: $want (the submodule of the owner the package was built with, not the other's)" >&2
      exit 1
    fi
    touch $out
  '';

  repos-bump-option = pkgs.runCommand "repos-bump-option" {nativeBuildInputs = [withBump pkgs.git pkgs.jq];} ''
    export HOME=$TMPDIR
    git config --global protocol.file.allow always
    git config --global user.name tester
    git config --global user.email tester@example.invalid
    git config --global init.defaultBranch main
    for p in leaf top; do
      git init -q --bare $p.git
      git clone -q $p.git seed-$p 2>/dev/null
      echo 1 >seed-$p/f
      git -C seed-$p add f
      git -C seed-$p commit -q -m one
      git -C seed-$p push -q origin main
    done
    mkdir -p g/q
    git clone -q top.git g/q/top
    git clone -q leaf.git g/q/top/leaf
    git -C g/q/top submodule add -q "$PWD/leaf.git" leaf
    git -C g/q/top config -f .gitmodules submodule.leaf.ignore all
    git -C g/q/top config -f .gitmodules submodule.leaf.update none
    git -C g/q/top add .gitmodules
    git -C g/q/top commit -q -m members
    git -C g/q/top push -q origin main
    echo 2 >g/q/top/leaf/f
    git -C g/q/top/leaf commit -q -a -m two
    REPOS_ROOT=$PWD/g repos push q/top
    want=$(git -C g/q/top/leaf rev-parse HEAD)
    got=$(git --git-dir=top.git ls-tree main -- leaf | awk '{ print $3 }')
    if [ "$got" != "$want" ]; then
      echo "top's remote records leaf at $got" >&2
      echo "wanted: $want (a push with the bump the package was built with)" >&2
      exit 1
    fi
    touch $out
  '';
}
