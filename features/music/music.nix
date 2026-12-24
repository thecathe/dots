# music: music playback support (playerctl).
{
  features.home.music = {
    description = "Music playback support (playerctl).";
    modules = [./_home.nix];
  };
}
