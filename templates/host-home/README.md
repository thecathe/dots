# host-home template

A machine that doesn't run NixOS (e.g. Ubuntu with nix installed): standalone home-manager through
`dots.lib.mkHome`, with dots' shared home modules. For a NixOS machine, use the `host-nixos` template
instead. For a second user on someone else's machine who wants nothing of dots, use
`home-manager-user`.

## Setup

1. Install nix with flakes enabled, then scaffold the template into the repo (or directory) that holds
   your machines:

   ```sh
   mkdir NEW_HOST && cd NEW_HOST
   nix flake init -t github:thecathe/dots#host-home
   ```

2. Replace every `NEW_HOST` and `NEW_USER` (in `flake.nix` and `home.nix`) with the machine's hostname
   and your username. With flakes, nix only sees files git tracks, so `git add` them.

3. Put the dots checkout at `~/dots` (or link it there; that is where dots expects it unless you set
   `dots.checkout`), then apply:

   ```sh
   nix run home-manager/master -- switch --flake .#NEW_USER@NEW_HOST
   ```

   From then on `home-manager switch --flake .#NEW_USER@NEW_HOST` is enough.

Some things home-manager can't do outside NixOS, and they need doing by hand on the machine:

- Graphical programs built by nix can't find the distribution's GPU drivers. Wrap them with
  [nixGL](https://github.com/nix-community/nixGL) (dots has it as the `nixgl` input).
- A login-screen session (e.g. niri) needs a `.desktop` file in `/usr/share/wayland-sessions/`, which only
  root can write.
- Programs that check passwords through PAM (screen lockers) need the distribution's own build, since nix
  can't ship setuid helpers.
- Root's kitty terminfo entry (below): `sudo apt install kitty-terminfo` on Debian or Ubuntu.

## Formatting

`nix fmt` formats the `.nix` files with dots' formatter (alejandra, at the version dots pins), so they match dots
and every other machine built on it. The flake declares it as `formatter`: nothing to install.

## Logging in over ssh from kitty

For your own login nothing needs setting up, and no root or apt either: `home.nix` imports
`dots.homeModules.default`, which puts kitty's terminfo entry in `~/.terminfo`. Most distributions' terminfo
has no `xterm-kitty`, and without it `ssh NEW_HOST` from kitty garbles the shell's line editor (duplicated
characters beside suggestions, wrong colours). Keep that import.

Root's own home does not see `~/.terminfo`, so `sudo -i` on the machine still lacks the entry. Home-manager
cannot write anywhere root-owned, so this one is a step by hand: `sudo apt install kitty-terminfo` installs
it system-wide, for every user.
