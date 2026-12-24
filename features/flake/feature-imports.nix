# Features a host chooses by importing them: `features.home.<name>` and
# `features.nixos.<name>`. Importing one gives the feature, the features it needs, and
# its `dots.<area>.enable` switch turned on (as a default, so a plain assignment still
# wins). The bundles `base`, `desktop` and `dev` import several; what differs between
# machines (dictation, flameshot, gaming, ...) is in no bundle.
#
# A bridge (devlog dots/dendritic.md, pass 2): the areas under `flake.modules` keep their
# switches until every consumer imports from here. Then the switches go, this file with
# them, and the names stay.
#
# Use these or the `default` set in one configuration, not both: `default` imports the
# upstream modules (DankMaterialShell, nix-gaming) as well, and those have no key to be
# told apart by, so their options would be declared twice.
#
# An entry:
#   areas     the areas (`flake.modules.<class>`) it consists of
#   needs     the features here that it reads or sets the options of
#   switches  the options it turns on
#   modules   anything else it imports
{
  config,
  inputs,
  lib,
  ...
}: let
  profiles = ../profiles;

  # `exempt`: areas not chosen by themselves. `checkout` comes with the features that need
  # it, `profiles` is taken apart into base, gnome, office and gaming.
  exempt = ["checkout" "profiles"];

  mk = class: published: entries: let
    feature = name: {
      areas ? [],
      needs ? [],
      switches ? [],
      modules ? [],
    }: {
      key = "dots-feature-${class}-${name}";
      imports =
        modules
        ++ map (area: published.${area}) areas
        ++ map (need: features.${need}) needs
        ++ map (switch: lib.setAttrByPath (lib.splitString "." switch) (lib.mkDefault true)) switches;
    };
    features = lib.mapAttrs feature entries;
    # A new area must be put in some feature, or no host could choose it.
    missing = lib.subtractLists (exempt ++ lib.concatMap (e: e.areas or []) (lib.attrValues entries)) (lib.attrNames published);
  in
    lib.throwIf (missing != []) "features.${class}: no feature holds the areas ${toString missing}"
    features;

  # An area with a switch of the same name, and nothing else to it.
  simple = area: {
    areas = [area];
    switches = ["dots.${area}.enable"];
  };

  home = {
    # ---- bundles ----
    base = {
      needs = ["packages" "identity" "services" "nixd" "nix-your-shell" "terminfo" "git" "nvim" "shell" "navi"];
      modules = [(profiles + "/_home/base.nix")];
      switches = ["dots.profile.base.enable"];
    };
    desktop.needs = ["wm" "dank" "wallpaper" "theme" "firefox" "music" "zathura" "obsidian" "appvol"];
    dev.needs = ["vscode" "latex" "opam" "repos" "group"];

    # ---- what the bundles hold ----
    packages = simple "packages" // {needs = ["identity" "services"];};
    identity = {
      areas = ["identity"];
      modules = [({config, ...}: {dots.user.name = lib.mkDefault config.home.username;})];
    };
    # The options and the `services` command, which is on wherever there is an entry.
    services.areas = ["services" "services-cli"];
    nixd.areas = ["nixd"];
    nix-your-shell = {
      areas = ["nix-your-shell"];
      switches = ["dots.nixYourShell.enable"];
    };
    terminfo = simple "terminfo";
    git = simple "git" // {needs = ["identity"];};
    nvim = simple "nvim";
    shell = simple "shell";
    navi = simple "navi";

    wm = {
      areas = ["wm"];
      switches = ["dots.niri.enable"];
    };
    # Its dictation indicator reads the options of dictation, which stays off here.
    dank =
      simple "dank"
      // {
        areas = ["dank" "dictation"];
        needs = ["services"];
        modules = [
          inputs.dms.homeModules.dank-material-shell
          inputs.dms-plugin-registry.homeModules.default
          inputs.danksearch.homeModules.default
          inputs.dcal.homeModules.default
        ];
      };
    # Its plugin is DankMaterialShell's.
    wallpaper = simple "wallpaper" // {needs = ["dank"];};
    theme = simple "theme";
    firefox = simple "firefox";
    music = simple "music";
    zathura = simple "zathura";
    obsidian = simple "obsidian";
    appvol = simple "appvol";

    vscode = simple "vscode";
    latex = simple "latex";
    opam = simple "opam";
    repos = simple "repos";
    group = simple "group";

    # ---- chosen by name ----
    dictation = simple "dictation";
    epi = simple "epi" // {needs = ["services"];}; # the host sets dots.epi.package
    flameshot = simple "flameshot";
    globalprotect = simple "globalprotect" // {needs = ["services"];}; # and dots.globalprotect.portal
    rebuild = simple "rebuild"; # and dots.rebuild.{flake,dots,switch,target}
    gnome = {
      modules = [(profiles + "/_home/gnome.nix")];
      switches = ["dots.profile.gnome.enable"];
    };
    office = {
      modules = [(profiles + "/_home/office.nix")];
      switches = ["dots.profile.office.enable"];
    };
    gaming = {
      modules = [(profiles + "/_home/gaming.nix")];
      switches = ["dots.profile.gaming.enable"];
    };
  };

  nixos = {
    # ---- bundles ----
    base = {
      needs = ["identity" "services" "git" "zsh" "terminfo" "direnv" "nix-ld"];
      modules = [(profiles + "/_nixos/base.nix")];
      switches = ["dots.profile.base.enable"];
    };
    desktop.needs = ["niri" "dank" "theme" "fonts" "firefox" "nautilus" "login-sessions"];
    dev.needs = ["vscode" "docker"];

    # ---- what the bundles hold ----
    identity.areas = ["identity"];
    services = {
      areas = ["services" "services-system"];
      needs = ["identity"];
    };
    git = simple "git" // {needs = ["identity"];};
    zsh = simple "zsh";
    terminfo = simple "terminfo";
    direnv = simple "direnv";
    nix-ld = {
      areas = ["nix-ld"];
      switches = ["dots.nixLd.enable"];
    };

    niri = simple "niri";
    # The system half of DankMaterialShell: the upstream modules alone.
    dank.modules = [
      inputs.dms.nixosModules.dank-material-shell
      inputs.dms-plugin-registry.nixosModules.default
    ];
    theme = simple "theme";
    fonts = simple "fonts";
    firefox = simple "firefox";
    nautilus = simple "nautilus";
    login-sessions.areas = ["login-sessions"];

    vscode = simple "vscode";
    docker = simple "docker" // {needs = ["identity"];};

    # ---- chosen by name ----
    # The music player and the thumbnailers. Its area also declares Immich and Meelo.
    media = simple "media" // {needs = ["services"];};
    immich = {
      areas = ["media"];
      needs = ["services"];
      switches = ["dots.immich.enable"];
    };
    meelo = {
      areas = ["media"];
      needs = ["services" "docker"];
      switches = ["dots.meelo.enable"];
    };
    torrent = simple "torrent";
    waydroid = simple "waydroid";
    tailscale = simple "tailscale" // {needs = ["services"];};
    gpu-screen-recorder = {
      areas = ["gpu-screen-recorder"];
      needs = ["services"];
      switches = ["dots.gpuScreenRecorder.enable"];
    };
    samba = {
      areas = ["network-sharing"];
      needs = ["identity"];
      switches = ["dots.samba.enable"];
    };
    gnome = {
      modules = [(profiles + "/_nixos/gnome.nix")];
      switches = ["dots.profile.gnome.enable"];
    };
    gaming = {
      needs = ["services"];
      modules = [
        inputs.nix-gaming.nixosModules.wine
        inputs.nix-gaming.nixosModules.platformOptimizations
        (import (profiles + "/_nixos/gaming.nix") {inherit inputs;})
      ];
      switches = ["dots.profile.gaming.enable"];
    };
  };
in {
  flake.features = {
    home = mk "home" config.flake.modules.homeManager home;
    nixos = mk "nixos" config.flake.modules.nixos nixos;
  };
}
