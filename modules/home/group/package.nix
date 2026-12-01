# group (see group.sh), as its own file so the module and the behaviour check
# in checks/group.nix build the very same script. The store and the host name
# the package was built with travel as GROUP_DEFAULT_STORE, GROUP_DEFAULT_STORE_FILE and
# GROUP_DEFAULT_HOST; GROUP_STORE, GROUP_STORE_FILE and GROUP_HOST in the
# environment override.
{
  pkgs,
  store ? null,
  storeFile ? null,
  host ? null,
}:
pkgs.writeShellApplication {
  name = "group";
  runtimeInputs = with pkgs; [git jq coreutils gawk gnugrep gnused util-linux];
  runtimeEnv =
    pkgs.lib.optionalAttrs (store != null) {GROUP_DEFAULT_STORE = store;}
    // pkgs.lib.optionalAttrs (storeFile != null) {GROUP_DEFAULT_STORE_FILE = storeFile;}
    // pkgs.lib.optionalAttrs (host != null) {GROUP_DEFAULT_HOST = host;};
  text = builtins.readFile ./group.sh;
}
