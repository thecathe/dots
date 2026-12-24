# What a feature's options do, for the features whose options are worth a check: the
# checkout's place, `rebuild`, `epi`, `base`, `gnome`, `gaming`, `office`, the login
# sessions, and the option names that moved. Every feature is imported into a plain
# configuration (checks/features.nix is the one that goes through all of them).
#
# Only derivation paths are computed, and the odd small file read back, so this stays cheap.
{inputs}: let
  system = "x86_64-linux";
  lib = inputs.nixpkgs.lib;
  dots = inputs.self;

  # No overlays: nothing here may depend on what a constructor adds to pkgs.
  pkgs = import inputs.nixpkgs {
    inherit system;
    config.allowUnfree = true;
  };

  # Not called `base`: a local name beats one that `with dots.features.home` brings.
  consumer = {
    home.username = "consumer";
    home.homeDirectory = "/home/consumer";
    home.stateVersion = "25.11";
  };

  homeEval = modules:
    inputs.home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      modules = [consumer] ++ modules;
    };
  home = modules: (homeEval modules).config;
  homeDrv = modules: (homeEval modules).activationPackage.drvPath;

  nixos = modules:
    lib.nixosSystem {
      inherit system;
      modules =
        [
          # Only where a feature declares it.
          ({options, ...}: {config = lib.optionalAttrs (options ? dots && options.dots ? user) {dots.user.name = "consumer";};})
          {
            nixpkgs.config.allowUnfree = true;
            system.stateVersion = "25.11";
            fileSystems."/" = {
              device = "/dev/disk/by-label/nixos";
              fsType = "ext4";
            };
            boot.loader.grub.enable = false;
          }
        ]
        ++ modules;
    };

  homeFeatures = dots.features.home;
  nixosFeatures = dots.features.nixos;
  # What the author's machines share.
  homeShared = with homeFeatures; [base desktop dev];
  alone = home homeShared;

  hasPackage = name: pkgsList: lib.any (p: lib.getName p == name) pkgsList;

  # Named so that the failing assert says which one it was.
  written = name: text: assertion:
    lib.assertMsg assertion "features-${name}: ${text}";
