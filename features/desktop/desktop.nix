# desktop: the niri desktop, a bundle: only `needs`. Flameshot is left out, chosen by name.
{
  features.home.desktop = {
    description = "The niri desktop: DankMaterialShell, wallpaper, theme, Firefox and small applications.";
    needs = ["niri" "dank" "wallpaper" "theme" "firefox" "music" "zathura" "obsidian" "appvol"];
  };

  features.nixos.desktop = {
    description = "The system half of the niri desktop: the compositor, theme, fonts, Firefox, Nautilus and login sessions.";
    needs = ["niri" "dank" "theme" "fonts" "firefox" "nautilus" "login-sessions"];
  };
}
