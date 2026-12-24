# The module sets hosts import (`homeModules.*`, `nixosModules.default`) and the
# constructors (`lib.mkNixos`, `lib.mkHome`), built from the modules the features
# publish under `flake.modules`. Their names and contents are what they were before
# the dendritic layout, so a host or a second user's flake changes nothing.
#
# `default` is everything, the others are single areas for a flake that wants only
# those (e.g. a second user's own config). Each carries dots' own inputs as the
# `dotsInputs` module argument, so it doesn't depend on what the importing flake
# calls its inputs (keyed, so importing several of them is fine).
#
# `default` and `nixosModules.default` import the upstream modules whose options
# dots sets, so they work in a plain home-manager or NixOS configuration and the
# constructors add nothing of the kind. They are keyed, so a host that imports one
# twice gets it once. They cannot take these from `dotsInputs`: that is a module
# argument, which `imports` may not depend on.
#
# One exception: stylix's home-manager module. On NixOS, stylix's own NixOS module
# imports it into every home-manager user (and copies the system's theme into it),
# so importing it here as well would declare its options twice. `mkHome` adds it
# for a standalone configuration, and features/stylix/_home.nix skips the theme, with a
# warning, where it is absent.
{
  config,
  inputs,
  ...
}: let
  home = config.flake.modules.homeManager;
  nixos = config.flake.modules.nixos;
  hostLib = import ../../lib/hosts.nix {inherit inputs;};

  # dots' own inputs, as the `dotsInputs` module argument of both module sets, so a
  # module does not depend on what the importing flake calls its inputs (keyed, so
  # importing several sets is fine).
  dotsArgs = {
    key = "dots-args";
    _module.args.dotsInputs = inputs;
  };

  # The areas of each `default` set, in order: list options (home.packages,
  # environment.systemPackages, ...) merge in the order of the modules, so the order
  # is part of what a host gets.
  homeAreas = [
    "packages"
    "identity"
    "services"
    "nixd"
    "nix-your-shell"
    "wm"
    "dank"
    "wallpaper"
    "music"
    "latex"
    "terminfo"
    "git"
    "nvim"
    "stylix"
    "shell"
    "firefox"
    "vscode"
    "obsidian"
    "opam"
    "globalprotect"
    "dictation"
    "flameshot"
    "zathura" # epub reader?
    "navi" # cheatsheets, incl. keyboard shortcuts (navi/cheats)
    "repos" # the `repos` CLI; with DMS, the repositories bar menu (dank/repos-menu.nix)
    "group" # the `group` CLI over repositories that hold other repositories as submodules
    "services-cli" # the `services` CLI over dots.services (the services bar menu is dank/services-menu.nix)
    "appvol" # the `appvol` command: the volume of each application's sound, set by name
    "epi" # the `epi` CLI, quick notes into a forester forest; the host supplies the package
    "rebuild" # the `rebuild` and `rebuild-pinned` aliases, for a machine built from a hosts flake
    "profiles" # dots.profile.<name>.enable: named bundles, off by default
  ];
  nixosAreas = [
    "identity"
    "services"
    "services-system"
    "media"
    "torrent"
    "waydroid"
    "git"
    "zsh"
    "terminfo"
    "direnv"
    "fonts"
    "firefox"
    "nautilus"
    "docker"
    "gpu-screen-recorder"
    "nix-ld"
    "vscode"
    "network-sharing"
    "tailscale"
    "stylix"
    "niri"
    "login-sessions"
    "profiles"
  ];
in {
  # Constructors for the wiring every host shares; a host supplies only what
  # is specific to it. See lib/hosts.nix.
  flake.lib = {
    inherit (hostLib) mkNixos mkHome;
    # Font packages shared by every host: `dots.lib.fonts pkgs`.
    fonts = import ../../features/fonts/_fonts.nix;
  };

  flake.homeModules = {
    default = {
      key = "dots-home";
      imports =
        [
          dotsArgs
          inputs.dms.homeModules.dank-material-shell
          inputs.dms-plugin-registry.homeModules.default
          inputs.danksearch.homeModules.default
          inputs.dcal.homeModules.default
        ]
        ++ map (area: home.${area}) homeAreas;
    };
    vscode = {imports = [dotsArgs home.vscode];};
    shell = {imports = [dotsArgs home.shell];};
    nvim = {imports = [dotsArgs home.nvim];};
    # apps
    flameshot = {imports = [dotsArgs home.flameshot];};
    # Needs nothing from dots' inputs, hence no dotsArgs.
    globalprotect = {imports = [home.globalprotect];};
    # The `repos` CLI and its `dots.repos` options, likewise without dotsArgs.
    # The bar menu over it is DankMaterialShell's (features/dank/_home), so it is
    # in `default` only and a consumer of this set gets the CLI alone.
    repos = {imports = [home.repos];};
    # The `appvol` command alone, likewise without dotsArgs; it needs only PipeWire.
    appvol = {imports = [home.appvol];};
  };

  flake.nixosModules.default = {
    key = "dots-nixos";
    imports =
      [
        dotsArgs
        inputs.stylix.nixosModules.stylix
        inputs.dms.nixosModules.dank-material-shell
        inputs.dms-plugin-registry.nixosModules.default
        # nix-gaming's Wine and SteamOS-sysctl modules, which the gaming profile uses
        # (both inert until enabled). Its low-latency PipeWire module is not here.
        inputs.nix-gaming.nixosModules.wine
        inputs.nix-gaming.nixosModules.platformOptimizations
      ]
      ++ map (area: nixos.${area}) nixosAreas;
  };
}
