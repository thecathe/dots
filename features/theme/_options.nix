# `dots.theme`: the palette and the fonts, declared once for both sides, with the files beside
# this one as the defaults. Under NixOS, home-manager takes the system's values instead
# (_home.nix), so a host sets them in one place.
{
  lib,
  pkgs,
  ...
}: let
  inherit (import ./_lib.nix lib) fontsAt;

  font = role:
    lib.types.submodule {
      options = {
        name = lib.mkOption {
          type = lib.types.str;
          description = "The ${role} font's family name, as fontconfig knows it (`fc-list : family`).";
        };
        package = lib.mkOption {
          type = lib.types.package;
          description = "The package that provides the ${role} font.";
        };
      };
    };
in {
  options.dots.theme = {
    enable = lib.mkEnableOption "dots' theme: the palette and fonts applied to the console, Qt, the login screen, kitty, tmux, X resources, Firefox and DankCalendar" // {default = true;};

    polarity = lib.mkOption {
      type = lib.types.enum ["dark" "light"];
      default = "dark";
      description = "Whether the palette is dark or light: picks the Qt style's variant.";
    };

    palette = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = import ./_palette.nix;
      defaultText = lib.literalExpression "import features/theme/_palette.nix (base16 Gruvbox dark, hard)";
      description = ''
        The base16 palette: `base00` to `base0F` as hex without the `#`, and the `name` and
        `author` of the scheme. Setting it replaces the whole palette.
      '';
    };

    fonts = {
      monospace = lib.mkOption {
        type = font "monospace";
        description = "The monospace font: terminals, code, fontconfig's `monospace`.";
      };
      sansSerif = lib.mkOption {
        type = font "sans-serif";
        description = "The sans-serif font: fontconfig's `sans-serif`, Firefox's default.";
      };
      serif = lib.mkOption {
        type = font "serif";
        description = "The serif font: fontconfig's `serif`.";
      };
      emoji = lib.mkOption {
        type = font "emoji";
        description = "The emoji font: fontconfig's `emoji`.";
      };
      sizes = {
        applications = lib.mkOption {
          type = lib.types.ints.positive;
          description = "The size, in points, of windows' text.";
        };
        terminal = lib.mkOption {
          type = lib.types.ints.positive;
          description = "The size, in points, of terminals' text.";
        };
      };
    };
  };

  # The fonts' defaults are set as config, not as option defaults, so that one role can be
  # changed without restating the others.
  config.dots.theme.fonts = fontsAt lib.mkDefault (import ./_fonts.nix pkgs);
}
