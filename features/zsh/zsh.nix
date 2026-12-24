# zsh: zsh as the system shell, with dots' defaults (the user's zsh is the shell
# feature's).
{
  features.nixos.zsh = {
    description = "zsh as the system shell, with dots' defaults.";
    modules = [./_nixos.nix];
  };
}
