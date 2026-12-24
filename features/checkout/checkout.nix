# checkout: dots.checkout, where the mutable working copy of dots is. Imported by the
# features that write into it.
{
  features.home.checkout = {
    description = "Where the working copy of dots is (`dots.checkout`), for the features that read or write files in it.";
    modules = [./_home.nix];
  };
}
