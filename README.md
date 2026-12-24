# dots

## todo

- fix gnome wayland issues, e.g., steamlink fullscreen not capturing
- unpack templates into dots shells and templates that reuse them. allows for more modular project setups e.g., in the case a project uses multiple languages

### nvim

- update nvim to use nvf or nixvim
  - lazynvim with nix stuff? what are the benefits, cos it feels like it may just be compounding the issue of having lots of lua stuff inside of a nix.
- how to do vscode equivalent of `ctrl+shift+up/down` to columnwise select with cursor
- how to configure certain sessions (like vscode workspaces) to show certain hidden directories/files?
- markdown auto bullet-points
- picker files to only show project files rather than all. (e.,g \fr shows ALL recent files, which isn't that useful)
  - picker popup to filter out pdfs? only show them in explorer?
- auto-close empty buffer with any other buffers open
- still issue with closing buffer with explorer open making everything difficult.
  - similar (ish) issue with `snacks.terminal` popping in and out of insert mode.
- \gx not working in certain cases (e.g., on actual pdf md links. notably it correctly opens zanthura from `snacks.explorer`)
- buffer width is still fixed

## structure

- `./bin/` -> scripts
- `./features/` -> one directory per feature (git, shell, dank, vscode, ...), each holding its NixOS and home-manager
  modules together: `features/<name>/<name>.nix` is a flake-parts module, found by import-tree, that declares the feature
  (what it is, its modules, what it needs); the modules themselves, and anything else that is not a flake-parts module, sit
  beside it under a name starting `_`. `features/flake/` holds how features are declared and published (`features.nix`), the
  constructors, the tools, the checks and the templates
- `./lib/` -> `mkNixos` / `mkHome`, the host constructors (exported as `lib`), the unfree allow-list, and
  `options-doc.nix`, the options reference generator
- `./modules/home/` -> only the files edited in place through the checkout (`dots.checkout`): DMS's settings and the
  tracked zsh alias and directory files
- `./.github/` -> the Action that publishes the options reference (workflow and script)
- `./checks/` -> stand-ins for the flakes that consume dots, and the behaviour tests of the scripts (see "checks" below)
- `./tools/` -> `check`, run by the flakes that consume dots (`nix run github:thecathe/dots#check`), and `check-each`, which runs this repository's own checks (`nix run .#check-each`)
- `./templates/` -> project templates, `nix flake init -t`

## hosts

dots defines no machines. A machine is a small flake in its own repo that consumes dots: it calls
`dots.lib.mkNixos` (NixOS plus home-manager) or `dots.lib.mkHome` (standalone home-manager), imports
the features it wants, and adds only what is specific to it. dots exports
the constructors and the features, and hosts reuse dots' inputs, so there is a single set of version pins.
Per-host manual setup steps live with the host definitions, not here.

A machine has what it imports. Each feature is a module, `dots.features.home.<name>` or `dots.features.nixos.<name>`:

```nix
imports = with inputs.dots.features.home; [base desktop dev dictation];
```

Importing one brings the features it needs along, and there are no `enable` switches: a feature that is not imported is
not there, its options included. `base`, `desktop` and `dev` are bundles of what the author's machines share; the rest
(`dictation`, `flameshot`, `gaming`, `gnome`, `office`, `samba`, ...) is imported by name. A machine that wants less than a
bundle lists that bundle's features itself (they are its `needs`). The
[options reference](https://github.com/thecathe/dots/blob/options-reference/options-home.md) lists every feature with what
it adds. Mind Nix's scoping: a local name such as `base = ...` beats the one `with` brings in.

Each feature imports the upstream modules whose options it sets (DankMaterialShell and its plugin registry, DankSearch,
DankCalendar, nix-gaming), so it works in a plain home-manager or NixOS configuration without the constructors (the
`features-*` checks import each one alone to prove it). The colours and fonts (console, Qt, the login screen, kitty, tmux,
Firefox, ...) come from one palette and one font list, `dots.theme` (`features/theme`); under NixOS home-manager follows
the system's. `dots.checkout` (default `~/dots`) says where the mutable working copy lives, which the modules that write
into it (DMS settings, wallpaper favourites) read.

To add a feature, add its directory: `features/<name>/<name>.nix` sets `features.home.<name>` and/or
`features.nixos.<name>` with a `description`, its `modules`, and what it `needs`, and `checks/features.nix` gets a line
saying what importing it adds. A single value a feature sets for a whole machine (`base`, `gnome`, `gaming`) is a
`mkDefault`, so a host's own assignment wins; a list (packages, groups) adds to the host's instead. An option that only
tunes a feature (`dots.niri.closeView.enable`, `dots.shell.starship.layers.enable`, ...) stays an option.

On NixOS, `base` is nix housekeeping, systemd-boot, the dots user's account, NetworkManager, PipeWire, printing and everyday
tools; timezone, locale and keyboard stay with the host. `gnome` is a whole second desktop next to niri, a fallback for when
the window manager does not start. `gaming` is Steam with gamescope and Proton-GE, gamemode, the Wine and Proton tools,
Lutris and the nix-gaming cache, with Steam's server port open only while hosting; the kernel, PipeWire's latency and the GPU
driver are not in it. Its home half is Steam's launcher entry, whose `dots.profile.gaming.steamEnv` carries what one GPU
needs. A host with more than one output that imports `flameshot` also needs `dots.flameshot.wlrScreenshotPortal`.
`dots.loginSessions` (NixOS) says which session GDM starts for each account.

`homeModules.<name>` (flameshot, globalprotect, nvim, repos, shell, vscode) are old names kept for a flake that has not
moved yet (`features/flake/home-modules.nix`); do not use them in a new one.

To change dots without breaking a machine, test the change against every machine before merging. `check`
(`tools/check`) does it for any flake that consumes dots: run in that flake, `nix run github:thecathe/dots#check --
~/dots` evaluates each of its `nixosConfigurations` and `homeConfigurations` against a local dots checkout,
`--baseline` says which changed against the dots it has locked and `--diff` names the derivations that differ
(`--input NAME` if its dots input has another name; `--help` for the rest). A flake can re-export it as
`apps.x86_64-linux.check = dots.apps.x86_64-linux.check;`, as the author's hosts repo does. `dots.rebuild` gives
such a machine `rebuild` (build with the local dots checkout) and `rebuild-pinned` (build with the lock file); see
its options.

## options

Everything dots lets a host set is under `dots.*`, and every option has a description. The generated reference is
[options-home.md](https://github.com/thecathe/dots/blob/options-reference/options-home.md) (home-manager)
and [options-nixos.md](https://github.com/thecathe/dots/blob/options-reference/options-nixos.md) (NixOS): a
table of the features with what importing each one adds, then every option with its type, default, example and the file that declares it. The pages are not in this branch: a GitHub Action
(`.github/workflows/options-reference.yml`) builds them on every push to `main` and publishes them to the
`options-reference` branch, where GitHub renders them. To change one, change the option's `description` in its module.
`nix build .#options-reference` makes the same pages locally, plus `options-*.json` for tools. The `options-reference`
check (run it with `nix run .#check-each -- options-reference`) fails when an option has no description, and when a default
shows a value from the evaluation (the placeholder user, a store path) because it lacks a `defaultText`.

## checks

`nix run .#check-each` runs every check of the flake, one at a time, each in a Nix process of its own under a memory
ceiling (`systemd-run --user --scope`, 6 GiB, no swap; `--cap SIZE` changes it). It exists because `nix flake check` runs
all the checks inside a single process, whose memory is the sum of their evaluations: it outgrew 10 GiB and was killed by
the kernel. Run one at a time, the peak is that of the largest check (`features-epi`, about 4 GiB), and the whole
run takes about five minutes. The line for each check says `ok`, `FAIL` (with the tail of its log) or `KILLED`: killed at
the ceiling means the check was **not run**, which is neither a pass nor a failure of the code. The exit status is 0 when
everything passed, 1 when something failed, 3 when nothing failed but something was killed, and 2 for a setup problem.
`nix run .#check-each -- --list` names the checks; name some to run only those, `--skip` leaves one out, `--no-outputs`
skips the evaluation of the flake's other outputs that follows the checks. It refuses to run without systemd's memory
ceiling unless `--no-cap` says so. `check-each --help` has the rest. `nix flake check` still works where there is
memory for it (and checks the shape of every output itself, which `check-each` only samples).

A machine with less memory than the ceiling cannot run the checks that need it: on a laptop, pass a smaller `--cap` and
read a `KILLED` line as "not run here".

## formatting

Nix files are formatted with alejandra, declared as the flake's `formatter`: run `nix fmt` (or
`nix fmt <files>`). The `formatting` check fails if any `.nix` file is not formatted. The one-off commit that
formatted the whole repo is listed in `.git-blame-ignore-revs`; to have local `git blame` skip it, run
`git config blame.ignoreRevsFile .git-blame-ignore-revs`.

A flake that holds Nix files should declare one too, or `nix fmt` has nothing to run there (hosts and webserver did not,
until 2026-12-08). The Nix-configuration templates (`host-nixos`, `host-home`, `home-manager-user`) do, and the
`template-formatters` check keeps it so. The language templates do not: they are devShells whose project files are not
Nix, and what formats such a project is the language's own tool.
