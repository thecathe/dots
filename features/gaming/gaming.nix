# gaming: Steam and what goes with it. The kernel, PipeWire's latency and the GPU driver are the host's.
{inputs, ...}: {
  features.home.gaming = {
    description = "The Steam launcher entry, for a machine with the NixOS `gaming` feature.";
    modules = [./_home.nix];
  };

  features.nixos.gaming = {
    description = "Steam, gamemode, the Wine and Proton tools, Lutris and the nix-gaming cache.";
    modules = [
      inputs.nix-gaming.nixosModules.wine
      inputs.nix-gaming.nixosModules.platformOptimizations
      (import ./_nixos.nix {inherit inputs;})
    ];
    needs = ["services"];
  };
}
