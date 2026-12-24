# epi: the `epi` command, quick notes into a forester forest; the host supplies the
# package.
{
  features.home.epi = {
    description = "The epi CLI, quick notes written into a forester forest. The host sets `dots.epi.package` and `dots.epi.forest`.";
    modules = [./_home.nix];
    needs = ["services"];
  };
}
