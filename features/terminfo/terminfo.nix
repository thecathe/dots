# terminfo: kitty's terminfo where ssh and sudo need it, for the user (home-manager)
# and for root (NixOS).
{
  features.home.terminfo = {
    description = "kitty's terminfo entry in ~/.terminfo.";
    modules = [./_home.nix];
  };

  features.nixos.terminfo = {
    description = "kitty's terminfo for every user, root included.";
    modules = [./_nixos.nix];
  };
}
