# nix-your-shell: zsh stays the shell inside nix-shell and nix develop.
{
  features.home.nix-your-shell = {
    description = "nix-your-shell, which keeps zsh inside nix-shell and nix develop.";
    modules = [./_home.nix];
  };
}
