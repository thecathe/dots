{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.dots.theme;
  p = cfg.palette;
  fonts = lib.attrValues (lib.removeAttrs cfg.fonts ["sizes"]);

  # The login screen's theme: gnome-shell's own sass, compiled with the palette's colours in place
  # of its own. Themes are usually an extension, but extensions do not run on the login screen, so
  # the shell's built-in theme is replaced. The recipe, its two patches and the colour template
  # are stylix's (https://github.com/nix-community/stylix, modules/gnome, MIT).
  #
  # The source is the gnome-shell release stylix pinned (50.1), so the theme is the one the login
  # screen already had; ./_gnome-shell/shell_colors.patch is made for it. Moving to a newer release
  # means checking that the patch still applies and the screen still looks right.
  gnomeShellTheme = pkgs.stdenv.mkDerivation {
    name = "dots-theme-gnome-shell-theme";
    src = pkgs.fetchFromGitLab {
      domain = "gitlab.gnome.org";
      owner = "GNOME";
      repo = "gnome-shell";
      rev = "e0fdc4c13250e9a9b8ea9594c83925274f4a5dca"; # 50.1
      hash = "sha256-RJFlFW8GiMei6oqUGrMkGEvVqOH8U7Q8abc1yK4VKD8=";
    };
    patches = [./_gnome-shell/shell_colors.patch];
    postPatch = ''
      rm data/theme/gnome-shell-sass/{_colors.scss,_default-colors.scss,_palette.scss}
      cp ${pkgs.writeText "colors.scss" (import ./_gnome-shell/colors.scss.nix p)} data/theme/gnome-shell-sass/_colors.scss
    '';
    nativeBuildInputs = [pkgs.sass pkgs.glib.dev];
    buildPhase = ''
      sass data/theme/gnome-shell-light.scss >data/theme/gnome-shell-light.css
      cp data/theme/gnome-shell-{light,dark}.css
      glib-compile-resources --sourcedir=data/theme data/gnome-shell-theme.gresource.xml
    '';
    installPhase = ''
      mkdir -p $out/share/gnome-shell
      mv data/theme/gnome-shell-light.css $out/share/gnome-shell/gnome-shell.css
      mv data/gnome-shell-theme.gresource $out/share/gnome-shell/gnome-shell-theme.gresource
    '';
  };
in {
  imports = [./_options.nix];

  config = lib.mkIf cfg.enable (lib.mkMerge [
    {
      # The virtual console's sixteen colours (NixOS also passes them to the kernel as
      # vt.default_red/grn/blu, so they hold from the first line of the boot).
      console.colors = [
        p.base00
        p.base08
        p.base0B
        p.base0A
        p.base0D
        p.base0E
        p.base0C
        p.base05
        p.base03
        p.base08
        p.base0B
        p.base0A
        p.base0D
        p.base0E
        p.base0C
        p.base07
      ];

      # Qt applications follow GNOME's settings and draw with Adwaita: without this they were
      # unreadable (dark text on dark), which is why stylix was enabled in the first place.
      # The system-wide style stays light Adwaita whatever the polarity, as stylix left it: the
      # author recalls visual problems in Audacity with a dark one. (The session's own Qt
      # settings, in _home.nix, follow the polarity.)
      qt = {
        enable = true;
        platformTheme = "gnome";
        style = "adwaita";
      };

      fonts.packages = map (f: f.package) fonts;
      fonts.fontconfig.defaultFonts = {
        monospace = [cfg.fonts.monospace.name];
        sansSerif = [cfg.fonts.sansSerif.name];
        serif = [cfg.fonts.serif.name];
        emoji = [cfg.fonts.emoji.name];
      };
    }

    (lib.mkIf (config.services.desktopManager.gnome.enable || config.services.displayManager.gdm.enable) {
      # The login screen (and a GNOME session) in the palette. The second patch takes the
      # dark-mode switch out of the quick settings, as the theme has one mode only.
      nixpkgs.overlays = [
        (_: super: {
          gnome-shell = super.gnome-shell.overrideAttrs (old: {
            postFixup =
              (old.postFixup or "")
              + ''
                cp ${gnomeShellTheme}/share/gnome-shell/gnome-shell-theme.gresource \
                  $out/share/gnome-shell/gnome-shell-theme.gresource
              '';
            patches = (old.patches or []) ++ [./_gnome-shell/shell_remove_dark_mode.patch];
          });
        })
      ];
    })
  ]);
}
