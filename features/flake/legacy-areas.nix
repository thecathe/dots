# The areas not yet moved into a feature directory of their own, published by
# path under `flake.modules` like the features are, so that the module sets
# (module-sets.nix) are built the same way from both. An area leaves this list
# when it moves to features/<name>/; at the end of pass 1 of the dendritic layout
# (devlog dots/dendritic.md) the list is empty and modules/ is gone.
#
# Names are the areas' own; where a name was taken twice they say which half they
# are (`services` is the shared dots.services options, `services-cli` the
# home-manager `services` command, `services-system` NixOS's side of them).
let
  home = ../../modules/home;
  nixos = ../../modules/nixos;
in {
  flake.modules.homeManager = {
    wm = home + "/wm";
    dank = home + "/dank";
    wallpaper = home + "/wallpaper";
    nvim = home + "/nvim";
    stylix = home + "/stylix";
    shell = home + "/shell";
    firefox = home + "/firefox";
    dictation = home + "/dictation";
    flameshot = home + "/flameshot";
    profiles = home + "/profiles";
  };

  flake.modules.nixos = {
    media = nixos + "/media";
    torrent = nixos + "/torrent";
    waydroid = nixos + "/waydroid";
    zsh = nixos + "/zsh.nix";
    direnv = nixos + "/direnv.nix";
    firefox = nixos + "/firefox.nix";
    nautilus = nixos + "/nautilus.nix";
    docker = nixos + "/docker.nix";
    gpu-screen-recorder = nixos + "/gpu-screen-recorder.nix";
    nix-ld = nixos + "/nix-ld.nix";
    network-sharing = nixos + "/network-sharing.nix";
    tailscale = nixos + "/tailscale.nix";
    stylix = nixos + "/stylix.nix";
    niri = nixos + "/niri.nix";
    login-sessions = nixos + "/login-sessions.nix";
    profiles = nixos + "/profiles";
  };
}
