# base: what every machine of this setup has. A bundle (see `needs`), with settings of its own.
{
  features.home.base = {
    description = "What every home of this setup has, on NixOS or not: the shell, Neovim, git, the Nix tools and the package list, home-manager managing itself, and the checkout's bin on PATH.";
    modules = [./_home.nix];
    needs = ["packages" "identity" "services" "nixd" "nix-your-shell" "terminfo" "git" "nvim" "shell" "navi"];
  };

  features.nixos.base = {
    description = "What every NixOS machine of this setup has: nix housekeeping, boot, the user account, networking, audio, printing and everyday tools.";
    modules = [./_nixos.nix];
    needs = ["identity" "services" "git" "zsh" "terminfo" "direnv" "nix-ld"];
  };
}
