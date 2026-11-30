# group (see group.sh), as its own file so the module and the behaviour check
# in checks/group.nix build the very same script.
{pkgs}:
pkgs.writeShellApplication {
  name = "group";
  runtimeInputs = with pkgs; [git jq coreutils gawk gnugrep gnused util-linux];
  text = builtins.readFile ./group.sh;
}
