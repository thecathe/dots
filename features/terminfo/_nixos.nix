# Kitty's terminfo entry for every user of the machine, root included, so an
# ssh login from kitty (or `sudo -i` on the machine) finds the terminal it is
# talking to. The per-user copy in ~/.terminfo (features/terminfo/_home.nix) cannot
# reach root's own home; this lands in /run/current-system/sw/share/terminfo,
# which NixOS puts on everyone's TERMINFO_DIRS.
{
  config,
  lib,
  pkgs,
  ...
}: {
  options.dots.terminfo.enable = lib.mkEnableOption "kitty's terminfo for every user, root included" // {default = true;};

  config = lib.mkIf config.dots.terminfo.enable {
    environment.systemPackages = [pkgs.kitty.terminfo];
  };
}
