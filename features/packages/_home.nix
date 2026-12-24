# dots.packages: dots' general-purpose package list, and the defaults the home set
# gives other areas' options. The list of areas the set imports is in
# features/flake/module-sets.nix.
{
  config,
  lib,
  pkgs,
  ...
}: {
  # options.myConfig.onto-nvimPlugin.enable = lib.mkEnableOption "onto nvim plugin";

  # Every area of this set has a `dots.<area>.enable` switch: turn one off to leave that
  # area out (a laptop without the desktop shell, say). Most are on by default. Off by
  # default are the areas that are personal or reach beyond the machine (obsidian)
  # and those that were always opt-in (vscode, dictation, globalprotect,
  # repos, group, rebuild, epi, appvol), each with its own `enable`, and
  # this set turns vscode on. flameshot is on by default. The `services` command is on
  # wherever there is a dots.services entry (dots.servicesCli.enable).
  options.dots.packages.enable = lib.mkEnableOption "dots' general-purpose package list (the tools in home.packages below)" // {default = true;};

  config = {
    dots.user.name = lib.mkDefault config.home.username;
    dots.vscode.enable = lib.mkDefault true;

    # dots.services CLIs (features/services/_shared.nix), then the rest.
    home.packages =
      config.dots.servicesPackages
      ++ lib.optionals config.dots.packages.enable (with pkgs; [
        ## essential
        wget
        fzf

        ## nix
        nix
        nixfmt
        nixd # nix language server (used by both neovim and vscode)
        alejandra # nix formatter, also invoked by nixd itself

        ## packages
        flatpak # # installer
        libappimage # # appimage

        ## git
        git
        gh
        gource # # timelapse

        ## terminal
        tmux # # multiplexer
        # abduco ## sessions, kitty?
        # dvtm ## tilling, kitty?

        ## audio tools
        ffmpeg
        obs-studio # # screen recording

        ## music
        rmpc # # kitty music-player?

        ## software
        audacity_3

        ## cloud storage
        onedrive

        ## misc
        satty # # screenshot tool
        ansi # # get ansi escape sequences
        rpi-imager # # rasberry-pi headless config
        pomodoro # # timer

        ## silly
        kittysay
        fastfetch
      ]);
  };
}
