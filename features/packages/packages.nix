# packages: dots' general-purpose package list (dots.packages), and the defaults the
# home set gives other features' options.
{
  features.home.packages = {
    description = "dots' general-purpose package list.";
    modules = [./_home.nix];
    needs = ["identity" "services"];
  };
}
