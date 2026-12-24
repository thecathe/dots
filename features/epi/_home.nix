# dots.epi: the `epi` CLI, quick notes written as cards into a forester forest
# of their own (github.com/thecathe/epi). epi is a flake of its own and
# private, so dots does not take it as an input (dots is public, and its lock
# file would name an input that its consumers and its CI cannot fetch): the
# host that enables this supplies the package, from an input of its own.
# The forest's path is the host's too; epi holds no default, and neither does
# this module.
#
# The note window, epi-window-web, comes from the host the same way: a WebKitGTK
# window around epi's page (the launcher, the page and the epi they were built
# with are one package). epi owns it; dots owns the desktop's part of it: the
# niri rule that floats and docks it, a launcher entry, one key (Mod+E), and the
# input method its environment names. That last is the host's choice and not
# the window's: the window composes (a compose key, an IME) only when
# GTK_IM_MODULE is in its environment, and which module is right depends on the
# machine's session (ibus on the author's desktop), so the host says it.
#
# The web window can be resident (dots.epi.web.resident): closing it, with Esc or
# niri's close (Mod+Q), hides it, and the key shows it again in about 50 ms where
# a start takes about 380. What ends it for real is the quit key (Mod+Ctrl+Q), the
# services menu's "epi window" row (which also says whether it is running, and
# starts it with no window shown), or a signal. A host that does not set the
# option has the window as it was.
#
# epi's own settings (colours, font, the page's lines and words) are dots.epi.settings,
# written to ~/.config/epi/config.toml and checked by `epi config check` when
# built; the window's width is among them, though niri's rule is what reads it.
#
# The older nvim note window (epi-window, in kitty, on Mod+N and Mod+Shift+N) is
# retired (epi's roadmap M2.9, 2026-12-24): its options are removed, and a host
# that still sets one is told so by an assertion.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.dots.epi;
  toml = pkgs.formats.toml {};

  # epi's settings file, checked by the epi it is for: a mistake (a name that is not a setting, a colour that is not one)
  # stops the build with epi's own message, where the window would only name it in its header. It needs an epi with
  # `epi config` (2026-12-24, roadmap P3).
  settingsFile = let
    file = toml.generate "epi-config.toml" cfg.settings;
  in
    pkgs.runCommand "epi-config.toml" {nativeBuildInputs = [cfg.package];} ''
      epi config check ${file}
      cp ${file} $out
    '';

  # The web window's app-id, which the niri rule matches. It is passed to the
  # launcher explicitly, so that the rule and the window agree by construction
  # and not because both happen to default to the same name; epi's own test
  # builds use another (dev.thecathe.epi.test), which the anchored rule leaves
  # alone: a test window is tiled and never docks over the live one.
  webAppId = "dev.thecathe.epi";
  # The command as a list: `env VAR=...` first when the host names an input
  # method, so that the variable reaches the launcher from a niri key (spawn
  # starts it without a shell) and from a launcher entry alike. The forest is
  # passed on the command line, not left to EPI_FOREST: the launcher that starts
  # the window (DMS) may have been started before the variable was set, and then
  # never has it (seen on 2026-12-04, after a rebuild without a re-login).
  webCommand =
    lib.optionals (cfg.web.gtkImModule != null) ["env" "GTK_IM_MODULE=${cfg.web.gtkImModule}"]
    ++ ["epi-window-web" "--app-id" webAppId "--forest" cfg.forest]
    ++ lib.optional cfg.web.resident "--resident";
  quoted = lib.concatMapStringsSep " " (a: ''"${a}"'');
  webSpawn = quoted webCommand;
  webKey = cfg.web.package != null && cfg.web.key != null;
  # --quit and --status are the launcher's own and find the window by its app-id: no forest, no input method.
  webControl = verb: ["epi-window-web" "--app-id" webAppId verb];
  webQuit = cfg.web.package != null && cfg.web.resident && cfg.web.quitKey != null;
  # What the services menu runs, by the package's own path (the menu's PATH is not the desktop's). `up` is in
  # a scope of its own, as the repos menu does for what it starts: a program the menu starts is a child of
  # dms.service and dies with its restart. The launcher's --hidden returns once the one that stays is up.
  webExe = "${cfg.web.package}/bin/epi-window-web";
  webServiceUp =
    ["systemd-run" "--user" "--scope" "--collect" "--quiet"]
    ++ lib.optionals (cfg.web.gtkImModule != null) ["env" "GTK_IM_MODULE=${cfg.web.gtkImModule}"]
    ++ [webExe "--app-id" webAppId "--forest" cfg.forest "--resident" "--hidden"];

  # The keys, in a binds file of their own that niri's config includes: binds in
  # an included file are merged into the main `binds` block, where a second block
  # would be an error (as for dictation's). builtins.toFile, not pkgs.writeText:
  # the text names no store path.
  # The web window's key. Without its package there is nothing to start.
  webBind = lib.optionalString webKey ''
    ${"    "}${cfg.web.key} hotkey-overlay-title="epi: a note (window)" { spawn ${webSpawn}; }
  '';
  # The key that ends a resident window for real (Esc and Mod+Q only hide it).
  webQuitBind = lib.optionalString webQuit ''
    ${"    "}${cfg.web.quitKey} hotkey-overlay-title="epi: end the window (resident)" { spawn ${quoted (webControl "--quit")}; }
  '';
  anyKey = webKey || webQuit;
  bindsFile = builtins.toFile "epi-binds.kdl" ''
    // The epi note window (features/epi/_home.nix).
    binds {
    ${webBind}${webQuitBind}}
  '';
  retired = "The nvim note window is retired (epi's roadmap M2.9): epi no longer builds epi-window. The note window is dots.epi.web.";
