# appvol (see appvol.sh), as its own file so the module and the behaviour check
# in checks/appvol.nix build the very same script. It knows nothing of dots: it
# needs only PipeWire's own tools (pw-dump, pw-cli, pw-cat), which the check
# replaces with stand-ins through `pipewire`, and jq. That is deliberate: the
# directory can be lifted into a repository of its own as it stands.
{
  pkgs,
  pipewire ? pkgs.pipewire,
}:
pkgs.writeShellApplication {
  name = "appvol";
  runtimeInputs = [pipewire] ++ (with pkgs; [jq coreutils util-linux]);
  text = builtins.readFile ./appvol.sh;
}
