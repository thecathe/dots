# rebuild: the `rebuild` and `rebuild-pinned` aliases, for a machine built from a
# hosts flake.
{
  features.home.rebuild = {
    description = "The `rebuild` and `rebuild-pinned` aliases, which switch this machine from its hosts flake. The host sets `dots.rebuild`.";
    modules = [./_home];
  };
}
