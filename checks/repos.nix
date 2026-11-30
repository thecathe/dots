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
{inputs}: let
  pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
  withExtra = import ../modules/home/repos/package.nix {
    inherit pkgs;
    # The build directory of a Nix sandbox, where the check makes it.
    extra."q/elsewhere" = "/build/elsewhere";
  };
  repos = import ../modules/home/repos/package.nix {inherit pkgs;};
  owned = import ../modules/home/repos/package.nix {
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
}
