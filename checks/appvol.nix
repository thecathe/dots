# The `appvol` command's behaviour against stand-ins for PipeWire and for
# WirePlumber's stream restore (appvol-test.sh, appvol-stub.sh): its listing,
# `get`, `set` through a silent stand-in stream and on a stream that is already
# playing, the three kinds of name, `reset`, its refusals, and the two ways a
# `set` can fail. It builds the same script the module installs; only
# `pipewire` is swapped, for a package of the three stand-ins. A real build, but
# nothing in it plays a sound or touches the real PipeWire.
#
# What reaches the command from Nix (the module's switch and package) is
# evaluated in consumer.nix (consumer-appvol).
{inputs}: let
  pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
  stubs = pkgs.runCommand "appvol-pipewire-stubs" {} ''
    mkdir -p $out/bin
    for tool in pw-dump pw-cat pw-cli; do
      { echo '#!${pkgs.bash}/bin/bash'; cat ${./appvol-stub.sh}; } >$out/bin/$tool
      chmod +x $out/bin/$tool
    done
  '';
  appvol = import ../modules/home/appvol/package.nix {
    inherit pkgs;
    pipewire = stubs;
  };
in {
  appvol = pkgs.runCommand "appvol-behaviour" {nativeBuildInputs = [appvol pkgs.jq];} ''
    bash ${./appvol-test.sh}
    touch $out
  '';
}
