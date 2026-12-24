# tailscale: the machine joins the tailnet, as a system service.
{
  features.nixos.tailscale = {
    description = "Tailscale, with the per-user tools.";
    modules = [./_nixos.nix];
    needs = ["services"];
  };
}
