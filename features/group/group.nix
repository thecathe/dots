# group: the `group` command over repositories that hold other repositories as
# submodules.
{
  features.home.group = {
    description = "The group CLI, over repositories that hold other repositories as submodules.";
    modules = [./_home];
  };
}
