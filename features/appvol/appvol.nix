# appvol: the `appvol` command, the volume of each application's sound set by
# name and remembered (appvol.sh). WirePlumber remembers a level per application
# and gives it to each new stream of that application; this sets one without the
# sound having to play, which is what a notification needs.
#
# The home module (dots.appvol) only installs the command; _package.nix builds it
# and does not depend on dots, so the directory can be lifted into a repository of
# its own as it stands. The check runs the command against stand-ins (_test/).
{
  features.home.appvol = {
    description = "The appvol command: the volume of each application's sound, set by name and remembered by WirePlumber.";
    modules = [
      ({
        config,
        lib,
        pkgs,
        ...
      }: let
        cfg = config.dots.appvol;
      in {
        # Explicit, since an inline module has no path to be told apart by: a
        # configuration that imports it twice gets it once.
        key = "dots-appvol-home";

        options.dots.appvol = {
          package = lib.mkOption {
            type = lib.types.package;
            default = import ./_package.nix {inherit pkgs;};
            defaultText = lib.literalMD "the command built by `features/appvol/_package.nix`";
            description = "The `appvol` command.";
          };
        };

        config = {
          home.packages = [cfg.package];
        };
      })
    ];
  };

  # The command's behaviour against stand-ins for PipeWire and for WirePlumber's
  # stream restore (_test/appvol-test.sh, _test/appvol-stub.sh): its listing,
  # `get`, `set` through a silent stand-in stream and on a stream that is already
  # playing, the three kinds of name, `reset`, its refusals, and the two ways a
  # `set` can fail. It builds the same script the module installs; only
  # `pipewire` is swapped, for a package of the three stand-ins. A real build, but
  # nothing in it plays a sound or touches the real PipeWire.
  #
  # What reaches the command from Nix (the module's switch and package) is
  # evaluated in checks/consumer.nix (consumer-appvol).
  perSystem = {pkgs, ...}: let
    stubs = pkgs.runCommand "appvol-pipewire-stubs" {} ''
      mkdir -p $out/bin
      for tool in pw-dump pw-cat pw-cli; do
        { echo '#!${pkgs.bash}/bin/bash'; cat ${./_test/appvol-stub.sh}; } >$out/bin/$tool
        chmod +x $out/bin/$tool
      done
    '';
    appvol = import ./_package.nix {
      inherit pkgs;
      pipewire = stubs;
    };
  in {
    checks.appvol = pkgs.runCommand "appvol-behaviour" {nativeBuildInputs = [appvol pkgs.jq];} ''
      bash ${./_test/appvol-test.sh}
      touch $out
    '';
  };
}
