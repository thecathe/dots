# gnome: a whole second desktop next to niri, for when the window manager does not start.
{
  features.home.gnome = {
    description = "GNOME Shell extensions and a dark GTK theme, for a machine with the NixOS `gnome` feature.";
    modules = [./_home.nix];
  };

  features.nixos.gnome = {
    description = "GNOME and GDM, the GNOME portals and its core apps less the ones this setup does not use.";
    modules = [./_nixos.nix];
  };
}
