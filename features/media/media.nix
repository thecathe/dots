# media: the music player and the thumbnail generators. Immich and Meelo sit beside
# them as features of their own.
{
  features.nixos.media = {
    description = "The music player and the thumbnail generators.";
    modules = [./_nixos];
    needs = ["services"];
  };

  features.nixos.immich = {
    description = "Immich, self-hosted photo and video management.";
    modules = [./_nixos/immich];
    needs = ["services"];
  };

  features.nixos.meelo = {
    description = "Meelo, a self-hosted music server run in Docker, started by hand (`meelo up`).";
    modules = [./_nixos/meelo];
    needs = ["services" "docker"];
  };
}
