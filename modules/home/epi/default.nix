# dots.epi: the `epi` CLI, quick notes written as cards into a forester forest
# of their own (github.com/thecathe/epi). epi is a flake of its own and
# private, so dots does not take it as an input (dots is public, and its lock
# file would name an input that its consumers and its CI cannot fetch): the
# host that enables this supplies the package, from an input of its own.
# The forest's path is the host's too; epi holds no default, and neither does
# this module.
#
# The note window, epi-window, comes from the host the same way. epi owns it
# (its nvim config, its tests); dots owns only what is the desktop's: the
# terminal it runs in, the niri rule that floats and docks it, and launcher
# entries and niri keys for its two modes (Mod+N scratch, Mod+Shift+N tree).
{
  config,
  lib,
  ...
}: let
  cfg = config.dots.epi;

  # The window's app-id: kitty's --class sets it on Wayland. The forest is
  # passed on the command line, not left to EPI_FOREST: the launcher that starts
  # the window (DMS) may have been started before the variable was set, and then
  # never has it (seen on 2026-12-04, after a rebuild without a re-login).
  appId = "epi";
  launch = mode: "kitty --class ${appId} -e epi-window ${mode} --forest ${cfg.forest}";
  # The keys, in a binds file of their own that niri's config includes: binds in
  # an included file are merged into the main `binds` block, where a second block
  # would be an error (as for dictation's). builtins.toFile, not pkgs.writeText:
  # the text names no store path, and the module stays free of pkgs.
  bind = mode: key:
    lib.optionalString (key != null) ''
      ${"    "}${key} hotkey-overlay-title="epi: a note (${mode})" { spawn "kitty" "--class" "${appId}" "-e" "epi-window" "${mode}" "--forest" "${cfg.forest}"; }
    '';
  bindsFile = builtins.toFile "epi-binds.kdl" ''
    // The epi note window (modules/home/epi).
    binds {
    ${bind "scratch" cfg.window.keys.scratch}${bind "tree" cfg.window.keys.tree}}
  '';
  entry = mode: what: {
    name = "epi note (${mode})";
    comment = what;
    exec = launch mode;
    terminal = false;
    categories = ["Utility"];
  };
in {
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

    window.package = lib.mkOption {
      type = lib.types.nullOr lib.types.package;
      default = null;
      example = lib.literalExpression "inputs.epi.packages.\${pkgs.stdenv.hostPlatform.system}.epi-window";
      description = ''
        The epi-window package, the note window, supplied by the host like
        `dots.epi.package`. When it is set, it is installed with a launcher
        entry for each of its two modes ("epi note (scratch)" and "epi note
        (tree)"), each running it in kitty with the app-id `epi`, and niri
        floats that window and docks it to `dots.epi.window.side`.
      '';
    };

    window.side = lib.mkOption {
      type = lib.types.enum ["left" "right"];
      default = "right";
      description = "The side of the screen niri docks the note window to.";
    };

    window.keys = {
      scratch = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = "Mod+N";
        description = "The niri key that opens the note window in scratch mode; null for none.";
      };
      tree = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = "Mod+Shift+N";
        description = "The niri key that opens the note window in tree mode; null for none.";
      };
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

    home.packages = lib.optional (cfg.package != null) cfg.package ++ lib.optional (cfg.window.package != null) cfg.window.package;
    home.sessionVariables = lib.optionalAttrs (cfg.forest != null) {EPI_FOREST = cfg.forest;};
    systemd.user.sessionVariables = lib.optionalAttrs (cfg.forest != null) {EPI_FOREST = cfg.forest;};

    xdg.desktopEntries = lib.mkIf (cfg.window.package != null) {
      epi-scratch = entry "scratch" "Type a note; C-s captures it as a card";
      epi-tree = entry "tree" "Write a new card as a forester tree; C-s saves it";
    };

    # Floating, focused, a third of the width and nearly the full height, docked
    # to one side with the layout's margin.
    wayland.windowManager.niri.extraConfig = lib.mkIf (cfg.window.package != null) ''
      window-rule {
          match app-id=r#"^${appId}$"#
          open-floating true
          open-focused true
          default-column-width { proportion 0.3; }
          default-window-height { proportion 0.94; }
          default-floating-position x=16 y=16 relative-to="top-${cfg.window.side}"
      }
      ${lib.optionalString (cfg.window.keys.scratch != null || cfg.window.keys.tree != null) ''include "${bindsFile}"''}
    '';
  };
}
