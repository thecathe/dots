# git: git, system-wide (NixOS) and the user's configuration (home-manager).
{
  features.home.git = {
    description = "The git configuration.";
    modules = [./_home.nix];
    needs = ["identity"];
  };

  features.nixos.git = {
    description = "git with LFS and dots' defaults.";
    modules = [./_nixos.nix];
    needs = ["identity"];
  };
}
