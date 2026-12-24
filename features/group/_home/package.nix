# group (see group.sh), as its own file so the module and the behaviour checks
# in checks/group.nix build the very same script. What the package was built
# with travels as GROUP_DEFAULT_* (the store, the file in it, the host, the
# `repos` to call, its root, the places `move` searches for the old path, and
# the devlog registry `doctor` reads and `publish` adds to, the prefix
# `publish` gives a group's repository, the directories `move` and
# `doctor --fix` rewrite, the text `doctor --prose` reads); the same names
# without DEFAULT_ in the environment override.
{
  pkgs,
  store ? null,
  storeFile ? null,
  host ? null,
  repos ? null,
  reposRoot ? null,
  mentions ? [],
  registry ? null,
  publishPrefix ? null,
  rewrite ? [],
  prose ? [],
}:
pkgs.writeShellApplication {
  name = "group";
  runtimeInputs = with pkgs; [git jq coreutils gawk gnugrep gnused util-linux diffutils];
  runtimeEnv =
    pkgs.lib.optionalAttrs (store != null) {GROUP_DEFAULT_STORE = store;}
    // pkgs.lib.optionalAttrs (storeFile != null) {GROUP_DEFAULT_STORE_FILE = storeFile;}
    // pkgs.lib.optionalAttrs (host != null) {GROUP_DEFAULT_HOST = host;}
    // pkgs.lib.optionalAttrs (repos != null) {GROUP_DEFAULT_REPOS = repos;}
    // pkgs.lib.optionalAttrs (reposRoot != null) {GROUP_DEFAULT_REPOS_ROOT = reposRoot;}
    // pkgs.lib.optionalAttrs (mentions != []) {GROUP_DEFAULT_MENTIONS = pkgs.lib.concatStringsSep "\n" mentions;}
    // pkgs.lib.optionalAttrs (registry != null) {GROUP_DEFAULT_REGISTRY = registry;}
    // pkgs.lib.optionalAttrs (publishPrefix != null) {GROUP_DEFAULT_PUBLISH_PREFIX = publishPrefix;}
    // pkgs.lib.optionalAttrs (rewrite != []) {GROUP_DEFAULT_REWRITE = pkgs.lib.concatStringsSep "\n" rewrite;}
    // pkgs.lib.optionalAttrs (prose != []) {GROUP_DEFAULT_PROSE = pkgs.lib.concatStringsSep "\n" prose;};
  text = builtins.readFile ./group.sh;
}
