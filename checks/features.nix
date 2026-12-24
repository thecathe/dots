# Every feature (`features.home.*`, `features.nixos.*`; features/flake/features.nix),
# imported alone into a plain configuration, none of the constructors in lib/hosts.nix
# and no upstream module added by hand. It must evaluate (one that reads another's
# options without naming it in `needs` fails here) and add what it is for, which must not
# be there without it. A feature with no test below is refused, so a new one gets one.
#
# Split into several checks so that no single one holds every evaluation in memory. Only
# derivation paths are computed: nothing is built.
{inputs}: let
  system = "x86_64-linux";
  lib = inputs.nixpkgs.lib;
  dots = inputs.self;
  pkgs = import inputs.nixpkgs {
    inherit system;
    config.allowUnfree = true;
  };

  hasPackage = name: pkgsList: lib.any (p: lib.getName p == name) pkgsList;

  # What each feature adds: something a host would notice, cheap to read. `null` for the
  # ones that only declare options for others.
  adds = {
    home = {
      appvol = c: hasPackage "appvol" c.home.packages;
      base = c: c.programs.home-manager.enable && c.programs.zsh.enable && c.programs.neovim.enable;
      checkout = null;
      dank = c: (c.programs.dank-material-shell.enable or false);
      desktop = c: (c.programs.dank-material-shell.enable or false) && c.wayland.windowManager.niri.enable;
      dev = c: c.programs.vscode.enable && hasPackage "group" c.home.packages;
      dictation = c: c.systemd.user.services ? voxtype;
      epi = c: c.home.sessionVariables ? EPI_FOREST;
      firefox = c: c.programs.firefox.enable;
      flameshot = c: c.systemd.user.services ? flameshot;
      gaming = c: c.xdg.desktopEntries ? steam;
      git = c: c.programs.git.enable;
      globalprotect = c: hasPackage "globalprotect" c.home.packages;
      gnome = c: c.dconf.settings ? "org/gnome/shell";
      group = c: hasPackage "group" c.home.packages;
      identity = null;
      latex = c: hasPackage "tectonic-wrapped" c.home.packages;
      music = c: hasPackage "playerctl" c.home.packages;
      navi = c: c.programs.navi.enable;
      niri = c: c.wayland.windowManager.niri.enable;
      nix-your-shell = c: c.programs.nix-your-shell.enable;
      nixd = null;
      nvim = c: c.programs.neovim.enable;
      obsidian = c: c.programs.obsidian.enable;
      office = c: hasPackage "libreoffice" c.home.packages;
      opam = c: c.home.activation ? opamGlobalSwitch;
      packages = c: hasPackage "wget" c.home.packages;
      rebuild = c: c.programs.zsh.shellAliases ? rebuild;
      repos = c: hasPackage "repos" c.home.packages;
      services = null; # the command comes with the first entry: consumer-services
      shell = c: c.programs.zsh.enable;
      terminfo = c: c.home.file ? ".terminfo";
      theme = c: c.xresources.properties != null && c.xresources.properties ? "*color0";
      vscode = c: c.programs.vscode.enable;
      wallpaper = c: hasPackage "bing-wallpaper-pin" c.home.packages;
      zathura = c: c.programs.zathura.enable;
    };
    nixos = {
      base = c: c.networking.networkmanager.enable && c.programs.zsh.enable;
      dank = null;
      desktop = c: c.programs.niri.enable && c.services.gvfs.enable;
      dev = c: c.virtualisation.docker.enable && hasPackage "vscode" c.environment.systemPackages;
      direnv = c: c.programs.direnv.enable;
      docker = c: c.virtualisation.docker.enable;
      firefox = c: c.programs.firefox.enable;
      # A font only dots' list has.
      fonts = c: lib.any (p: lib.hasInfix "mononoki" (toString p)) c.fonts.packages;
      gaming = c: c.programs.steam.enable;
      git = c: c.programs.git.enable;
      gnome = c: c.services.desktopManager.gnome.enable;
      gpu-screen-recorder = c: (c.dots.services or {}) ? gsr-ui;
      identity = null;
      immich = c: c.services.immich.enable;
      login-sessions = null; # nothing until an account is listed: features-login-sessions
      media = c: hasPackage "strawberry" c.environment.systemPackages;
      meelo = c: c.systemd.services ? meelo;
      nautilus = c: c.services.gvfs.enable;
      niri = c: c.programs.niri.enable;
      nix-ld = c: c.programs.nix-ld.enable;
      samba = c: c.services.samba.enable;
      services = null;
      tailscale = c: c.services.tailscale.enable;
      terminfo = c: lib.any (p: lib.hasInfix "-kitty-" (toString p) && lib.hasSuffix "-terminfo" (toString p)) c.environment.systemPackages;
      theme = c: c.console.colors != [];
      torrent = c: hasPackage "qbittorrent" c.environment.systemPackages;
      vscode = c: hasPackage "vscode" c.environment.systemPackages;
      waydroid = c: c.virtualisation.waydroid.enable;
      zsh = c: c.programs.zsh.enable;
    };
  };

  # What a feature leaves to the host.
  hostValues = {
    home = {
      epi = {
        dots.epi = {
          package = pkgs.hello;
          forest = "/home/consumer/forest";
        };
      };
      globalprotect = {dots.globalprotect.portal = "vpn.example.com";};
      rebuild = {
        dots.rebuild = {
          flake = "/home/consumer/hosts";
          dots = "/home/consumer/dots";
          switch = "home-manager";
          target = "consumer";
        };
      };
    };
    nixos = {
      immich = {dots.immich.mediaLocation = "/srv/immich";};
      meelo = {dots.meelo.directory = "/srv/meelo";};
    };
  };

  eval = {
    home = modules: (inputs.home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      modules =
        [
          {
            home.username = "consumer";
            home.homeDirectory = "/home/consumer";
            home.stateVersion = "25.11";
          }
        ]
        ++ modules;
    });
    nixos = modules: (lib.nixosSystem {
      inherit system;
      modules =
        [
          # dots.user.name is the host's to set (mkNixos does), and only where declared.
          ({options, ...}: {config = lib.optionalAttrs (options ? dots && options.dots ? user) {dots.user.name = "consumer";};})
          {
            nixpkgs.config.allowUnfree = true;
            system.stateVersion = "25.11";
            fileSystems."/" = {
              device = "/dev/disk/by-label/nixos";
              fsType = "ext4";
            };
            boot.loader.grub.enable = false;
            users.users.consumer.isNormalUser = true;
          }
        ]
        ++ modules;
    });
  };

  drvPath = {
    home = e: e.activationPackage.drvPath;
    nixos = e: e.config.system.build.toplevel.drvPath;
  };
  without = lib.mapAttrs (_: f: (f []).config) eval;

  # The feature alone: its derivation path, once its test holds with it and not without.
  alone = class: name: let
    e = eval.${class} [dots.features.${class}.${name} (hostValues.${class}.${name} or {})];
    test = adds.${class}.${name} or (throw "features: ${class}.${name} has no entry in `adds` (checks/features.nix): say what it adds");
  in
    assert lib.assertMsg (test == null || test e.config) "features: importing ${class}.${name} does not add what it is for";
    assert lib.assertMsg (test == null || !(builtins.tryEval (test without.${class})).value) "features: the test of ${class}.${name} holds without it, so it proves nothing";
      drvPath.${class} e;
  bundles = ["base" "desktop" "dev"];
  shared = class: map (b: dots.features.${class}.${b}) bundles;

  # Checks of at most `size` features each.
  size = 6;
  chunks = xs:
    if xs == []
    then []
    else [(lib.take size xs)] ++ chunks (lib.drop size xs);
  write = name: text: pkgs.writeText name (builtins.unsafeDiscardStringContext text);
  aloneChecks = class:
    lib.listToAttrs (lib.imap1 (i: names: let
        name = "features-${class}-${toString i}";
      in
        lib.nameValuePair name (write name (lib.concatMapStrings (n: "${n} ${alone class n}\n") names)))
      (chunks (lib.attrNames dots.features.${class})));
  # The three bundles together, as the author's machines import them. A feature in none of
  # them must leave nothing behind, its options included: that is what replaced the switches.
  bundleCheck = class: let
    name = "features-${class}-bundles";
    e = eval.${class} (shared class);
    absent = {
      home = ["dictation" "epi" "flameshot" "globalprotect" "rebuild"];
      nixos = ["immich" "meelo" "gpuScreenRecorder"];
    };
    present = lib.filter (o: e.options.dots ? ${o}) absent.${class};
  in {
    ${name} =
      assert lib.assertMsg (present == []) "features: the ${class} bundles declare options of features they do not hold: ${toString present}";
      assert lib.assertMsg (drvPath.${class} (eval.${class} (shared class ++ shared class)) == drvPath.${class} e) "features: importing the ${class} bundles twice changes the configuration";
        write name (drvPath.${class} e);
  };

  # The old names a second user's flake still imports (features/flake/home-modules.nix):
  # each is the feature, its `enable = true` still accepted, with a warning that says what
  # to do, and `enable = false` refused.
  compat = let
    names = lib.attrNames dots.homeModules;
    values = lib.concatMap (n: lib.toList (hostValues.home.${n} or {})) names;
    old = extra: eval.home (map (n: dots.homeModules.${n}) names ++ values ++ extra);
    set = v: map (n: {dots.${n}.enable = v;}) names;
    enabled = old (set true);
    unwarned = lib.filter (n: !(lib.any (lib.hasPrefix "dots.${n}.enable is no longer needed") enabled.config.warnings)) names;
    # Asked of one at a time: which of them accept `false`.
    accepts = lib.filter (n: (builtins.tryEval (drvPath.home (old [{dots.${n}.enable = false;}]))).success) names;
  in {
    features-compat =
      assert lib.assertMsg (drvPath.home (old []) == drvPath.home (eval.home (map (n: dots.features.home.${n}) names ++ values ++ [{dots.servicesCli.enable = false;}]))) "features-compat: homeModules.* are not the features of the same names (less the `services` command that comes with globalprotect)";
      assert lib.assertMsg (drvPath.home enabled == drvPath.home (old [])) "features-compat: `enable = true` changes the configuration";
      assert lib.assertMsg (unwarned == [] && !(lib.any (lib.hasInfix "is no longer needed") (old []).config.warnings)) "features-compat: the warning is missing for ${toString unwarned}, or is shown with nothing set";
      assert lib.assertMsg (accepts == []) "features-compat: `enable = false` is accepted, and does nothing, for ${toString accepts}";
        write "features-compat" (drvPath.home enabled);
  };
in
  aloneChecks "home"
  // aloneChecks "nixos"
  // bundleCheck "home"
  // bundleCheck "nixos"
  // compat
