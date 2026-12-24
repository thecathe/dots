# theme: one palette and one set of fonts (dots.theme), applied by dots itself: the console, Qt,
# the system's fonts and the login screen (NixOS); fontconfig, Qt, X resources, kitty, tmux,
# Firefox and DankCalendar (home-manager). It replaces stylix, which did the same with a module of
# its own for every program it knew (the author's decision, 2026-12-24; devlog
# dots/stylix-removal.md).
#
# The defaults are plain files: the palette in _palette.nix, the fonts in _fonts.nix, and the
# prompt's own palette in _starship-palette.nix (which the shell feature reads). The generated
# theme files come from _templates/ and _gnome-shell/.
{
  features.home.theme = {
    description = "One palette and font list, applied to Qt, kitty, tmux, X resources, Firefox and DankCalendar.";
    modules = [./_home.nix];
  };

  features.nixos.theme = {
    description = "One palette and font list, applied to the console, Qt and the login screen.";
    modules = [./_nixos.nix];
  };
}