in {
  imports = [
    (lib.mkRemovedOptionModule ["dots" "epi" "window" "package"] retired)
    (lib.mkRemovedOptionModule ["dots" "epi" "window" "keys" "scratch"] retired)
    (lib.mkRemovedOptionModule ["dots" "epi" "window" "keys" "tree"] retired)
    (lib.mkRenamedOptionModule ["dots" "epi" "web" "width"] ["dots" "epi" "settings" "window" "width"])
  ];

  options.dots.epi = {
    enable = lib.mkEnableOption "the epi CLI, quick notes written into a forester forest";

    package = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      example = lib.literalExpression "inputs.epi.packages.\${pkgs.stdenv.hostPlatform.system}.default";
      description = ''
        The epi package to install. There is no default, because dots does not
        take epi as an input: the host supplies it from an input of its own.
      '';
    };

    forest = lib.mkOption {
      type = lib.types.nullOr (lib.types.strMatching "/.+");
      default = null;
      example = lib.literalExpression ''"''${config.home.homeDirectory}/notes-forest"'';
      description = ''
        The absolute path of the forest epi writes into, made once with
        `epi init`. It is set as `EPI_FOREST` for login shells and for the
        systemd user session, so that a program the compositor starts outside
        any shell sees it too.
      '';
    };

    settings = lib.mkOption {
      type = lib.types.submodule {
        freeformType = toml.type;
        options.window.width = lib.mkOption {
          type = lib.types.float;
          default = 0.3333;
          description = ''
            The width of the note window as a proportion of the output's (a
            third by default). It is niri's, not epi's: dots writes niri's
            window rule from it, and epi only checks it.
          '';
        };
      };
      default = {};
      example = lib.literalExpression ''
        {
          scheme = "dark";
          colours.dark.accent = "#78b8a4";
          font = { family = "Iosevka, monospace"; size = 16; };
          footer.format = "{stack} {at}/{n}{new}";
          words.stack = "pile";
        }
      '';
      description = ''
        epi's settings, written to ~/.config/epi/config.toml: the colours,
        light and dark, the font, the footer's and the header's lines and the
        words the page uses (`epi config` lists every setting with its
        default; devlog epi/configuration.md). The file is checked with
        `epi config check` when it is built, so a mistake stops the rebuild
        with epi's message. The window reads it each time it is shown.
      '';
    };

    window.side = lib.mkOption {
      type = lib.types.enum ["left" "right"];
      default = "right";
      description = "The side of the screen niri docks the note window (dots.epi.web) to.";
    };

    web.package = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      example = lib.literalExpression "inputs.epi.packages.\${pkgs.stdenv.hostPlatform.system}.epi-window-web";
      description = ''
        The epi-window-web package, the web window (the launcher, epi's page
        and the epi they were built with, as one package), supplied by the host
        like `dots.epi.package`. When it is set, it is installed with a
        launcher entry ("epi note (window)"), niri floats the window (app-id
        `dev.thecathe.epi`) and docks it to `dots.epi.window.side`, and
        `dots.epi.web.key` opens it on `dots.epi.forest`. Linux only: the
        package is not built elsewhere.
      '';
    };

    web.key = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = "Mod+E";
      description = "The niri key that opens the web window; null for none. Needs `dots.epi.web.package`.";
    };

    web.resident = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Keep the web window resident. Closing it (Esc, or niri's close, Mod+Q)
        hides it instead of ending it, and `dots.epi.web.key` shows it again at
        once: about 50 ms against about 380 for a start (measured on niri,
        2026-12-21). The price is about 300 MB held for as long as it runs, so a
        laptop may prefer to leave it off. Esc and Mod+Q can no longer end it:
        `dots.epi.web.quitKey` does, and so does the services menu's "epi window"
        row (`dots.services.epi-window`), which says whether it is running and
        starts it with no window shown. A new build replaces the running one at
        the next key press, so a rebuild never leaves the old window answering.
      '';
    };

    web.quitKey = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = "Mod+Ctrl+Q";
      description = "The niri key that ends a resident web window for real; null for none. Bound only with `dots.epi.web.resident`.";
    };

    web.gtkImModule = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "ibus";
      description = ''
        The value of `GTK_IM_MODULE` in the web window's environment, or null
        to leave it as the session has it. The window composes (a compose key,
        an input method) only when this names the session's input method:
        under ibus, without it, the compose key reaches the page as a plain key
        and the keys after it as the characters themselves. It goes in the
        niri key's command and the launcher entry's, through `env`, so that it
        reaches the window however it is started. A choice of the machine, so
        the host sets it.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.package != null;
        message = "dots.epi.enable is set but dots.epi.package is not: dots does not take epi as an input, so the host must supply the package.";
      }
      {
        assertion = cfg.forest != null;
        message = "dots.epi.enable is set but dots.epi.forest is not: give the path of the forest epi writes into.";
      }
    ];

    home.packages = lib.optional (cfg.package != null) cfg.package ++ lib.optional (cfg.web.package != null) cfg.web.package;
    xdg.configFile."epi/config.toml" = lib.mkIf (cfg.package != null) {source = settingsFile;};
    home.sessionVariables = lib.optionalAttrs (cfg.forest != null) {EPI_FOREST = cfg.forest;};
    systemd.user.sessionVariables = lib.optionalAttrs (cfg.forest != null) {EPI_FOREST = cfg.forest;};

    # The services menu's row: whether the resident window is running, and a click to start it (hidden, so
    # that nothing opens) or to end it. Its `down` is the quit key's command.
    dots.services = lib.mkIf (cfg.web.package != null && cfg.web.resident) {
      epi-window = {
        label = "epi window";
        icon = "edit_note";
        up = webServiceUp;
        down = [webExe "--app-id" webAppId "--quit"];
        status = [webExe "--app-id" webAppId "--status"];
        # `down` waits for the page's moment and the server's end (the launcher gives it eight seconds), `up` for
        # the launcher that stays to come up (fifteen)
        switchTimeout = 20;
      };
    };

    xdg.desktopEntries = lib.optionalAttrs (cfg.web.package != null) {
      epi-web = {
        name = "epi note (window)";
        comment = "Type notes in a window: Enter keeps one and opens the next, Esc closes";
        exec = lib.concatStringsSep " " webCommand;
        terminal = false;
        categories = ["Utility"];
      };
    };

    # Floating, focused, a third of the width and nearly the full height, docked
    # to one side with the layout's margin. The rule matches the app-id
    # `dev.thecathe.epi`, anchored, so that nothing else is caught.
    wayland.windowManager.niri.extraConfig = lib.mkIf (cfg.web.package != null) ''
      ${lib.optionalString (cfg.web.package != null) ''
        window-rule {
            match app-id=r#"^${lib.replaceStrings ["."] ["\\."] webAppId}$"#
            open-floating true
            open-focused true
            default-column-width { proportion ${toString cfg.settings.window.width}; }
            default-window-height { proportion 0.94; }
            default-floating-position x=16 y=16 relative-to="top-${cfg.window.side}"
        }
      ''}
      ${lib.optionalString anyKey ''include "${bindsFile}"''}
    '';
  };
}