in {
  # dots.checkout is the one place that says where the working copy is: moving it
  # must move every module that reads or writes a file in it, and none may keep the
  # default location (or a bare $HOME/dots) written out by hand. Scripts are read
  # back from the store (a few bytes each), so what is checked is what would run.
  features-checkout = let
    moved = home (homeShared ++ [{dots.checkout = "/srv/dots";}]);
    stale = text: lib.hasInfix "/home/consumer/dots" text || lib.hasInfix "$HOME/dots" text || lib.hasInfix "%h/dots" text || lib.hasInfix "~/dots" text;
    script = drv: builtins.readFile (toString drv);
    execStart = svc: lib.head (lib.toList svc.Service.ExecStart);
    pkgScript = name: let
      p = lib.findFirst (p: lib.getName p == name) (throw "features-checkout: no package ${name}") moved.home.packages;
    in
      builtins.readFile "${p}/bin/${name}";
    texts = {
      "dank settings seed" = script (execStart moved.systemd.user.services.dank-settings-repair);
      "dank dock reset" = script (lib.head (lib.toList moved.systemd.user.services.dms.Service.ExecStartPre));
      "dank session seed" = moved.home.activation.dankMaterialShellSession.data;
      "zsh PATH and aliases" = moved.programs.zsh.initContent;
      "kitty nvim binding" = moved.programs.kitty.keybindings."ctrl+shift+d";
      "dank settings path unit" = lib.concatStrings moved.systemd.user.paths.dank-settings-repair.Path.PathModified;
      "bing-wallpaper-pin" = pkgScript "bing-wallpaper-pin";
      "bing-wallpaper-unpin" = pkgScript "bing-wallpaper-unpin";
    };
    leftovers = lib.filterAttrs (_: stale) texts;
    movedAll = lib.filterAttrs (_: t: !(lib.hasInfix "/srv/dots" t)) texts;
  in
    assert written "checkout" "the default is not the home directory's dots" (alone.dots.checkout == "/home/consumer/dots");
    assert written "checkout" "these still spell the default location by hand: ${toString (lib.attrNames leftovers)}" (leftovers == {});
    assert written "checkout" "these ignore dots.checkout: ${toString (lib.attrNames movedAll)}" (movedAll == {});
      pkgs.writeText "features-checkout-evaluates" "ok";

  # The `rebuild` aliases: not imported, they are absent; imported, `rebuild`
  # snapshots the configured dots checkout before it builds (never inline, see the
  # module), overrides the named input with it and any localInputs, and both
  # aliases start in the hosts checkout. The tool `check` is built here too, so
  # shellcheck runs over it and the snapshot script on every `nix flake check`.
  features-rebuild = let
    aliases =
      (home (homeShared
        ++ [
          homeFeatures.rebuild
          {
            dots.rebuild = {
              flake = "/srv/my hosts";
              dots = "/srv/dots";
              input = "cathe-dots";
              switch = "home-manager";
              target = "consumer@box";
              localInputs.extra = "path:/srv/extra";
            };
          }
        ])).programs.zsh.shellAliases;
    rebuild = aliases.rebuild or "";
    pinned = aliases.rebuild-pinned or "";
  in
    assert written "rebuild" "the aliases exist without the rebuild feature" (!(alone.programs.zsh.shellAliases ? rebuild));
    assert written "rebuild" "rebuild does not snapshot the configured checkout first: ${rebuild}" (lib.hasInfix "dots_ref=$(dots-snapshot /srv/dots) && " rebuild);
    assert written "rebuild" "rebuild does not override the named input and the local ones: ${rebuild}" (lib.hasInfix ''--override-input cathe-dots "$dots_ref"'' rebuild && lib.hasInfix "--override-input extra path:/srv/extra" rebuild);
    assert written "rebuild" "the aliases do not start in the hosts checkout: ${pinned}" (lib.hasInfix "cd '/srv/my hosts' && " rebuild && lib.hasInfix "cd '/srv/my hosts' && " pinned);
    assert written "rebuild" "rebuild-pinned overrides an input: ${pinned}" (!(lib.hasInfix "--override-input" pinned) && lib.hasInfix "home-manager switch --flake .#consumer@box)" pinned);
      pkgs.runCommand "features-rebuild" {} ''
        test -x ${import ../tools/check/package.nix {inherit pkgs;}}/bin/check
        touch $out
      '';

  # The `epi` CLI: not imported, nothing of it is there; imported, the package the
  # host supplied is installed and EPI_FOREST is set for shells and for the systemd
  # user session; without a package or a forest, an assertion says so (dots does
  # not take epi as an input, so there is no default package to fall back on). The
  # note window (dots.epi.web) is the same: with its package it is installed with a
  # launcher entry, a niri rule floats it and docks it to the side asked for, with
  # one key (Mod+E), an app-id of its own that its rule matches exactly (a test
  # build's is left alone), and the input method the host names in its command.
  features-epi = let
    stub = pkgs.writeShellScriptBin "epi" "exit 0";
    on = extra: home (homeShared ++ [homeFeatures.epi extra]);
    full = on {
      dots.epi.package = stub;
      dots.epi.forest = "/srv/notes";
    };
    rule = c: c.wayland.windowManager.niri.extraConfig;
    # The keys are in a binds file the niri config includes: its text, or null.
    keysOf = c: let
      m = builtins.match ".*include \"([^\"]*epi-binds\\.kdl)\".*" (rule c);
    in
      if m == null
      then null
      else builtins.readFile (builtins.head m);
    # The web window: a package of its own, set or not, over the same forest.
    webStub = pkgs.writeShellScriptBin "epi-window-web" "exit 0";
    webOn = mods:
      home (homeShared
        ++ [
          homeFeatures.epi
          {
            dots.epi = {
              package = stub;
              forest = "/srv/notes";
            };
          }
        ]
        ++ mods);
    web = webOn [{dots.epi.web.package = webStub;}];
    webIm = webOn [
      {
        dots.epi.web.package = webStub;
        dots.epi.web.gtkImModule = "ibus";
      }
    ];
    webLeft = webOn [
      {
        dots.epi.web.package = webStub;
        dots.epi.window.side = "left";
        dots.epi.settings.window.width = 0.5;
      }
    ];
    # the old name of the width, renamed into the settings
    webOldWidth = webOn [
      {
        dots.epi.web.package = webStub;
        dots.epi.web.width = 0.6;
      }
    ];
    webSettings = webOn [{dots.epi.settings.words.stack = "pile";}];
    webKeyed = webOn [
      {
        dots.epi.web.package = webStub;
        dots.epi.web.key = "Mod+Shift+E";
      }
    ];
    webNoKey = webOn [
      {
        dots.epi.web.package = webStub;
        dots.epi.web.key = null;
      }
    ];
    # no key bound without its package
    webKeyOnly = webOn [{dots.epi.web.key = "Mod+E";}];
    # The resident web window: the flag on the command, a key that ends it for real, and a row in the services menu
    residentOn = extra:
      webOn [
        {
          dots.epi.web.package = webStub;
          dots.epi.web.resident = true;
        }
        extra
      ];
    webResident = residentOn {};
    webResidentIm = residentOn {dots.epi.web.gtkImModule = "ibus";};
    webResidentNoQuit = residentOn {dots.epi.web.quitKey = null;};
    webResidentKeyed = residentOn {dots.epi.web.quitKey = "Mod+Shift+Q";};
    webResidentNoOpenKey = residentOn {dots.epi.web.key = null;};
    svc = c: c.dots.services.epi-window or null;
    webExe = "${webStub}/bin/epi-window-web";
    webSpawns = pre: ''{ spawn ${pre}"epi-window-web" "--app-id" "dev.thecathe.epi" "--forest" "/srv/notes"; }'';
    # the regex of the web window's rule, as niri reads it
    webRegex = c: let
      m = builtins.match ".*match app-id=r#\"([^\"]*thecathe[^\"]*)\"#.*" (rule c);
    in
      if m == null
      then null
      else builtins.head m;
    # home-manager throws before it hands back a configuration that fails an
    # assertion, so the failing cases evaluate the module alone, over stand-ins for
    # the options it sets, and read its assertions there.
    stand-ins = {
      options = with lib.types; {
        assertions = lib.mkOption {
          type = listOf unspecified;
          default = [];
        };
        home.packages = lib.mkOption {
          type = listOf package;
          default = [];
        };
        home.sessionVariables = lib.mkOption {
          type = attrsOf str;
          default = {};
        };
        systemd.user.sessionVariables = lib.mkOption {
          type = attrsOf str;
          default = {};
        };
        xdg.desktopEntries = lib.mkOption {
          type = attrsOf unspecified;
          default = {};
        };
        xdg.configFile = lib.mkOption {
          type = attrsOf unspecified;
          default = {};
        };
        wayland.windowManager.niri.extraConfig = lib.mkOption {
          type = lines;
          default = "";
        };
        dots.services = lib.mkOption {
          type = attrsOf unspecified;
          default = {};
        };
      };
    };
    alone' = extra: (lib.evalModules {modules = [../features/epi/_home.nix stand-ins {_module.args.pkgs = pkgs;} extra];}).config;
    failed = c: map (a: a.message) (lib.filter (a: !a.assertion) c.assertions);
    mentions = word: c: lib.any (lib.hasInfix word) (failed c);
  in
    assert written "epi" "EPI_FOREST is set without the epi feature" (!(alone.home.sessionVariables ? EPI_FOREST) && !(alone.systemd.user.sessionVariables ? EPI_FOREST));
    assert written "epi" "the supplied package is not installed" (lib.elem stub full.home.packages);
    assert written "epi" "EPI_FOREST is not the forest for shells and systemd" (full.home.sessionVariables.EPI_FOREST or null == "/srv/notes" && full.systemd.user.sessionVariables.EPI_FOREST or null == "/srv/notes");
    assert written "epi" "a full configuration fails an assertion of the module alone: ${toString (failed (alone' {
      dots.epi = {
        package = stub;
        forest = "/srv/notes";
      };
    }))}" (failed (alone' {
        dots.epi = {
          package = stub;
          forest = "/srv/notes";
        };
      })
      == []);
    assert written "epi" "no assertion names the missing package" (mentions "dots.epi.package" (alone' {dots.epi.forest = "/srv/notes";}));
    assert written "epi" "no assertion names the missing forest" (mentions "dots.epi.forest" (alone' {dots.epi.package = stub;}));
    assert written "epi" "the web window's rule, entry, key or package is there without its package" (!(full.xdg.desktopEntries ? epi-web) && webRegex full == null && keysOf full == null && !(lib.elem webStub full.home.packages) && keysOf webKeyOnly == null);
    assert written "epi" "the web window's package is not installed" (lib.elem webStub web.home.packages);
    assert written "epi" "the web window has no launcher entry, or it does not start it with the app-id the rule matches, on the forest: ${web.xdg.desktopEntries.epi-web.exec or "none"}" (web.xdg.desktopEntries.epi-web.exec or null == "epi-window-web --app-id dev.thecathe.epi --forest /srv/notes");
    assert written "epi" "the input method is not in the launcher entry's environment: ${webIm.xdg.desktopEntries.epi-web.exec or "none"}" (webIm.xdg.desktopEntries.epi-web.exec or null == "env GTK_IM_MODULE=ibus epi-window-web --app-id dev.thecathe.epi --forest /srv/notes");
    assert written "epi" "Mod+E does not open the web window on the forest, or the input method is not in its command" (keysOf web != null && lib.hasInfix "Mod+E hotkey-overlay-title=\"epi: a note (window)\" ${webSpawns ""}" (keysOf web) && keysOf webIm != null && lib.hasInfix "Mod+E hotkey-overlay-title=\"epi: a note (window)\" ${webSpawns ''"env" "GTK_IM_MODULE=ibus" ''}" (keysOf webIm));
    assert written "epi" "the web window's key is not the one asked for" (lib.hasInfix "Mod+Shift+E hotkey-overlay-title" (keysOf webKeyed) && !(lib.hasInfix "Mod+E " (keysOf webKeyed)));
    assert written "epi" "with the web key null, niri still includes a binds file, or the window lost its rule or entry" (keysOf webNoKey == null && webRegex webNoKey != null && web.xdg.desktopEntries ? epi-web);
    assert written "epi" "the web window's rule does not float it, or its width is not a third by default (and the width asked for otherwise)" (lib.hasInfix "open-floating true" (rule web) && lib.hasInfix "default-column-width { proportion 0.333300; }" (rule web) && lib.hasInfix "default-column-width { proportion 0.500000; }" (rule webLeft));
    assert written "epi" "the old dots.epi.web.width is not the window's width any more" (lib.hasInfix "default-column-width { proportion 0.600000; }" (rule webOldWidth));
    assert written "epi" "epi's settings file is written without the epi feature, or not written with it" (!(alone.xdg.configFile ? "epi/config.toml") && full.xdg.configFile ? "epi/config.toml");
    assert written "epi" "the settings file is not the checked one: built by `epi config check`" (lib.hasInfix "epi config check /nix/store/" (toString full.xdg.configFile."epi/config.toml".source.buildCommand or ""));
    assert written "epi" "a setting does not change the settings file" (webSettings.xdg.configFile."epi/config.toml".source.drvPath != web.xdg.configFile."epi/config.toml".source.drvPath);
    assert written "epi" "the web window is not docked to the side asked for (dots.epi.window.side)" (lib.hasInfix "relative-to=\"top-right\"" (rule web) && lib.hasInfix "relative-to=\"top-left\"" (rule webLeft));
    assert written "epi" "the web window's rule does not match its app-id exactly (anchored at both ends, the dot is a dot, and a test build's app-id is left alone): ${toString (webRegex web)}" (let r = webRegex web; in r != null && lib.hasPrefix "^" r && lib.hasSuffix "$" r && builtins.match r "dev.thecathe.epi" != null && builtins.match r "dev.thecathe.epi.test" == null && builtins.match r "devXthecatheXepi" == null && builtins.match r "xdev.thecathe.epi" == null);
    assert written "epi" "the retired nvim window still has a key, a rule or an entry" (!(lib.hasInfix "Mod+N" (keysOf web)) && !(lib.hasInfix "app-id=r#\"^epi$\"#" (rule web)) && !(web.xdg.desktopEntries ? epi-scratch) && !(web.xdg.desktopEntries ? epi-tree));
    assert written "epi" "a host that still sets the nvim window's package or keys is not told it is retired" (lib.all (o:
      mentions "nvim note window is retired" (alone' {
        dots.epi =
          {
            package = stub;
            forest = "/srv/notes";
          }
          // o;
      })) [{window.package = stub;} {window.keys.scratch = "Mod+N";} {window.keys.tree = null;}]);
    assert written "epi" "a resident window is there without being asked for: --resident, a quit key or a services row by default" (!(lib.hasInfix "--resident" (keysOf web)) && !(lib.hasInfix "--resident" web.xdg.desktopEntries.epi-web.exec) && !(lib.hasInfix "--quit" (keysOf web)) && svc web == null && !(lib.hasInfix "--quit" (keysOf webKeyed)));
    assert written "epi" "a resident window is not started with --resident, by its key or by its launcher entry: ${webResident.xdg.desktopEntries.epi-web.exec}" (lib.hasInfix ''Mod+E hotkey-overlay-title="epi: a note (window)" { spawn "epi-window-web" "--app-id" "dev.thecathe.epi" "--forest" "/srv/notes" "--resident"; }'' (keysOf webResident) && webResident.xdg.desktopEntries.epi-web.exec == "epi-window-web --app-id dev.thecathe.epi --forest /srv/notes --resident");
    assert written "epi" "the input method is not kept in front of a resident window's command" (lib.hasInfix ''{ spawn "env" "GTK_IM_MODULE=ibus" "epi-window-web" "--app-id" "dev.thecathe.epi" "--forest" "/srv/notes" "--resident"; }'' (keysOf webResidentIm));
    assert written "epi" "Mod+Ctrl+Q does not end the resident window (--quit, by its app-id, with no forest): ${keysOf webResident}" (lib.hasInfix ''Mod+Ctrl+Q hotkey-overlay-title="epi: end the window (resident)" { spawn "epi-window-web" "--app-id" "dev.thecathe.epi" "--quit"; }'' (keysOf webResident));
    assert written "epi" "the quit key is bound with it null, or is not the one asked for" (!(lib.hasInfix "--quit" (keysOf webResidentNoQuit)) && lib.hasInfix "Mod+Shift+Q hotkey-overlay-title" (keysOf webResidentKeyed) && !(lib.hasInfix "Mod+Ctrl+Q" (keysOf webResidentKeyed)));
    assert written "epi" "with the open key null, a resident window has no quit key, or niri has no binds file, or the open key is still there" (keysOf webResidentNoOpenKey != null && lib.hasInfix "--quit" (keysOf webResidentNoOpenKey) && !(lib.hasInfix "Mod+E " (keysOf webResidentNoOpenKey)));
    assert written "epi" "the services menu's row is not there for a resident window, or it says the wrong thing: ${builtins.toJSON (svc webResident)}" (svc webResident != null && (svc webResident).label == "epi window" && (svc webResident).status == [webExe "--app-id" "dev.thecathe.epi" "--status"] && (svc webResident).down == [webExe "--app-id" "dev.thecathe.epi" "--quit"]);
    assert written "epi" "the row's up does not start a hidden resident window, on the forest, in a scope of its own, by the package's path: ${builtins.toJSON (svc webResident).up}" ((svc webResident).up == ["systemd-run" "--user" "--scope" "--collect" "--quiet" webExe "--app-id" "dev.thecathe.epi" "--forest" "/srv/notes" "--resident" "--hidden"]);
    assert written "epi" "the row's up lacks the input method the host named, or has one it did not" ((svc webResidentIm).up == ["systemd-run" "--user" "--scope" "--collect" "--quiet" "env" "GTK_IM_MODULE=ibus" webExe "--app-id" "dev.thecathe.epi" "--forest" "/srv/notes" "--resident" "--hidden"] && !(lib.elem "env" (svc webResident).up));
    assert written "epi" "the row's switch timeout is shorter than the launcher's waits (eight seconds to end, fifteen to start)" ((svc webResident).switchTimeout >= 15);
      pkgs.writeText "features-epi" "ok";

  # The NixOS `base` feature: it sets what it says, and a host's
  # own plain assignment beats every value a profile sets, including the two it
  # sets above mkDefault (the sysctl and NIX_PATH, which nixpkgs defaults itself).
  features-base = let
    based = (nixos [nixosFeatures.base]).config;
    overridden =
      (nixos [
        nixosFeatures.base
        {
          boot.loader.systemd-boot.configurationLimit = 5;
          boot.kernel.sysctl."fs.inotify.max_user_watches" = 4096;
          nix.nixPath = ["nixpkgs=/srv/nixpkgs"];
          networking.networkmanager.enable = false;
          environment.systemPackages = [pkgs.hello];
        }
      ]).config;
    user = c: c.users.users.consumer;
  in
    assert written "base" "base does not turn on what it bundles" (based.networking.networkmanager.enable && based.services.pipewire.enable && hasPackage "xplr" based.environment.systemPackages);
    assert written "base" "base does not set up the dots user" ((user based).isNormalUser && lib.elem "wheel" (user based).extraGroups);
    assert written "base" "base's NIX_PATH is not the single pinned nixpkgs: ${toString based.nix.nixPath}" (lib.length based.nix.nixPath == 1 && lib.hasPrefix "nixpkgs=/nix/store/" (lib.head based.nix.nixPath));
    assert written "base" "base's inotify limit is not set" (based.boot.kernel.sysctl."fs.inotify.max_user_watches" == 1048576);
    assert written "base" "a host's own values do not beat base's" (
      overridden.boot.loader.systemd-boot.configurationLimit
      == 5
      && overridden.boot.kernel.sysctl."fs.inotify.max_user_watches" == 4096
      && overridden.nix.nixPath == ["nixpkgs=/srv/nixpkgs"]
      && !overridden.networking.networkmanager.enable
    );
    assert written "base" "a host's own package replaces base's list instead of adding to it" (hasPackage "hello" overridden.environment.systemPackages && hasPackage "xplr" overridden.environment.systemPackages);
      pkgs.writeText "features-base" (builtins.unsafeDiscardStringContext based.system.build.toplevel.drvPath);

  # `gnome` and `gaming` on both sides, home `base` and `office`: each sets what it says,
  # none of them comes with the shared bundles, and a host's own values beat theirs.
  features-gnome-gaming-home = let
    shared = (nixos (with nixosFeatures; [base desktop dev])).config;
    gnomed = (nixos [nixosFeatures.gnome]).config;
    homeBased = home [homeFeatures.base];
    homeGnome = home [homeFeatures.gnome];
    homeMoved = home [homeFeatures.base {dots.checkout = "/srv/dots";}];
    gamed = (nixos [nixosFeatures.gaming]).config;
    homeGaming = env:
      home [
        homeFeatures.gaming
        {dots.profile.gaming.steamEnv = env;}
      ];
    homeOffice = home [homeFeatures.office];
    homeOverridden = home [
      homeFeatures.base
      homeFeatures.gnome
      {
        gtk.gtk3.extraConfig.gtk-theme-name = "Adwaita";
        fonts.fontconfig.enable = false;
        home.packages = [pkgs.hello];
      }
    ];
    # dconf values come back as GVariants; .value is the list itself.
    shellExtensions = c: (c.dconf.settings."org/gnome/shell".enabled-extensions or {value = [];}).value;
  in
    assert written "gnome-gaming-home" "the bundles bring GNOME or Steam" (!shared.services.desktopManager.gnome.enable && !shared.programs.steam.enable);
    assert written "gnome-gaming-home" "gnome does not turn on GNOME and GDM" (gnomed.services.desktopManager.gnome.enable && gnomed.services.displayManager.gdm.enable);
    assert written "gnome-gaming-home" "gnome does not trim the core apps" (lib.any (p: lib.getName p == "geary") gnomed.environment.gnome.excludePackages);
    assert written "gnome-gaming-home" "the home bundles bring GNOME's extensions, the Steam entry or LibreOffice" (shellExtensions alone == [] && !(alone.xdg.desktopEntries ? steam) && !(hasPackage "libreoffice" alone.home.packages));
    assert written "gnome-gaming-home" "home base does not set its values" (homeBased.programs.home-manager.enable && homeBased.fonts.fontconfig.enable);
    assert written "gnome-gaming-home" "home gnome does not turn on its extensions" (lib.length (shellExtensions homeGnome) == 7 && hasPackage "gnome-shell-extension-vitals" homeGnome.home.packages);
    assert written "gnome-gaming-home" "home gnome does not set the dark GTK theme" (homeGnome.gtk.enable && homeGnome.gtk.gtk3.extraConfig.gtk-theme-name == "adw-gtk3-dark");
    assert written "gnome-gaming-home" "a host's own values do not beat the home features'" (homeOverridden.gtk.gtk3.extraConfig.gtk-theme-name == "Adwaita" && !homeOverridden.fonts.fontconfig.enable);
    assert written "gnome-gaming-home" "home base does not put the checkout's bin on PATH, or it does not follow dots.checkout" (homeBased.home.sessionPath == ["/home/consumer/dots/bin"] && homeMoved.home.sessionPath == ["/srv/dots/bin"]);
    assert written "gnome-gaming-home" "gaming does not set up Steam, its tools and the server ports" (gamed.programs.steam.enable && gamed.programs.steam.platformOptimizations.enable && gamed.programs.gamemode.enable && hasPackage "mo2installer" gamed.environment.systemPackages && gamed.systemd.services ? steam-server-ports && lib.elem "https://nix-gaming.cachix.org" gamed.nix.settings.substituters);
    assert written "gnome-gaming-home" "the Steam entry does not run Steam plainly without steamEnv" ((homeGaming []).xdg.desktopEntries.steam.exec == "steam -pipewire %U");
    assert written "gnome-gaming-home" "the Steam entry does not put steamEnv in front of Steam, in order" ((homeGaming ["B=2" "A=1"]).xdg.desktopEntries.steam.exec == "env B=2 A=1 steam -pipewire %U");
    assert written "gnome-gaming-home" "office does not add LibreOffice" (hasPackage "libreoffice" homeOffice.home.packages);
    assert written "gnome-gaming-home" "a host's own package replaces home gnome's list instead of adding to it" (hasPackage "hello" homeOverridden.home.packages && hasPackage "adw-gtk3" homeOverridden.home.packages);
      pkgs.writeText "features-gnome-gaming-home" (builtins.unsafeDiscardStringContext (gnomed.system.build.toplevel.drvPath + (homeDrv [homeFeatures.gnome])));

  # dots.loginSessions (features/login-sessions/_nixos.nix): nothing at all when empty,
  # and an entry hands the session to the module instead of `defaultSession`.
  features-login-sessions = let
    withSession =
      (nixos [
        nixosFeatures.identity
        nixosFeatures.desktop
        {
          services.displayManager.gdm.enable = true;
          users.users.consumer.isNormalUser = true;
          dots.loginSessions.consumer = "niri";
        }
      ]).config;
  in
    assert written "login-sessions" "the empty default changes the display manager" ((nixos [nixosFeatures.identity nixosFeatures.desktop]).config.services.displayManager.defaultSession == "niri");
    assert written "login-sessions" "an entry leaves defaultSession set" (withSession.services.displayManager.defaultSession == null);
    assert written "login-sessions" "an entry does not set the session at the login screen's start" (lib.hasInfix "/bin/set-login-sessions" withSession.systemd.services.display-manager.preStart && lib.hasInfix "consumer=niri" withSession.systemd.services.display-manager.preStart);
      pkgs.writeText "features-login-sessions" (builtins.unsafeDiscardStringContext withSession.system.build.toplevel.drvPath);

  # Options that moved into the `dots.*` namespace keep their old names for a release:
  # a host written before the move still works, and is told, in a build warning, what to
  # rename. Each old name is set to a harmless value and must land on the new one, and
  # must produce a warning that names both. Setting the new names produces none.
  features-renames = let
    renamed = [
      {
        old = ["dank" "settingsState"];
        value = {testState = true;};
      }
      {
        old = ["dank" "settingsOverlayKeys"];
        value = ["testOverlayKey"];
      }
      {
        old = ["dank" "settingsOverlay"];
        value = {controlCenterWidgets = ["x"];};
      }
      {
        old = ["dank" "curatedMenu" "entries"];
        value = [];
      }
      {
        old = ["programs" "vscode" "workspaces" "dir"];
        value = "/srv/workspaces";
      }
      {
        old = ["programs" "vscode" "profileUiState" "enable"];
        value = true;
      }
      {
        old = ["programs" "vscode" "profileUiState" "seed"];
        value = true;
      }
      {
        old = ["programs" "vscode" "profileUiState" "filesContainer"];
        value = "workbench.views.service.sidebar.4337fe0b-3e0d-40ce-9701-c62f345cfd7a"; # the value dots sets itself: equal definitions merge
      }
    ];
    # The new path: `dank.*` -> `dots.dank.*`, `programs.vscode.*` -> `dots.vscode.*`.
    newOf = old:
      if lib.take 2 old == ["programs" "vscode"]
      then ["dots" "vscode"] ++ lib.drop 2 old
      else ["dots"] ++ old;
    dotted = lib.concatStringsSep ".";
    configOf = r: home (homeShared ++ [(lib.setAttrByPath r.old r.value)]);
    configNew = r: home (homeShared ++ [(lib.setAttrByPath (newOf r.old) r.value)]);
    mentions = r: c: lib.any (w: lib.hasInfix "`${dotted r.old}'" w && lib.hasInfix "`${dotted (newOf r.old)}'" w) c.warnings;
    silent = c: !(lib.any (w: lib.hasInfix "has been renamed" w) c.warnings);
    # Some of these merge with values dots sets itself, so a set value must be contained in the result, not equal to it.
    landed = r: let
      got = lib.attrByPath (newOf r.old) null (configOf r);
    in
      if builtins.isAttrs r.value
      then lib.all (k: got ? ${k}) (lib.attrNames r.value)
      else if builtins.isList r.value
      then lib.all (x: lib.elem x got) r.value
      else got == r.value;
    notLanding = lib.filter (r: !(landed r)) renamed;
    notWarning = lib.filter (r: !(mentions r (configOf r))) renamed;
    newWarns = lib.filter (r: !(silent (configNew r))) renamed;
  in
    assert written "renames" "these old names do not reach the new option: ${toString (map (r: dotted r.old) notLanding)}" (notLanding == []);
    assert written "renames" "these old names do not warn, or the warning lacks one of the two names: ${toString (map (r: dotted r.old) notWarning)}" (notWarning == []);
    assert written "renames" "setting the new name still warns for: ${toString (map (r: dotted r.old) newWarns)}" (newWarns == []);
      pkgs.writeText "features-renames-evaluate" "ok";
}
