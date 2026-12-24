{
  config,
  lib,
  options,
  pkgs,
  osConfig,
  ...
}: let
  cfg = config.dots.theme;
  p = cfg.palette;
  # The palette with the `#`, for the programs that write colours that way.
  c = lib.mapAttrs (_: v: "#${v}") (lib.removeAttrs p ["name" "author"]);
  inherit (cfg) fonts;
  roles = lib.attrValues (lib.removeAttrs fonts ["sizes"]);

  # A scheme's name in a file name: "Gruvbox dark, hard" -> "gruvbox-dark-hard".
  slug = lib.concatStringsSep "-" (lib.filter (s: s != "") (lib.splitString " " (lib.toLower (lib.replaceStrings [","] [""] p.name))));
  themeFile = template: pkgs.writeText "base16-${slug}.conf" (import template p);

  # Points to CSS pixels, rounded, as Firefox wants its sizes.
  px = pt: builtins.floor (pt * 4.0 / 3.0 + 0.5);

  firefoxProfile = config.dots.firefox.profile or null;

  # Under NixOS, the system's theme, above the files' defaults and below what is set here. A
  # condition on each value, never on the shape (see _lib.nix).
  fromSystem = v: lib.mkIf (system != null) (lib.mkOverride 900 v);
  system =
    if osConfig != null
    then osConfig.dots.theme or null
    else null;
