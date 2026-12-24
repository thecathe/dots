# firefox: Firefox, its policies (NixOS) and its profiles (home-manager).
{
  features.home.firefox = {
    description = "Firefox policies and profiles.";
    modules = [./_home];
  };

  features.nixos.firefox = {
    description = "Firefox with dots' policies.";
    modules = [./_nixos.nix];
  };
}
