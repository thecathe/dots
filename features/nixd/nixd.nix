# nixd: dots.nixd, the flake and configuration nixd completes options from, read by
# the editors' Nix support.
{
  features.home.nixd = {
    description = "Where the Nix language server finds the flake whose options it completes (`dots.nixd`).";
    modules = [./_home.nix];
  };
}
