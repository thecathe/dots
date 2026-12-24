{
  config,
  lib,
  pkgs,
  ...
}: {
  config = {
    virtualisation.docker = {
      enable = true;
    };
    users.users.${config.dots.user.name}.extraGroups = ["docker"];
    # compose2nix
    environment.systemPackages = with pkgs; [
      compose2nix
      docker-compose
      lazydocker
    ];
  };
}
