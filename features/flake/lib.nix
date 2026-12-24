# The constructors a host is built with (`dots.lib`).
{inputs, ...}: let
  hostLib = import ../../lib/hosts.nix {inherit inputs;};
in {
  # Constructors for the wiring every host shares; a host supplies only what
  # is specific to it. See lib/hosts.nix.
  flake.lib = {
    inherit (hostLib) mkNixos mkHome;
    # Font packages shared by every host: `dots.lib.fonts pkgs`.
    fonts = import ../fonts/_fonts.nix;
  };
}
