# The fonts every themed program uses: one family for each fontconfig role, and the sizes (in
# points). Only the default: a host changes it with `dots.theme.fonts`.
#
# These are also installed (home.packages, and fonts.packages on NixOS), so naming a font here is
# enough to use it. features/fonts installs a wider set besides.
pkgs: {
  monospace = {
    name = "JetBrainsMono Nerd Font Mono";
    package = pkgs.nerd-fonts.jetbrains-mono;
  };
  sansSerif = {
    name = "UbuntuSans Nerd Font";
    package = pkgs.nerd-fonts.ubuntu-sans;
  };
  serif = {
    name = "Ubuntu Nerd Font";
    package = pkgs.nerd-fonts.ubuntu;
  };
  emoji = {
    name = "Noto Color Emoji";
    package = pkgs.noto-fonts-color-emoji;
  };
  sizes = {
    # Windows' text (Firefox's page text, Qt).
    applications = 12;
    # Terminals and anything set in the monospace font.
    terminal = 12;
  };
}