in {
  imports = [./_options.nix];

  config = lib.mkMerge [
    {
      dots.theme = {
        polarity = fromSystem system.polarity;
        palette = fromSystem system.palette;
        fonts = (import ./_lib.nix lib).fontsAt fromSystem system.fonts;
      };
    }

    (lib.mkIf cfg.enable (lib.mkMerge [
      {
        # The fonts, installed and made fontconfig's defaults for the session (where fontconfig is
        # on: the base profile turns it on, this does not).
        home.packages = map (f: f.package) roles;
        fonts.fontconfig = {
          defaultFonts = {
            monospace = [fonts.monospace.name];
            sansSerif = [fonts.sansSerif.name];
            serif = [fonts.serif.name];
            emoji = [fonts.emoji.name];
          };
        };

        # Qt follows GNOME's settings and draws with Adwaita (the system side does the same, for
        # programs outside the session). Under NixOS only, as stylix did: elsewhere (the Ubuntu
        # work laptop) the system's own Qt setup is left alone, since home-manager's Qt plugins
        # need not match the system's Qt.
        qt = lib.mkIf (osConfig != null) {
          enable = true;
          platformTheme.name = "gnome";
          style.name =
            if cfg.polarity == "dark"
            then "adwaita-dark"
            else "adwaita";
        };

        # X programs (through Xwayland) take the terminal font and the sixteen colours from here.
        xresources.properties = {
          "*.faceName" = fonts.monospace.name;
          "*.faceSize" = toString fonts.sizes.terminal;
          "*.renderFont" = true;
          "*foreground" = c.base05;
          "*background" = c.base00;
          "*cursorColor" = c.base05;
          "*color0" = c.base00;
          "*color1" = c.base08;
          "*color2" = c.base0B;
          "*color3" = c.base0A;
          "*color4" = c.base0D;
          "*color5" = c.base0E;
          "*color6" = c.base0C;
          "*color7" = c.base05;
          "*color8" = c.base02;
          "*color9" = c.base08;
          "*color10" = c.base0B;
          "*color11" = c.base0A;
          "*color12" = c.base0D;
          "*color13" = c.base0E;
          "*color14" = c.base0C;
          "*color15" = c.base07;
          "*color16" = c.base09;
          "*color17" = c.base0F;
          "*color18" = c.base01;
          "*color19" = c.base02;
          "*color20" = c.base04;
          "*color21" = c.base06;
        };
      }

      # kitty and tmux: the colours as an included file (tinted-theming's templates), and kitty's
      # font. Only where the program is on (features/shell turns both on).
      (lib.mkIf config.programs.kitty.enable {
        programs.kitty.font = {
          inherit (fonts.monospace) package name;
          size = fonts.sizes.terminal;
        };
        programs.kitty.extraConfig = ''
          include ${themeFile ./_templates/kitty.nix}
        '';
      })
      (lib.mkIf config.programs.tmux.enable {
        programs.tmux.extraConfig = ''
          source-file ${themeFile ./_templates/tmux.nix}
        '';
      })

      # Neovim: mini.base16 with the palette, first in init.lua. features/nvim then loads
      # gruvbox.nvim's colorscheme over it, which redraws every group it knows; mini.base16 clears
      # `colors_name`, so gruvbox does not clear the rest first, and the groups only mini.base16
      # sets (some plugins') keep the palette's colours. This is what stylix wrote, kept as it was.
      (lib.mkIf config.programs.neovim.enable {
        programs.neovim.plugins = lib.mkBefore [
          {
            plugin = pkgs.vimPlugins.mini-nvim;
            type = "lua";
            config = lib.concatLines [
              ''
                require('mini.base16').setup({
                  palette = {
                    base00 = '${c.base00}', base01 = '${c.base01}', base02 = '${c.base02}', base03 = '${c.base03}',
                    base04 = '${c.base04}', base05 = '${c.base05}', base06 = '${c.base06}', base07 = '${c.base07}',
                    base08 = '${c.base08}', base09 = '${c.base09}', base0A = '${c.base0A}', base0B = '${c.base0B}',
                    base0C = '${c.base0C}', base0D = '${c.base0D}', base0E = '${c.base0E}', base0F = '${c.base0F}'
                  }
                })
              ''
              ""
            ];
          }
        ];
      })

      # Firefox's default fonts and its reader view's colours, in dots' own profile.
      (lib.mkIf (config.programs.firefox.enable && firefoxProfile != null) {
        programs.firefox.profiles.${firefoxProfile}.settings = {
          "font.name.monospace.x-western" = fonts.monospace.name;
          "font.name.sans-serif.x-western" = fonts.sansSerif.name;
          "font.name.serif.x-western" = fonts.serif.name;
          "font.size.monospace.x-western" = px fonts.sizes.terminal;
          "font.size.variable.x-western" = px fonts.sizes.applications;
          "reader.color_scheme" = "custom";
          "reader.custom_colors.background" = c.base00;
          "reader.custom_colors.foreground" = c.base05;
          "reader.custom_colors.selection-highlight" = c.base04;
          "reader.custom_colors.unvisited-links" = c.base0D;
          "reader.custom_colors.visited-links" = c.base0E;
        };
      })

      # DankCalendar's colours, as a custom theme file (its module exists only where the dcal
      # flake's home-manager module is imported, which dots.homeModules.default does).
      #
      # This writes ui-settings.json as a read-only file, as stylix did, so the app cannot keep its
      # own preferences there (features/dank/_home/calendar.nix left it unset for that reason).
      (lib.optionalAttrs (options.programs ? dank-calendar) (lib.mkIf config.programs.dank-calendar.enable {
        programs.dank-calendar.settings = {
          colorSource = "custom";
          customThemeFile = let
            theme = {
              name = p.name;
              primary = c.base0D;
              primaryText = c.base00;
              primaryContainer = c.base0C;
              secondary = c.base0E;
              surface = c.base01;
              surfaceText = c.base05;
              surfaceVariant = c.base02;
              surfaceVariantText = c.base04;
              surfaceTint = c.base0D;
              background = c.base00;
              backgroundText = c.base05;
              outline = c.base03;
              surfaceContainer = c.base01;
              surfaceContainerHigh = c.base02;
              surfaceContainerHighest = c.base03;
              error = c.base08;
              warning = c.base0A;
              info = c.base0C;
            };
          in
            pkgs.writeText "dank-calendar-theme.json" (builtins.toJSON {
              dark = theme;
              light = theme;
            });
        };
      }))
    ]))
  ];
}
