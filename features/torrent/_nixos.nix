{
  config,
  lib,
  pkgs,
  ...
}: {
  config = {
    environment.systemPackages = with pkgs; [
      qbittorrent
      tor-browser
    ];
  };
}
