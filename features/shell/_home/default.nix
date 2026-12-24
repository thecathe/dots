{lib, ...}: {
  imports = [
    ./zsh
    ./direnv.nix
    ./starship.nix
    ./starship-layers
    ./tmux.nix
    ./kitty.nix
    ./zoxide.nix
    ./mddog
  ];
  options.dots.shell.enable = lib.mkEnableOption "the shell setup (zsh, kitty, tmux, starship, zoxide, direnv, mddog)" // {default = true;};
}
