# nix-ld: prebuilt Linux binaries run unmodified.
{
  features.nixos.nix-ld = {
    description = "nix-ld, so prebuilt Linux binaries run unmodified.";
    modules = [./_nixos.nix];
  };
}
