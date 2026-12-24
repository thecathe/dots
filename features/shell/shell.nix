# shell: zsh, starship and its layers, kitty, tmux, direnv, zoxide and mddog. The
# tracked alias and directory files stay in modules/home/shell/zsh/, read from the
# checkout (dots.checkout), where a second user's repository provides its own.
#
# The parts are plain files under _home/ (import-tree skips a path with a component
# starting `_`); the list is here because mddog takes the flake's inputs.
{inputs, ...}: {
  flake.modules.homeManager.shell = {lib, ...}: {
    # Explicit, since an inline module has no path to be told apart by: a
    # configuration that imports it twice (homeModules.default with
    # homeModules.shell) gets it once.
    key = "dots-shell-home";

    imports = [
      ./_home/zsh
      ./_home/direnv.nix
      ./_home/starship.nix
      ./_home/starship-layers
      ./_home/tmux.nix
      ./_home/kitty.nix
      ./_home/zoxide.nix
      (import ./_home/mddog {inherit inputs;})
    ];
    options.dots.shell.enable = lib.mkEnableOption "the shell setup (zsh, kitty, tmux, starship, zoxide, direnv, mddog)" // {default = true;};
  };
}
