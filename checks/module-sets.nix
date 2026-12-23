# The exported module sets, `homeModules.default` and `nixosModules.default`,
# imported into a plain configuration: a bare `homeManagerConfiguration` and a
# bare `nixosSystem`, none of the constructors in lib/hosts.nix, and no upstream
# module added by hand. The README says "a host imports dots.homeModules.default";
# this is what proves that sentence. Before the sets imported the upstream
# modules whose options they set (DankMaterialShell, its plugin registry,
# DankSearch, DankCalendar, stylix) it was true only through `mkNixos` and
# `mkHome`, and nothing noticed, because every host used them.
#
# Only derivation paths are computed (written to a file, nothing is built), so
# `nix flake check` stays cheap.
{inputs}: let
  system = "x86_64-linux";
  lib = inputs.nixpkgs.lib;
  dots = inputs.self;

  # No overlays: nothing here may depend on what a constructor adds to pkgs.
  pkgs = import inputs.nixpkgs {
    inherit system;
    config.allowUnfree = true;
  };

  base = {
    home.username = "consumer";
    home.homeDirectory = "/home/consumer";
    home.stateVersion = "25.11";
  };

  homeEval = modules:
    inputs.home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      modules = [base] ++ modules;
    };
  home = modules: (homeEval modules).config;
  homeDrv = modules: (homeEval modules).activationPackage.drvPath;

  nixos = modules:
    lib.nixosSystem {
      inherit system;
      modules =
        [
          {
            dots.user.name = "consumer";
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

  alone = home [dots.homeModules.default];
  withAreas = home [dots.homeModules.default dots.homeModules.shell dots.homeModules.vscode];
  nixosAlone = nixos [dots.nixosModules.default];
  nixosTwice = nixos [dots.nixosModules.default dots.nixosModules.default];

  # Named so that the failing assert says which one it was.
  written = name: text: assertion:
    lib.assertMsg assertion "module-sets-${name}: ${text}";

  # ---- the switches ------------------------------------------------------------
  # Every area of a set has a `dots.<area>.enable`. For each: what is true of a
  # configuration when the area is on and false when it is off. Cheap to read (no
  # derivation is evaluated), and each one is something a host would notice. Three
  # lists, so that a new switch has to be added to one of them:
  #  - the Areas: on by default, and turning one off removes what it adds;
  #  - the OffByDefault areas (personal, or reaching beyond the machine): off in a
  #    plain import, and turning one on adds what it adds;
  #  - the OptIn areas, off by default as well, which have checks of their own
  #    (servicesCli is on only where there is a dots.services entry: consumer-services).
  hasPackage = name: pkgsList: lib.any (p: lib.getName p == name) pkgsList;
  homeAreas = {
    dank = c: c.programs.dank-material-shell.enable;
    firefox = c: c.programs.firefox.enable;
    git = c: c.programs.git.enable;
    navi = c: c.programs.navi.enable;
    nvim = c: c.programs.neovim.enable;
    shell = c: c.programs.zsh.enable;
    zathura = c: c.programs.zathura.enable;
    nixYourShell = c: c.programs.nix-your-shell.enable;
    niri = c: c.wayland.windowManager.niri.enable;
    flameshot = c: c.systemd.user.services ? flameshot;
    opam = c: c.home.activation ? opamGlobalSwitch;
    # stylix is not imported into a plain configuration, so what the switch changes
    # there is the warning that the theme is skipped.
    stylix = c: lib.any (w: lib.hasInfix "stylix" w) c.warnings;
    terminfo = c: c.home.file ? ".terminfo";
    latex = c: hasPackage "tectonic-wrapped" c.home.packages;
    music = c: hasPackage "playerctl" c.home.packages;
    wallpaper = c: hasPackage "bing-wallpaper-pin" c.home.packages;
    packages = c: hasPackage "wget" c.home.packages;
  };
  homeOffByDefault = {
    obsidian = c: c.programs.obsidian.enable;
  };
  homeOptIn = ["vscode" "dictation" "globalprotect" "repos" "group" "rebuild" "servicesCli" "epi" "appvol"];

  nixosAreas = {
    direnv = c: c.programs.direnv.enable;
    firefox = c: c.programs.firefox.enable;
    # stylix adds fonts of its own, so look for one only dots' list has.
    fonts = c: lib.any (p: lib.hasInfix "mononoki" (toString p)) c.fonts.packages;
    git = c: c.programs.git.enable;
    nautilus = c: c.services.gvfs.enable;
    nixLd = c: c.programs.nix-ld.enable;
    niri = c: c.programs.niri.enable;
    stylix = c: c.stylix.enable;
    terminfo = c: lib.any (p: lib.hasInfix "-kitty-" (toString p) && lib.hasSuffix "-terminfo" (toString p)) c.environment.systemPackages;
    vscode = c: hasPackage "vscode" c.environment.systemPackages;
    zsh = c: c.programs.zsh.enable;
  };
  nixosOffByDefault = {
    media = c: hasPackage "strawberry" c.environment.systemPackages;
    tailscale = c: c.services.tailscale.enable;
  };
  nixosOptIn = ["docker" "gpuScreenRecorder" "immich" "meelo" "samba" "torrent" "waydroid"];

  # The names of the `dots.<x>.enable` options a configuration declares.
  switchNames = options: lib.attrNames (lib.filterAttrs (_: v: builtins.isAttrs v && (v.enable._type or "") == "option") options.dots);
  homeSwitches = switchNames (homeEval [dots.homeModules.default]).options;
  nixosSwitches = switchNames nixosAlone.options;

  off = areas: lib.genAttrs (lib.attrNames areas) (_: {enable = false;});
  failing = areas: configOf: lib.filter (a: !(areas.${a} (configOf a))) (lib.attrNames areas);
  failingOff = areas: configOf: lib.filter (a: areas.${a} (configOf a)) (lib.attrNames areas);
in {
  module-sets-home =
    assert written "home" "DankMaterialShell is not enabled by dots.homeModules.default" alone.programs.dank-material-shell.enable;
    assert written "home" "the DMS plugins dots installs are not there" (alone.programs.dank-material-shell.plugins ? dotsServices);
    # The set is keyed, so importing it again must change nothing at all.
    assert written "home" "importing the set twice changes the configuration" (homeDrv [dots.homeModules.default dots.homeModules.default] == homeDrv [dots.homeModules.default]);
    assert written "home" "importing the set together with the area modules fails or loses the VS Code option" (withAreas.dots.vscode.enable);
      pkgs.writeText "module-sets-home-evaluates" (builtins.unsafeDiscardStringContext (
        homeDrv [dots.homeModules.default]
        + homeDrv [dots.homeModules.default dots.homeModules.shell dots.homeModules.vscode]
      ));

  module-sets-nixos =
    assert written "nixos" "stylix is not enabled by dots.nixosModules.default" nixosAlone.config.stylix.enable;
    assert written "nixos" "importing the set twice changes the system" (nixosTwice.config.system.build.toplevel.drvPath == nixosAlone.config.system.build.toplevel.drvPath);
      pkgs.writeText "module-sets-nixos-evaluates" (builtins.unsafeDiscardStringContext (
        nixosAlone.config.system.build.toplevel.drvPath
      ));

  # dots.checkout is the one place that says where the working copy is: moving it
  # must move every module that reads or writes a file in it, and none may keep the
  # default location (or a bare $HOME/dots) written out by hand. Scripts are read
  # back from the store (a few bytes each), so what is checked is what would run.
  module-sets-checkout = let
    moved = home [
      dots.homeModules.default
      {
        dots.checkout = "/srv/dots";
      }
    ];
    stale = text: lib.hasInfix "/home/consumer/dots" text || lib.hasInfix "$HOME/dots" text || lib.hasInfix "%h/dots" text || lib.hasInfix "~/dots" text;
    script = drv: builtins.readFile (toString drv);
    execStart = svc: lib.head (lib.toList svc.Service.ExecStart);
    pkgScript = name: let
      p = lib.findFirst (p: lib.getName p == name) (throw "module-sets-checkout: no package ${name}") moved.home.packages;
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
      pkgs.writeText "module-sets-checkout-evaluates" "ok";

  # Every area has a working switch: it is on by default, turning it off removes what
  # the area adds, no other area notices, and a configuration with every switch off
  # still evaluates. And a switch nobody tested (or a test for a switch that is gone)
  # fails here, so the lists above cannot drift from the options.
  module-sets-gates = let
    sortNames = names: lib.sort lib.lessThan names;
    homeOff = a: home [dots.homeModules.default {dots.${a}.enable = false;}];
    nixosOff = a: (nixos [dots.nixosModules.default {dots.${a}.enable = false;}]).config;
    homeOn = a: home [dots.homeModules.default {dots.${a}.enable = true;}];
    nixosOn = a: (nixos [dots.nixosModules.default {dots.${a}.enable = true;}]).config;
    on = areas: lib.genAttrs (lib.attrNames areas) (_: {enable = true;});
    names = xs: toString xs;
    homeCovered = sortNames (lib.attrNames homeAreas ++ lib.attrNames homeOffByDefault ++ homeOptIn);
    nixosCovered = sortNames (lib.attrNames nixosAreas ++ lib.attrNames nixosOffByDefault ++ nixosOptIn);
  in
    assert written "gates" "the home switches are ${names homeSwitches}, the tests and opt-ins cover ${names homeCovered}" (homeSwitches == homeCovered);
    assert written "gates" "the NixOS switches are ${names nixosSwitches}, the tests and opt-ins cover ${names nixosCovered}" (nixosSwitches == nixosCovered);
    assert written "gates" "these home areas are not on by default: ${names (failing homeAreas (_: alone))}" (failing homeAreas (_: alone) == []);
    assert written "gates" "these NixOS areas are not on by default: ${names (failing nixosAreas (_: nixosAlone.config))}" (failing nixosAreas (_: nixosAlone.config) == []);
    assert written "gates" "these home areas are on by default, but are meant to be off: ${names (failingOff homeOffByDefault (_: alone))}" (failingOff homeOffByDefault (_: alone) == []);
    assert written "gates" "these NixOS areas are on by default, but are meant to be off: ${names (failingOff nixosOffByDefault (_: nixosAlone.config))}" (failingOff nixosOffByDefault (_: nixosAlone.config) == []);
    assert written "gates" "turning these home areas off changes nothing: ${names (failingOff homeAreas homeOff)}" (failingOff homeAreas homeOff == []);
    assert written "gates" "turning these NixOS areas off changes nothing: ${names (failingOff nixosAreas nixosOff)}" (failingOff nixosAreas nixosOff == []);
    assert written "gates" "turning these home areas on changes nothing: ${names (failing homeOffByDefault homeOn)}" (failing homeOffByDefault homeOn == []);
    assert written "gates" "turning these NixOS areas on changes nothing: ${names (failing nixosOffByDefault nixosOn)}" (failing nixosOffByDefault nixosOn == []);
      pkgs.writeText "module-sets-gates-evaluate" (builtins.unsafeDiscardStringContext (
        homeDrv [dots.homeModules.default {dots = off homeAreas;}]
        + homeDrv [dots.homeModules.default {dots = on homeOffByDefault;}]
        + (nixos [dots.nixosModules.default {dots = off nixosAreas;}]).config.system.build.toplevel.drvPath
        + (nixos [dots.nixosModules.default {dots = on nixosOffByDefault;}]).config.system.build.toplevel.drvPath
      ));

  # dots.rebuild, the opt-in `rebuild` aliases: off, they are absent; on, `rebuild`
  # snapshots the configured dots checkout before it builds (never inline, see the
  # module), overrides the named input with it and any localInputs, and both
  # aliases start in the hosts checkout. The tool `check` is built here too, so
  # shellcheck runs over it and the snapshot script on every `nix flake check`.
  module-sets-rebuild = let
    aliases =
      (home [
        dots.homeModules.default
        {
          dots.rebuild = {
            enable = true;
            flake = "/srv/my hosts";
            dots = "/srv/dots";
            input = "cathe-dots";
            switch = "home-manager";
            target = "consumer@box";
            localInputs.extra = "path:/srv/extra";
          };
        }
      ]).programs.zsh.shellAliases;
    rebuild = aliases.rebuild or "";
    pinned = aliases.rebuild-pinned or "";
  in
    assert written "rebuild" "the aliases exist with dots.rebuild off" (!(alone.programs.zsh.shellAliases ? rebuild));
    assert written "rebuild" "rebuild does not snapshot the configured checkout first: ${rebuild}" (lib.hasInfix "dots_ref=$(dots-snapshot /srv/dots) && " rebuild);
    assert written "rebuild" "rebuild does not override the named input and the local ones: ${rebuild}" (lib.hasInfix ''--override-input cathe-dots "$dots_ref"'' rebuild && lib.hasInfix "--override-input extra path:/srv/extra" rebuild);
    assert written "rebuild" "the aliases do not start in the hosts checkout: ${pinned}" (lib.hasInfix "cd '/srv/my hosts' && " rebuild && lib.hasInfix "cd '/srv/my hosts' && " pinned);
    assert written "rebuild" "rebuild-pinned overrides an input: ${pinned}" (!(lib.hasInfix "--override-input" pinned) && lib.hasInfix "home-manager switch --flake .#consumer@box)" pinned);
      pkgs.runCommand "module-sets-rebuild" {} ''
        test -x ${import ../tools/check/package.nix {inherit pkgs;}}/bin/check
        touch $out
      '';

  # dots.epi, the opt-in `epi` CLI: off, nothing of it is there; on, the package the
  # host supplied is installed and EPI_FOREST is set for shells and for the systemd
  # user session; on without a package or a forest, an assertion says so (dots does
  # not take epi as an input, so there is no default package to fall back on). With
  # the window's package too, it is installed with a launcher entry per mode, and a
  # niri rule floats the window and docks it to the side asked for; without it,
  # neither is there. The web window (dots.epi.web) is the same kind of thing, with
  # one key (Mod+E), an app-id of its own that its rule matches exactly (a test
  # build's is left alone), and the input method the host names in its command.
  module-sets-epi = let
    stub = pkgs.writeShellScriptBin "epi" "exit 0";
    on = extra: home [dots.homeModules.default {dots.epi.enable = true;} extra];
    full = on {
      dots.epi.package = stub;
      dots.epi.forest = "/srv/notes";
    };
    windowStub = pkgs.writeShellScriptBin "epi-window" "exit 0";
    windowed = side:
      on {
        dots.epi = {
          package = stub;
          forest = "/srv/notes";
          window.package = windowStub;
          window.side = side;
        };
      };
    right = windowed "right";
    left = windowed "left";
    rule = c: c.wayland.windowManager.niri.extraConfig;
    hasRule = c: lib.hasInfix "match app-id=r#\"^epi$\"#" (rule c);
    # The keys are in a binds file the niri config includes: its text, or null.
    keysOf = c: let
      m = builtins.match ".*include \"([^\"]*epi-binds\\.kdl)\".*" (rule c);
    in
      if m == null
      then null
      else builtins.readFile (builtins.head m);
    noKeys = on {
      dots.epi = {
        package = stub;
        forest = "/srv/notes";
        window.package = windowStub;
        window.keys.scratch = null;
        window.keys.tree = null;
      };
    };
    # The web window: a package of its own, set or not, over the same forest.
    webStub = pkgs.writeShellScriptBin "epi-window-web" "exit 0";
    webOn = mods:
      home ([
          dots.homeModules.default
          {
            dots.epi = {
              enable = true;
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
        dots.epi.web.width = 0.5;
      }
    ];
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
    # no key bound without its package, and the other window's keys only with theirs
    webKeyOnly = webOn [{dots.epi.web.key = "Mod+E";}];
    bothWindows = webOn [
      {
        dots.epi.window.package = windowStub;
        dots.epi.web.package = webStub;
      }
    ];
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
    spawns = mode: ''{ spawn "kitty" "--class" "epi" "-e" "epi-window" "${mode}" "--forest" "/srv/notes"; }'';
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
    alone' = extra: (lib.evalModules {modules = [../modules/home/epi stand-ins {dots.epi.enable = true;} extra];}).config;
    failed = c: map (a: a.message) (lib.filter (a: !a.assertion) c.assertions);
    mentions = word: c: lib.any (lib.hasInfix word) (failed c);
  in
    assert written "epi" "EPI_FOREST is set with dots.epi off" (!(alone.home.sessionVariables ? EPI_FOREST) && !(alone.systemd.user.sessionVariables ? EPI_FOREST));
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
    assert written "epi" "the window's rule or entries are there without its package" (!(hasRule full) && !(full.xdg.desktopEntries ? epi-scratch) && !(lib.elem windowStub full.home.packages));
    assert written "epi" "the window's package is not installed" (lib.elem windowStub right.home.packages);
    assert written "epi" "a mode has no launcher entry, or it does not start the window in kitty with app-id epi, on the forest" (right.xdg.desktopEntries.epi-scratch.exec or null == "kitty --class epi -e epi-window scratch --forest /srv/notes" && right.xdg.desktopEntries.epi-tree.exec or null == "kitty --class epi -e epi-window tree --forest /srv/notes");
    assert written "epi" "niri has no rule for the window, or it does not float it" (hasRule right && lib.hasInfix "open-floating true" (rule right));
    assert written "epi" "the window is not docked to the side asked for" (lib.hasInfix "relative-to=\"top-right\"" (rule right) && lib.hasInfix "relative-to=\"top-left\"" (rule left));
    assert written "epi" "Mod+N does not open scratch, or Mod+Shift+N tree, on the forest" (keysOf right != null && lib.hasInfix "Mod+N hotkey-overlay-title=\"epi: a note (scratch)\" ${spawns "scratch"}" (keysOf right) && lib.hasInfix "Mod+Shift+N hotkey-overlay-title=\"epi: a note (tree)\" ${spawns "tree"}" (keysOf right));
    assert written "epi" "with both keys null, niri still includes a binds file" (keysOf noKeys == null && hasRule noKeys);
    assert written "epi" "the keys are bound without the window's package" (keysOf full == null);
    assert written "epi" "the web window's rule, entry, key or package is there without its package" (!(web.xdg.desktopEntries ? epi-scratch) && !(full.xdg.desktopEntries ? epi-web) && webRegex full == null && keysOf full == null && !(lib.elem webStub full.home.packages) && keysOf webKeyOnly == null);
    assert written "epi" "the web window's package is not installed" (lib.elem webStub web.home.packages);
    assert written "epi" "the web window has no launcher entry, or it does not start it with the app-id the rule matches, on the forest: ${web.xdg.desktopEntries.epi-web.exec or "none"}" (web.xdg.desktopEntries.epi-web.exec or null == "epi-window-web --app-id dev.thecathe.epi --forest /srv/notes");
    assert written "epi" "the input method is not in the launcher entry's environment: ${webIm.xdg.desktopEntries.epi-web.exec or "none"}" (webIm.xdg.desktopEntries.epi-web.exec or null == "env GTK_IM_MODULE=ibus epi-window-web --app-id dev.thecathe.epi --forest /srv/notes");
    assert written "epi" "Mod+E does not open the web window on the forest, or the input method is not in its command" (keysOf web != null && lib.hasInfix "Mod+E hotkey-overlay-title=\"epi: a note (window)\" ${webSpawns ""}" (keysOf web) && keysOf webIm != null && lib.hasInfix "Mod+E hotkey-overlay-title=\"epi: a note (window)\" ${webSpawns ''"env" "GTK_IM_MODULE=ibus" ''}" (keysOf webIm));
    assert written "epi" "the web window's key is not the one asked for" (lib.hasInfix "Mod+Shift+E hotkey-overlay-title" (keysOf webKeyed) && !(lib.hasInfix "Mod+E " (keysOf webKeyed)));
    assert written "epi" "with the web key null, niri still includes a binds file, or the window lost its rule or entry" (keysOf webNoKey == null && webRegex webNoKey != null && web.xdg.desktopEntries ? epi-web);
    assert written "epi" "the web window's rule does not float it, or its width is not a third by default (and the width asked for otherwise)" (lib.hasInfix "open-floating true" (rule web) && lib.hasInfix "default-column-width { proportion 0.333300; }" (rule web) && lib.hasInfix "default-column-width { proportion 0.500000; }" (rule webLeft));
    assert written "epi" "the web window is not docked to the side asked for (it shares window.side with the nvim window)" (lib.hasInfix "relative-to=\"top-right\"" (rule web) && lib.hasInfix "relative-to=\"top-left\"" (rule webLeft));
    assert written "epi" "the web window's rule does not match its app-id exactly (anchored at both ends, the dot is a dot, and a test build's app-id is left alone): ${toString (webRegex web)}" (let r = webRegex web; in r != null && lib.hasPrefix "^" r && lib.hasSuffix "$" r && builtins.match r "dev.thecathe.epi" != null && builtins.match r "dev.thecathe.epi.test" == null && builtins.match r "devXthecatheXepi" == null && builtins.match r "xdev.thecathe.epi" == null);
    assert written "epi" "the web window alone binds the nvim window's keys or floats its app-id" (!(lib.hasInfix "Mod+N" (keysOf web)) && !(hasRule web) && !(web.xdg.desktopEntries ? epi-scratch));
    assert written "epi" "with both windows, a rule, an entry or a key of one is missing" (hasRule bothWindows && webRegex bothWindows != null && bothWindows.xdg.desktopEntries ? epi-scratch && bothWindows.xdg.desktopEntries ? epi-web && lib.hasInfix "Mod+N hotkey" (keysOf bothWindows) && lib.hasInfix "Mod+Shift+N hotkey" (keysOf bothWindows) && lib.hasInfix "Mod+E hotkey" (keysOf bothWindows));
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
      pkgs.writeText "module-sets-epi" "ok";

  # Profiles (modules/nixos/profiles): off by default, on when asked, and a host's
  # own plain assignment beats every value a profile sets, including the two it
  # sets above mkDefault (the sysctl and NIX_PATH, which nixpkgs defaults itself).
  module-sets-profiles = let
    based = (nixos [dots.nixosModules.default {dots.profile.base.enable = true;}]).config;
    overridden =
      (nixos [
        dots.nixosModules.default
        {
          dots.profile.base.enable = true;
          boot.loader.systemd-boot.configurationLimit = 5;
          boot.kernel.sysctl."fs.inotify.max_user_watches" = 4096;
          nix.nixPath = ["nixpkgs=/srv/nixpkgs"];
          networking.networkmanager.enable = false;
          environment.systemPackages = [pkgs.hello];
        }
      ]).config;
    user = c: c.users.users.consumer;
  in
    assert written "profiles" "base is on in a plain import" (!nixosAlone.config.networking.networkmanager.enable && !(hasPackage "xplr" nixosAlone.config.environment.systemPackages));
    assert written "profiles" "base does not turn on what it bundles" (based.networking.networkmanager.enable && based.services.pipewire.enable && hasPackage "xplr" based.environment.systemPackages);
    assert written "profiles" "base does not set up the dots user" ((user based).isNormalUser && lib.elem "wheel" (user based).extraGroups);
    assert written "profiles" "base's NIX_PATH is not the single pinned nixpkgs: ${toString based.nix.nixPath}" (lib.length based.nix.nixPath == 1 && lib.hasPrefix "nixpkgs=/nix/store/" (lib.head based.nix.nixPath));
    assert written "profiles" "base's inotify limit is not set" (based.boot.kernel.sysctl."fs.inotify.max_user_watches" == 1048576);
    assert written "profiles" "a host's own values do not beat base's" (
      overridden.boot.loader.systemd-boot.configurationLimit
      == 5
      && overridden.boot.kernel.sysctl."fs.inotify.max_user_watches" == 4096
      && overridden.nix.nixPath == ["nixpkgs=/srv/nixpkgs"]
      && !overridden.networking.networkmanager.enable
    );
    assert written "profiles" "a host's own package replaces base's list instead of adding to it" (hasPackage "hello" overridden.environment.systemPackages && hasPackage "xplr" overridden.environment.systemPackages);
      pkgs.writeText "module-sets-profiles" (builtins.unsafeDiscardStringContext based.system.build.toplevel.drvPath);

  # The gnome profile on NixOS, and the home profiles (modules/home/profiles): off in a
  # plain import, on when asked, and a host's own values beating theirs.
  module-sets-profiles-gnome-home = let
    gnomed = (nixos [dots.nixosModules.default {dots.profile.gnome.enable = true;}]).config;
    homeBased = home [dots.homeModules.default {dots.profile.base.enable = true;}];
    homeGnome = home [dots.homeModules.default {dots.profile.gnome.enable = true;}];
    homeMoved = home [
      dots.homeModules.default
      {
        dots.profile.base.enable = true;
        dots.checkout = "/srv/dots";
      }
    ];
    gamed = (nixos [dots.nixosModules.default {dots.profile.gaming.enable = true;}]).config;
    homeGaming = env:
      home [
        dots.homeModules.default
        {
          dots.profile.gaming = {
            enable = true;
            steamEnv = env;
          };
        }
      ];
    homeOffice = home [dots.homeModules.default {dots.profile.office.enable = true;}];
    homeOverridden = home [
      dots.homeModules.default
      {
        dots.profile.base.enable = true;
        dots.profile.gnome.enable = true;
        gtk.gtk3.extraConfig.gtk-theme-name = "Adwaita";
        fonts.fontconfig.enable = false;
        home.packages = [pkgs.hello];
      }
    ];
    # dconf values come back as GVariants; .value is the list itself.
    shellExtensions = c: (c.dconf.settings."org/gnome/shell".enabled-extensions or {value = [];}).value;
  in
    assert written "profiles-gnome-home" "gnome is on in a plain import" (!nixosAlone.config.services.desktopManager.gnome.enable);
    assert written "profiles-gnome-home" "gnome does not turn on GNOME and GDM" (gnomed.services.desktopManager.gnome.enable && gnomed.services.displayManager.gdm.enable);
    assert written "profiles-gnome-home" "gnome does not trim the core apps" (lib.any (p: lib.getName p == "geary") gnomed.environment.gnome.excludePackages);
    assert written "profiles-gnome-home" "a home profile is on in a plain import" (!alone.programs.home-manager.enable && !alone.fonts.fontconfig.enable && shellExtensions alone == [] && !alone.gtk.enable);
    assert written "profiles-gnome-home" "home base does not set its values" (homeBased.programs.home-manager.enable && homeBased.fonts.fontconfig.enable);
    assert written "profiles-gnome-home" "home gnome does not turn on its extensions" (lib.length (shellExtensions homeGnome) == 7 && hasPackage "gnome-shell-extension-vitals" homeGnome.home.packages);
    assert written "profiles-gnome-home" "home gnome does not set the dark GTK theme" (homeGnome.gtk.enable && homeGnome.gtk.gtk3.extraConfig.gtk-theme-name == "adw-gtk3-dark");
    assert written "profiles-gnome-home" "a host's own values do not beat the home profiles'" (homeOverridden.gtk.gtk3.extraConfig.gtk-theme-name == "Adwaita" && !homeOverridden.fonts.fontconfig.enable);
    assert written "profiles-gnome-home" "home base does not put the checkout's bin on PATH, or it does not follow dots.checkout" (homeBased.home.sessionPath == ["/home/consumer/dots/bin"] && homeMoved.home.sessionPath == ["/srv/dots/bin"] && alone.home.sessionPath == []);
    assert written "profiles-gnome-home" "gaming is on in a plain import" (!nixosAlone.config.programs.steam.enable && !(alone.xdg.desktopEntries ? steam));
    assert written "profiles-gnome-home" "gaming does not set up Steam, its tools and the server ports" (gamed.programs.steam.enable && gamed.programs.steam.platformOptimizations.enable && gamed.programs.gamemode.enable && hasPackage "mo2installer" gamed.environment.systemPackages && gamed.systemd.services ? steam-server-ports && lib.elem "https://nix-gaming.cachix.org" gamed.nix.settings.substituters);
    assert written "profiles-gnome-home" "the Steam entry does not run Steam plainly without steamEnv" ((homeGaming []).xdg.desktopEntries.steam.exec == "steam -pipewire %U");
    assert written "profiles-gnome-home" "the Steam entry does not put steamEnv in front of Steam, in order" ((homeGaming ["B=2" "A=1"]).xdg.desktopEntries.steam.exec == "env B=2 A=1 steam -pipewire %U");
    assert written "profiles-gnome-home" "office is on in a plain import, or does not add LibreOffice" (!(hasPackage "libreoffice" alone.home.packages) && hasPackage "libreoffice" homeOffice.home.packages);
    assert written "profiles-gnome-home" "a host's own package replaces home gnome's list instead of adding to it" (hasPackage "hello" homeOverridden.home.packages && hasPackage "adw-gtk3" homeOverridden.home.packages);
      pkgs.writeText "module-sets-profiles-gnome-home" (builtins.unsafeDiscardStringContext (gnomed.system.build.toplevel.drvPath + (homeDrv [dots.homeModules.default {dots.profile.gnome.enable = true;}])));

  # dots.loginSessions (modules/nixos/login-sessions.nix): nothing at all when empty,
  # and an entry hands the session to the module instead of `defaultSession`.
  module-sets-login-sessions = let
    withSession =
      (nixos [
        dots.nixosModules.default
        {
          services.displayManager.gdm.enable = true;
          users.users.consumer.isNormalUser = true;
          dots.loginSessions.consumer = "niri";
        }
      ]).config;
  in
    assert written "login-sessions" "the empty default changes the display manager" (nixosAlone.config.services.displayManager.defaultSession == "niri");
    assert written "login-sessions" "an entry leaves defaultSession set" (withSession.services.displayManager.defaultSession == null);
    assert written "login-sessions" "an entry does not set the session at the login screen's start" (lib.hasInfix "/bin/set-login-sessions" withSession.systemd.services.display-manager.preStart && lib.hasInfix "consumer=niri" withSession.systemd.services.display-manager.preStart);
      pkgs.writeText "module-sets-login-sessions" (builtins.unsafeDiscardStringContext withSession.system.build.toplevel.drvPath);

  # Options that moved into the `dots.*` namespace keep their old names for a release:
  # a host written before the move still works, and is told, in a build warning, what to
  # rename. Each old name is set to a harmless value and must land on the new one, and
  # must produce a warning that names both. Setting the new names produces none.
  module-sets-renames = let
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
    configOf = r: home [dots.homeModules.default (lib.setAttrByPath r.old r.value)];
    configNew = r: home [dots.homeModules.default (lib.setAttrByPath (newOf r.old) r.value)];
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
      pkgs.writeText "module-sets-renames-evaluate" "ok";
}
