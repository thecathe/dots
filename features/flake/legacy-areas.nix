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
  shared = ../../modules/shared;
in {
  flake.modules.homeManager = {
    identity = shared + "/identity.nix";
    services = shared + "/services.nix";
    # dots' general-purpose package list (dots.packages), and the defaults this
    # set gives other areas' options.
    packages = home + "/packages.nix";
    nixd = home + "/nixd.nix";
    nix-your-shell = home + "/nix-your-shell.nix";
    wm = home + "/wm";
    dank = home + "/dank";
    wallpaper = home + "/wallpaper";
    music = home + "/music";
    latex = home + "/latex.nix";
    terminfo = home + "/terminfo.nix";
    git = home + "/git";
    nvim = home + "/nvim";
    stylix = home + "/stylix";
    shell = home + "/shell";
    firefox = home + "/firefox";
    vscode = home + "/vscode";
    obsidian = home + "/obsidian";
    opam = home + "/opam";
    globalprotect = home + "/globalprotect";
    dictation = home + "/dictation";
    flameshot = home + "/flameshot";
    zathura = home + "/zathura";
    navi = home + "/navi";
    repos = home + "/repos";
    group = home + "/group";
    services-cli = home + "/services";
    appvol = home + "/appvol";
    epi = home + "/epi";
    rebuild = home + "/rebuild";
    profiles = home + "/profiles";
  };

  flake.modules.nixos = {
    identity = shared + "/identity.nix";
    services = shared + "/services.nix";
    services-system = nixos + "/services.nix";
    media = nixos + "/media";
    torrent = nixos + "/torrent";
    waydroid = nixos + "/waydroid";
    git = nixos + "/git.nix";
    zsh = nixos + "/zsh.nix";
    terminfo = nixos + "/terminfo.nix";
    direnv = nixos + "/direnv.nix";
    fonts = nixos + "/fonts.nix";
    firefox = nixos + "/firefox.nix";
    nautilus = nixos + "/nautilus.nix";
    docker = nixos + "/docker.nix";
    gpu-screen-recorder = nixos + "/gpu-screen-recorder.nix";
    nix-ld = nixos + "/nix-ld.nix";
    vscode = nixos + "/vscode.nix";
    network-sharing = nixos + "/network-sharing.nix";
    tailscale = nixos + "/tailscale.nix";
    stylix = nixos + "/stylix.nix";
    niri = nixos + "/niri.nix";
    login-sessions = nixos + "/login-sessions.nix";
    profiles = nixos + "/profiles";
  };
}
