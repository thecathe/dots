# torrent: qBittorrent and Tor Browser.
{
  features.nixos.torrent = {
    description = "qBittorrent and Tor Browser.";
    modules = [./_nixos.nix];
  };
}
