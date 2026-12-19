# dots options: home-manager

The `dots.*` options of `dots.homeModules.default`, the home-manager module set. The single-area modules (`homeModules.shell`, `vscode`, `nvim`, `flameshot`, `globalprotect`, `repos`) declare a subset of them.

Generated from the modules' option declarations by a GitHub Action on every push to `main`
(`nix build github:thecathe/dots#options-reference` makes the same pages): to change anything
here, change the option's `description` (or its type, default or example) in the module named
under "Declared by". The NixOS side is in [options-nixos.md](options-nixos.md).

**Switches.** Every area has a `dots.<area>.enable`. "With the set" is what
`homeModules.default` itself leaves each one at, so an area is left out with
`dots.<area>.enable = false;` and no `mkForce`.

| Switch | With the set | What it adds |
| --- | --- | --- |
| [`dots.dank.enable`](#dotsdankenable) | on | Whether to enable DankMaterialShell with its menus and settings handling. |
| [`dots.dictation.enable`](#dotsdictationenable) | off | Whether to enable offline voice dictation (voxtype with a Parakeet model). |
| [`dots.epi.enable`](#dotsepienable) | off | Whether to enable the epi CLI, quick notes written into a forester forest. |
| [`dots.firefox.enable`](#dotsfirefoxenable) | on | Whether to enable Firefox policies and profiles. |
| [`dots.flameshot.enable`](#dotsflameshotenable) | on | Whether to enable Flameshot, the screenshot tool on Print (select, draw on it, pin it). |
| [`dots.git.enable`](#dotsgitenable) | on | Whether to enable the git configuration. |
| [`dots.globalprotect.enable`](#dotsglobalprotectenable) | off | Whether to enable the globalprotect command (GlobalProtect VPN through gpclient). |
| [`dots.group.enable`](#dotsgroupenable) | off | Whether to enable the group CLI, over repositories that hold other repositories as submodules. |
| [`dots.latex.enable`](#dotslatexenable) | on | Whether to enable the LaTeX tools (tectonic and a small texlive). |
| [`dots.music.enable`](#dotsmusicenable) | on | Whether to enable music playback support (playerctl). |
| [`dots.navi.enable`](#dotsnavienable) | on | Whether to enable navi and its cheat sheets. |
| [`dots.niri.enable`](#dotsnirienable) | on | Whether to enable the niri window manager configuration. |
| [`dots.nixYourShell.enable`](#dotsnixyourshellenable) | on | Whether to enable nix-your-shell, which keeps zsh inside nix-shell and nix develop. |
| [`dots.nvim.enable`](#dotsnvimenable) | on | Whether to enable Neovim and its language setups. |
| [`dots.obsidian.enable`](#dotsobsidianenable) | off | Whether to enable Obsidian. |
| [`dots.opam.enable`](#dotsopamenable) | on | Whether to enable the opam global switch and the OCaml build tools. |
| [`dots.packages.enable`](#dotspackagesenable) | on | Whether to enable dots' general-purpose package list (the tools in home.packages below). |
| [`dots.rebuild.enable`](#dotsrebuildenable) | off | Whether to enable the `rebuild` and `rebuild-pinned` aliases, which switch this machine from its hosts flake. |
| [`dots.repos.enable`](#dotsreposenable) | off | Whether to enable the repos CLI and, with DMS, the repositories bar menu. |
| [`dots.servicesCli.enable`](#dotsservicesclienable) | off | Install the `services` command. |
| [`dots.shell.enable`](#dotsshellenable) | on | Whether to enable the shell setup (zsh, kitty, tmux, starship, zoxide, direnv, mddog). |
| [`dots.stylix.enable`](#dotsstylixenable) | on | Whether to enable stylix theming (colours, fonts and the per-application targets). |
| [`dots.terminfo.enable`](#dotsterminfoenable) | on | Whether to enable kitty's terminfo entry in ~/.terminfo. |
| [`dots.vscode.enable`](#dotsvscodeenable) | on | Whether to enable VS Code with dots' settings, keybindings and profiles. |
| [`dots.wallpaper.enable`](#dotswallpaperenable) | on | Whether to enable the Bing wallpaper tools. |
| [`dots.zathura.enable`](#dotszathuraenable) | on | Whether to enable the zathura PDF reader. |

**Every option**, in alphabetical order:

## dots\.packages\.enable



Whether to enable dots’ general-purpose package list (the tools in home\.packages below)\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/default.nix)



## dots\.checkout

The absolute path of the mutable working copy of dots on this machine\. It must be a
real checkout of the repository, not a path in the Nix store\.



*Type:*
absolute path not in the Nix store



*Default:*

```nix
"${config.home.homeDirectory}/dots"
```



*Example:*

```nix
"/home/alice/src/dots"
```

*Declared by:*
 - [modules/home/checkout\.nix](https://github.com/thecathe/dots/blob/main/modules/home/checkout.nix)



## dots\.dank\.enable



Whether to enable DankMaterialShell with its menus and settings handling\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/dank/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dank/default.nix)



## dots\.dank\.curatedMenu\.entries



Entries of the curated menu (a DMS daemon plugin, opened with
` dms ipc call curatedMenu toggle `, bound to Mod+A in niri)\. Each entry
has exactly one of ` command `, ` entries ` (a static submenu) or
` generator ` (a submenu built when it opens)\. The defaults below are a
normal definition, not the option default, so any other definition
appends to them (` lib.mkAfter `/` lib.mkBefore ` to place it) and
` lib.mkForce ` replaces them\. See plugins/curatedMenu/README\.md\.



*Type:*
list of (submodule)

*Declared by:*
 - [modules/home/dank/curated-menu\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dank/curated-menu.nix)



## dots\.dank\.curatedMenu\.entries\.\*\.command



argv to run (no shell; wrap in ` sh -c ` if one is needed)\.



*Type:*
null or (list of string)



*Default:*

```nix
null
```

*Declared by:*
 - [modules/home/dank/curated-menu\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dank/curated-menu.nix)



## dots\.dank\.curatedMenu\.entries\.\*\.entries



Static submenu\.



*Type:*
list of (submodule)



*Default:*

```nix
[ ]
```

*Declared by:*
 - [modules/home/dank/curated-menu\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dank/curated-menu.nix)



## dots\.dank\.curatedMenu\.entries\.\*\.entries\.\*\.command



argv to run (no shell; wrap in ` sh -c ` if one is needed)\.



*Type:*
null or (list of string)



*Default:*

```nix
null
```

*Declared by:*
 - [modules/home/dank/curated-menu\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dank/curated-menu.nix)



## dots\.dank\.curatedMenu\.entries\.\*\.entries\.\*\.icon



Material Symbols icon name\.



*Type:*
string



*Default:*

```nix
"chevron_right"
```

*Declared by:*
 - [modules/home/dank/curated-menu\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dank/curated-menu.nix)



## dots\.dank\.curatedMenu\.entries\.\*\.entries\.\*\.key



Single character that picks this entry\. j and k are taken by navigation\.



*Type:*
string

*Declared by:*
 - [modules/home/dank/curated-menu\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dank/curated-menu.nix)



## dots\.dank\.curatedMenu\.entries\.\*\.entries\.\*\.label



Text shown for this entry in the menu\.



*Type:*
string

*Declared by:*
 - [modules/home/dank/curated-menu\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dank/curated-menu.nix)



## dots\.dank\.curatedMenu\.entries\.\*\.generator



argv run each time the submenu opens; it prints a JSON array of
entries ({key, label, icon, command}) on stdout\.



*Type:*
null or (list of string)



*Default:*

```nix
null
```

*Declared by:*
 - [modules/home/dank/curated-menu\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dank/curated-menu.nix)



## dots\.dank\.curatedMenu\.entries\.\*\.icon



Material Symbols icon name\.



*Type:*
string



*Default:*

```nix
"chevron_right"
```

*Declared by:*
 - [modules/home/dank/curated-menu\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dank/curated-menu.nix)



## dots\.dank\.curatedMenu\.entries\.\*\.key



Single character that picks this entry\. j and k are taken by navigation\.



*Type:*
string

*Declared by:*
 - [modules/home/dank/curated-menu\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dank/curated-menu.nix)



## dots\.dank\.curatedMenu\.entries\.\*\.label



Text shown for this entry in the menu\.



*Type:*
string

*Declared by:*
 - [modules/home/dank/curated-menu\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dank/curated-menu.nix)



## dots\.dank\.settingsOverlay



Host-specific values seeded into settings\.json on every activation\.
customThemeFile is always overwritten (a purely computed Nix store
path, nothing of the user’s to preserve)\. Everything else - showDock
(a dots\.dank\.settingsState key, declared by dock-toggle\.nix), every key
named in dots\.dank\.settingsOverlayKeys (whole values, e\.g\.
controlCenterWidgets), desktopWidgetInstances
position/displayPreferences data (keyed by widget id), and barConfigs
screenPreferences (keyed by bar id, e\.g\. \[{id: “default”,
screenPreferences: \[{name, model}]}, {id: “\<other bar id>”,
screenPreferences: \[…]}] - only the targeted-screens fragment, not a
full bar definition, since the rest of a bar’s config is genuinely
shared and tracked normally) - is seeded only where settings\.json
doesn’t already carry a real value (still at its canonical default,
or missing for that output), so a live DMS GUI change always wins
over this overlay\.
A key that none of those handle is a build error (see the assertions
below), rather than being silently ignored\.
activeDisplayProfile/desktopWidgetGridSettings used to be seeded here
too, but a DMS update moved them into session\.json, which is
gitignored/host-local and never reset by a checkout - so DMS’s own
normal use keeps them correct per host with no seeding needed; don’t
add them back here\.
The same update moved the desktop widget POSITIONS into session\.json,
and DMS reads them only from there; the positions seeded into
settings\.json are only for DMS’s migration of an old settings file\. So
the recorded positions also reach the session file, by the
dank-widget-positions command: a rebuild fills in the (widget, screen)
pairs the session has none for (which, since DMS stores a default the
first time it shows a widget on a screen, means a host that has not
shown it yet), and ` dank-widget-positions apply ` sets them all to the
record on request, restarting DMS around the write because DMS reads
the session only when it starts\. displayPreferences are still read from
settings\.json\.
None of this data is ever tracked by git in the first place - see
\.gitattributes and dankSettingsCleanFilter above, which strip it back
to canonical defaults on every git add/diff/status/commit\. This overlay
(applied by dankSettingsOverlayScript) exists purely to repopulate real
per-host values into the live file - both at rebuild time
(home\.activation\.dankMaterialShellSettingsOverlay) and reactively,
within moments of settings\.json’s content changing for any reason (the
dank-settings-repair systemd path unit), since a git checkout/pull can
reset it to canonical defaults at any time and there’s no way to stop
that at the git-filter level - see dankSettingsOverlayScript’s comment
above for why\. Keeps per-host facts from leaking into the shared file
the same way the hosts repo’s nixos/modules/home/monitor\.nix does for niri’s own
output config\. See \<host>/modules/home/dank-monitor\.json in the hosts repo\.



*Type:*
attribute set of anything



*Default:*

```nix
{ }
```

*Declared by:*
 - [modules/home/dank/dms\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dank/dms.nix)



## dots\.dank\.settingsOverlayKeys



Top-level settings\.json keys whose whole value belongs to the host, not
to the shared file\. Adding a key here is all it takes to make it
host-specific: the clean filter deletes it on the way into git (so the
shared file never carries it), and the overlay seeds the host’s value
from dots\.dank\.settingsOverlay\.\<key> when the live file has none\. Absent is
the canonical default because DMS omits a key from the file while it is
at its own default\. Like everything in the overlay, a live DMS GUI change
wins: the key stays as DMS wrote it until the host’s own copy in
dots\.dank\.settingsOverlay is updated by hand\. (So resetting the key to DMS’s
default in the GUI removes it, and the host’s value comes back\.)

Only for keys that are replaced as a whole\. Keys merged per entry
(desktopWidgetInstances, barConfigs) and state keys (dots\.dank\.settingsState)
have their own handling\. A definition here is a normal one, so a host
appends with a plain assignment; dms\.nix sets the base list\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[
  "controlCenterWidgets"
]
```

*Declared by:*
 - [modules/home/dank/dms\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dank/dms.nix)



## dots\.dank\.settingsState



settings\.json keys that are state rather than config, each with the
canonical default it is reset to on the way into git (see
dankSettingsCleanFilter) and that a host’s real value is seeded over
when the live file is still at it (see dankSettingsOverlayScript)\. A
fact about DMS’s own schema, not a per-host fact: declared by the module
that owns the key (dock-toggle\.nix declares showDock), where the host’s
value, if any, then goes in dots\.dank\.settingsOverlay\.



*Type:*
attribute set of anything



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  showDock = true;
}
```

*Declared by:*
 - [modules/home/dank/dms\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dank/dms.nix)



## dots\.dictation\.enable



Whether to enable offline voice dictation (voxtype with a Parakeet model)\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/dictation/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dictation/default.nix)



## dots\.dictation\.package



The voxtype package\. It has to be built with ONNX support, or the
Parakeet engine is missing\.



*Type:*
package



*Default:*

```nix
pkgs.voxtype.override { onnxSupport = true; }, plus oniguruma and sqlite
```

*Declared by:*
 - [modules/home/dictation/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dictation/default.nix)



## dots\.dictation\.bind



The niri key that starts and stops dictation\. Takes effect on hosts that
use dots’ niri module\.



*Type:*
string



*Default:*

```nix
"Mod+D"
```



*Example:*

```nix
"Mod+Alt+D"
```

*Declared by:*
 - [modules/home/dictation/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dictation/default.nix)



## dots\.dictation\.keyboardLayout



The XKB layout of the keyboard, which dotool needs in order to press the
right keys for each character\. It has to match the layout niri uses (the
` xkb { layout } ` setting in niri’s config\.kdl, “gb” there): dotool does
not follow a layout change made while it runs\.



*Type:*
string



*Default:*

```nix
"gb"
```



*Example:*

```nix
"us"
```

*Declared by:*
 - [modules/home/dictation/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dictation/default.nix)



## dots\.dictation\.model



Which Parakeet model directory to use (see models\.nix): ` v2-int8 ` is the
8-bit quantised model, ` v2 ` the full-precision one\. On the CPU they are as
fast and gave the same text, but ` v2 ` needs over twice the memory\.



*Type:*
one of “override”, “overrideDerivation”, “v2”, “v2-int8”



*Default:*

```nix
"v2-int8"
```

*Declared by:*
 - [modules/home/dictation/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dictation/default.nix)



## dots\.dictation\.notifyOnFallback



Show a notification when a dictation could not be typed and went to the
clipboard instead (“paste it with Ctrl+V”), and a critical one when it was
lost altogether\. This needs the extra user service voxtype-fallback-notice,
which watches the daemon’s log\. With ` output.mode ` set to something other
than “type” there is no fallback, and the service is not created\.



*Type:*
boolean



*Default:*

```nix
true
```

*Declared by:*
 - [modules/home/dictation/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dictation/default.nix)



## dots\.dictation\.separator



Text typed after every dictation (voxtype’s ` output.append_text `)\. Without it
a dictation is glued to the next one (“…market\.Then…”)\. voxtype has no
way to add it for continuous sessions only, so it applies to every dictation,
plain Mod+D ones included\. ` null ` leaves voxtype’s default (nothing)\.



*Type:*
null or string



*Default:*

```nix
" "
```

*Declared by:*
 - [modules/home/dictation/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dictation/default.nix)



## dots\.dictation\.session\.enable



Continuous dictation: a key that keeps dictating, chunk after chunk, until
pressed again, and a key that types what has been said so far and goes on
listening (see dictation-ctl\.sh)\. Mod+D then goes through the same script,
so that pressing it during a session ends the session; outside one it does
exactly what ` voxtype record toggle ` does\. This takes over voxtype’s
` output.pre_output_command ` (the supervisor learns from it that a chunk
produced text), so a host that sets its own has to turn this off\.



*Type:*
boolean



*Default:*

```nix
true
```

*Declared by:*
 - [modules/home/dictation/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dictation/default.nix)



## dots\.dictation\.session\.bind



The niri key that starts a continuous session, or ends the running one\.



*Type:*
string



*Default:*

```nix
"Mod+Shift+D"
```

*Declared by:*
 - [modules/home/dictation/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dictation/default.nix)



## dots\.dictation\.session\.commitBind



The niri key that stops the current recording, so that what has been said
so far is typed, without ending a session: the next chunk starts as soon as
the typing is done\. It is a pause point, for cutting a long dictation at a
natural break instead of in the middle of a sentence at the length limit\.



*Type:*
string



*Default:*

```nix
"Mod+Ctrl+D"
```

*Declared by:*
 - [modules/home/dictation/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dictation/default.nix)



## dots\.dictation\.settings



voxtype’s config\.toml, as an attribute set\. Only what differs from
voxtype’s own defaults needs to be here; the defaults set by this module
can be replaced with a plain assignment\.



*Type:*
TOML value



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  text = {
    spoken_punctuation = true;
  };
}
```

*Declared by:*
 - [modules/home/dictation/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dictation/default.nix)



## dots\.dictation\.typeDelayMs



How long dotool waits per character, in milliseconds, between and during key
presses (voxtype’s ` output.type_delay_ms `, which sets dotool’s ` typedelay `
and ` typehold `)\. dotool’s own defaults are 2 and 8 ms, about 10 ms a
character or 100 characters a second; 1 makes it about 2 ms a character, five
times faster\. That matters because the daemon cannot record while it types, so
typing is the larger part of the gap after a long dictation (32 s for 3,000
characters at the default speed)\. The risk is an application that loses or
reorders keys when they come that fast; Electron apps such as VS Code are the
likeliest, and only a live test shows it (see the devlog entry)\. Raise it if
text arrives damaged\. ` null ` keeps dotool’s defaults\.



*Type:*
null or integer between 1 and 100 (both inclusive)



*Default:*

```nix
1
```



*Example:*

```nix
4
```

*Declared by:*
 - [modules/home/dictation/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/dictation/default.nix)



## dots\.epi\.enable



Whether to enable the epi CLI, quick notes written into a forester forest\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/epi/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/epi/default.nix)



## dots\.epi\.package



The epi package to install\. There is no default, because dots does not
take epi as an input: the host supplies it from an input of its own\.



*Type:*
null or package



*Default:*

```nix
null
```



*Example:*

```nix
inputs.epi.packages.${pkgs.stdenv.hostPlatform.system}.default
```

*Declared by:*
 - [modules/home/epi/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/epi/default.nix)



## dots\.epi\.forest



The absolute path of the forest epi writes into, made once with
` epi init `\. It is set as ` EPI_FOREST ` for login shells and for the
systemd user session, so that a program the compositor starts outside
any shell sees it too\.



*Type:*
null or string matching the pattern /\.+



*Default:*

```nix
null
```



*Example:*

```nix
"${config.home.homeDirectory}/notes-forest"
```

*Declared by:*
 - [modules/home/epi/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/epi/default.nix)



## dots\.epi\.window\.package



The epi-window package, the note window, supplied by the host like
` dots.epi.package `\. When it is set, it is installed with a launcher
entry for each of its two modes (“epi note (scratch)” and “epi note
(tree)”), each running it in kitty with the app-id ` epi `, and niri
floats that window and docks it to ` dots.epi.window.side `\.



*Type:*
null or package



*Default:*

```nix
null
```



*Example:*

```nix
inputs.epi.packages.${pkgs.stdenv.hostPlatform.system}.epi-window
```

*Declared by:*
 - [modules/home/epi/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/epi/default.nix)



## dots\.epi\.window\.keys\.scratch



The niri key that opens the note window in scratch mode; null for none\.



*Type:*
null or string



*Default:*

```nix
"Mod+N"
```

*Declared by:*
 - [modules/home/epi/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/epi/default.nix)



## dots\.epi\.window\.keys\.tree



The niri key that opens the note window in tree mode; null for none\.



*Type:*
null or string



*Default:*

```nix
"Mod+Shift+N"
```

*Declared by:*
 - [modules/home/epi/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/epi/default.nix)



## dots\.epi\.window\.side



The side of the screen niri docks the note window to\.



*Type:*
one of “left”, “right”



*Default:*

```nix
"right"
```

*Declared by:*
 - [modules/home/epi/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/epi/default.nix)



## dots\.firefox\.enable



Whether to enable Firefox policies and profiles\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/firefox/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/firefox/default.nix)



## dots\.firefox\.profile



The main Firefox profile’s name, which is also its directory: changing it
on a machine that already has a profile starts a new, empty one\.



*Type:*
string



*Default:*

```nix
config.home.username
```

*Declared by:*
 - [modules/home/firefox/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/firefox/default.nix)



## dots\.flameshot\.enable



Whether to enable Flameshot, the screenshot tool on Print (select, draw on it, pin it)\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/flameshot/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/flameshot/default.nix)



## dots\.flameshot\.package



The flameshot package to use\.



*Type:*
package



*Default:*

```nix
pkgs.flameshot
```

*Declared by:*
 - [modules/home/flameshot/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/flameshot/default.nix)



## dots\.flameshot\.bind



The niri key that opens Flameshot’s selection overlay\. Takes effect on
hosts that use dots’ niri module\. If it is a key config\.kdl already
binds, this one wins\.



*Type:*
string



*Default:*

```nix
"Print"
```



*Example:*

```nix
"Mod+Shift+S"
```

*Declared by:*
 - [modules/home/flameshot/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/flameshot/default.nix)



## dots\.flameshot\.boundingBoxCrop



Build Flameshot with a patch to its crop (` cropToMonitor `): on Wayland
the portal’s picture is taken to start at the leftmost output that is
on, not at the layout’s (0, 0)\. Needed on a host where niri leaves the
only output that is on away from the origin (a laptop panel at x=1920
whose external monitor is unplugged): without it the capture is a cut,
stretched strip\. The patched package is not in any binary cache, so the
host compiles it\. With ` wlrScreenshotPortal ` the grim wrapper then stops
padding the picture out to the origin, as this patch is the same fix\.
Leave it off on a host that already works without it (` nixos `): turning
it on rebuilds the package\.



*Type:*
boolean



*Default:*

```nix
false
```

*Declared by:*
 - [modules/home/flameshot/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/flameshot/default.nix)



## dots\.flameshot\.niriBind



The niri key that keeps niri’s own region screenshot (` screenshot `)
reachable once ` bind ` has taken Print: a selector that needs nothing
running, for when Flameshot’s daemon is down\. ` null ` leaves it unbound\.



*Type:*
null or string



*Default:*

```nix
"Shift+Print"
```



*Example:*

```nix
null
```

*Declared by:*
 - [modules/home/flameshot/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/flameshot/default.nix)



## dots\.flameshot\.pointerOutput



Print opens the overlay straight on the output the pointer is on, instead
of Flameshot first asking which output to capture (a window with a preview
of each, which it shows with more than one screen and cannot be told to
skip on Wayland)\. A small wrapper takes the focused output’s name from
niri and works out Flameshot’s number for it with
` flameshot screen --edit -n `\. That number is Qt’s, which follows the order
the compositor announced the outputs in, and that order changes when an
output is switched off and on again, so the wrapper reads it from the
compositor (` wayland-info `) every time rather than from a setting\. If it
cannot (the compositor does not answer, the pointer’s output is not in the
list) it opens the plain ` flameshot gui `, which asks\. Only useful with more
than one output, and then needs ` wlrScreenshotPortal ` or a portal that can
capture several\.



*Type:*
boolean



*Default:*

```nix
false
```

*Declared by:*
 - [modules/home/flameshot/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/flameshot/default.nix)



## dots\.flameshot\.portalPngLevel



PNG compression level (0 to 9) of the screenshot the wlr portal takes, when
` wlrScreenshotPortal ` is on\. The default grim level is 6 and takes about
540 ms for the two outputs of ` nixos `; 0 stores the pixels uncompressed (about
100 ms, a 23 MB temporary file that Flameshot deletes once it has loaded it)\.
The picture is the same at every level\.



*Type:*
integer between 0 and 9 (both inclusive)



*Default:*

```nix
0
```

*Declared by:*
 - [modules/home/flameshot/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/flameshot/default.nix)



## dots\.flameshot\.screenOrder



Deprecated, replaced by ` pointerOutput `: the list’s content is no longer
used, the order is read from the compositor\. A non-empty list still turns
` pointerOutput ` on, so a host that sets it keeps working (with a warning)
until it is changed\. It was the outputs in the order Qt numbered them when
it was set, and went wrong on 2026-11-25 when the Dell was switched off and
on again and the AOC became number 0: the overlay then opened on the other
monitor from either one\.



*Type:*
list of string



*Default:*

```nix
[ ]
```

*Declared by:*
 - [modules/home/flameshot/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/flameshot/default.nix)



## dots\.flameshot\.settings



Flameshot’s ` flameshot.ini `, as an attribute set of sections\. Only what
differs from Flameshot’s own defaults needs to be here (the defaults set
by this module can be replaced with a plain assignment)\. The keys are
listed in Flameshot’s ` flameshot.example.ini `\.



*Type:*
attribute set of section of an INI file (attrs of INI atom (null, bool, int, float or string))



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  General = {
    showHelp = false;
  };
}
```

*Declared by:*
 - [modules/home/flameshot/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/flameshot/default.nix)



## dots\.flameshot\.singleOutputOnly



For a host whose Screenshot portal is niri’s own and cannot capture while
more than one output is on (niri 26\.04, see the top of this file), and
which has no ` wlrScreenshotPortal ` to fall back on\. Print then runs
Flameshot only while exactly one output is on, and niri’s own region
selector (without drawing or pinning) while more are, instead of a
capture that fails after 30 seconds\. Not for use with
` wlrScreenshotPortal ` or ` pointerOutput `, which are the answers for more
than one output\.



*Type:*
boolean



*Default:*

```nix
false
```

*Declared by:*
 - [modules/home/flameshot/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/flameshot/default.nix)



## dots\.flameshot\.wlrScreenshotPortal



Serve the XDG Screenshot portal from xdg-desktop-portal-wlr (which runs
` grim `) instead of from niri\. Needed on a host with more than one output:
niri 26\.04’s own handler refuses to capture then, and Flameshot has no
other way to capture on Wayland (see the top of this file)\. Adds the
portal to home-manager’s portal set, starts it as a user service, and
writes the user-level ` niri-portals.conf ` with Screenshot pointed at it\.
That file replaces the system one rather than merging with it, so it
repeats the rest of niri’s list (gnome and gtk, with Access, FileChooser,
Notification and Secret as they are on ` nixos `); a host that sets the
same file itself (the work laptop’s ` xdg.configFile `) must not turn this on\.



*Type:*
boolean



*Default:*

```nix
false
```

*Declared by:*
 - [modules/home/flameshot/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/flameshot/default.nix)



## dots\.git\.enable



Whether to enable the git configuration\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/git/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/git/default.nix)



## dots\.globalprotect\.enable



Whether to enable the globalprotect command (GlobalProtect VPN through gpclient)\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/globalprotect/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/globalprotect/default.nix)



## dots\.globalprotect\.package



The gpclient package to use\.



*Type:*
package



*Default:*

```nix
pkgs.gpclient
```

*Declared by:*
 - [modules/home/globalprotect/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/globalprotect/default.nix)



## dots\.globalprotect\.authPackage



The gpauth package to use\.



*Type:*
package



*Default:*

```nix
pkgs.gpauth
```

*Declared by:*
 - [modules/home/globalprotect/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/globalprotect/default.nix)



## dots\.globalprotect\.browser



The browser gpauth opens for the login: ` auto ` (Chrome, then Firefox,
then the system default), ` default ` (the system default) or a browser
name\.



*Type:*
string



*Default:*

```nix
"auto"
```



*Example:*

```nix
"firefox"
```

*Declared by:*
 - [modules/home/globalprotect/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/globalprotect/default.nix)



## dots\.globalprotect\.connectArgs



Extra arguments for ` gpclient connect `, e\.g\. a fixed gateway (otherwise
gpclient asks) or ` --hip ` for portals that require a host-integrity report\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[
  "--gateway"
  "gateway.example.com"
]
```

*Declared by:*
 - [modules/home/globalprotect/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/globalprotect/default.nix)



## dots\.globalprotect\.portal



The GlobalProtect portal to connect to (host name only)\. Required when
enabled: it names an organisation, so dots does not default it\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"vpn.example.com"
```

*Declared by:*
 - [modules/home/globalprotect/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/globalprotect/default.nix)



## dots\.group\.enable



Whether to enable the group CLI, over repositories that hold other repositories as submodules\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/group/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/group/default.nix)



## dots\.group\.package



The ` group ` CLI\.



*Type:*
package



*Default:*
the ` group ` CLI built from group\.sh

*Declared by:*
 - [modules/home/group/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/group/default.nix)



## dots\.group\.host



The name this machine’s file in the store has\. Unset, ` group ` uses the
machine’s hostname (` uname -n `) when it runs\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"nixos"
```

*Declared by:*
 - [modules/home/group/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/group/default.nix)



## dots\.group\.mentions



Files and directories that name repositories by their place: after
` group move `, each line in them that still names the old place (its
path, or its ` repos ` ID) is listed, to be updated by hand\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[
  "${config.home.homeDirectory}/Documents/git/thecathe/hosts"
  "${config.home.homeDirectory}/Documents/git/thecathe/devlog/registry.toml"
]

```

*Declared by:*
 - [modules/home/group/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/group/default.nix)



## dots\.group\.prose



Files and directories of text (the Markdown and plain text files in
them) that name repositories by their place: a devlog, the notes Claude
Code keeps per project\. ` group doctor --prose ` reads them and lists the
lines that are meant to be true now and name a place a repository has
left (it is gone from there and cloned elsewhere under the same name),
` index.md ` pages first\. What is history, by the page’s structure, is
left alone: a heading with a date in it and what is under it, a
paragraph, list item or table row that begins with a date, a line with
a date before the place on it, and a line that says
` group doctor: ignore `\. An entry may hold ` * `, expanded when the
command runs\. ` group move ` counts, for the place it left, the pages
here that still name it\. Nothing in them is ever rewritten: unlike
` rewrite `, this is text for a person, and unlike ` mentions ` it is read
by what it means\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[
  "${config.home.homeDirectory}/Documents/git/thecathe/devlog"
  "${config.home.homeDirectory}/.claude/projects/*/memory"
]

```

*Declared by:*
 - [modules/home/group/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/group/default.nix)



## dots\.group\.publishPrefix



What ` group publish ` puts before a group’s folder name to name its
GitHub repository (` research ` becomes ` group-research `), so that a
group does not take the name a project of the same name wants\. Only a
group (a directory with a \.gitmodules) gets it, never twice; ` --name `
overrides\. Unset, the folder’s name alone\. ` group rename ` renames a
repository published before\.



*Type:*
null or string matching the pattern \[A-Za-z0-9_\.-]+



*Default:*

```nix
null
```



*Example:*

```nix
"group-"
```

*Declared by:*
 - [modules/home/group/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/group/default.nix)



## dots\.group\.registry



A file with a ` [repos."owner/name"] ` table for each repository whose
facts cannot be read from the repository itself (the registry of a
devlog)\. ` group doctor ` wants an entry there for every group with a
remote, and ` group publish ` adds one\. Unset, ` group ` neither checks nor
writes a registry\. (This was read from the devlog module’s clone
directory until that module left dots; a host that has such a registry
sets this to it\.)



*Type:*
null or string matching the pattern /\.+



*Default:*

```nix
null
```



*Example:*

```nix
"${config.home.homeDirectory}/Documents/git/thecathe/devlog/registry.toml"
```

*Declared by:*
 - [modules/home/group/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/group/default.nix)



## dots\.group\.rewrite



Git repositories whose files name repositories by their place, in the
layout of the workspaces repository (` vscode/*.code-workspace ` folders,
` vscode/manifest.json ` repos keys, ` nvim/<path under ~>/NAME.json `
sessions)\. ` group move ` rewrites what names the old place to the new
one, moves the nvim folder with it, and commits those files alone, as
one commit; ` group doctor --fix ` does the same for a repository moved
by hand, taking the old place from the manifest’s keys\. Nothing is
written while a file it would touch has uncommitted changes\. Apart from
` mentions `, which only lists\. A host that has not moved its clones yet
sees these files name places it does not have, until it moves them (or
runs ` group doctor --fix `)\.



*Type:*
list of string matching the pattern /\.+



*Default:*

```nix
[ ]
```



*Example:*

```nix
["${config.home.homeDirectory}/workspaces"]
```

*Declared by:*
 - [modules/home/group/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/group/default.nix)



## dots\.group\.store



A directory in which ` group ` keeps what each host carries: one file per
host (` storeFile `), in git-config syntax (` [group "owner/name"] `,
` carry = member `)\. In practice a private repository, such as the hosts
flake (the file is not Nix and nothing imports it, so changing it needs
no rebuild), so that host names stay out of the groups’ (possibly
public) repositories: a host writes only its own file, ` group select `
and ` group deselect ` commit it (that file alone), ` repos push ` publishes
it, and ` group sync ` on a new clone restores the choice from it\. Unset,
` group ` works from git’s state alone\.



*Type:*
null or string matching the pattern /\.+



*Default:*

```nix
null
```



*Example:*

```nix
"${config.home.homeDirectory}/Documents/git/thecathe/hosts"
```

*Declared by:*
 - [modules/home/group/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/group/default.nix)



## dots\.group\.storeFile



Where in the store each host’s file is, ` {host} ` standing for the host’s
name (once)\. Unset, ` hosts/{host}.conf `\.



*Type:*
null or string matching the pattern (\[^/]\.\*)?\[{]host\[}]\.\*



*Default:*

```nix
null
```



*Example:*

```nix
"{host}/groups.conf"
```

*Declared by:*
 - [modules/home/group/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/group/default.nix)



## dots\.latex\.enable



Whether to enable the LaTeX tools (tectonic and a small texlive)\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/latex\.nix](https://github.com/thecathe/dots/blob/main/modules/home/latex.nix)



## dots\.music\.enable



Whether to enable music playback support (playerctl)\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/music/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/music/default.nix)



## dots\.navi\.enable



Whether to enable navi and its cheat sheets\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/navi/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/navi/default.nix)



## dots\.niri\.enable



Whether to enable the niri window manager configuration\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/wm/niri/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/wm/niri/default.nix)



## dots\.niri\.closeView\.enable



Whether to enable niri-close-view: after the focused window closes, the neighbours of the window niri focuses next are scrolled into view, and the focus stays on it (a listener on niri’s event stream, run as a systemd user service)\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/wm/niri/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/wm/niri/default.nix)



## dots\.nixYourShell\.enable



Whether to enable nix-your-shell, which keeps zsh inside nix-shell and nix develop\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/nix-your-shell\.nix](https://github.com/thecathe/dots/blob/main/modules/home/nix-your-shell.nix)



## dots\.nixd\.flake



Path of the flake that defines the hosts\. Use the real path, not a
symlink: builtins\.getFlake rejects symlinks\. Its nixosConfigurations /
homeConfigurations supply the options nixd completes, and its ` nixpkgs `
input supplies nixpkgs\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"/home/me/hosts"
```

*Declared by:*
 - [modules/home/nixd\.nix](https://github.com/thecathe/dots/blob/main/modules/home/nixd.nix)



## dots\.nixd\.homeConfiguration



Name of the homeConfiguration whose options nixd completes\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"me@host"
```

*Declared by:*
 - [modules/home/nixd\.nix](https://github.com/thecathe/dots/blob/main/modules/home/nixd.nix)



## dots\.nixd\.nixosHost



Name of the nixosConfiguration whose options nixd completes\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"nixos"
```

*Declared by:*
 - [modules/home/nixd\.nix](https://github.com/thecathe/dots/blob/main/modules/home/nixd.nix)



## dots\.nvim\.enable



Whether to enable Neovim and its language setups\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/nvim/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/nvim/default.nix)



## dots\.obsidian\.enable



Whether to enable Obsidian\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/obsidian/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/obsidian/default.nix)



## dots\.opam\.enable



Whether to enable the opam global switch and the OCaml build tools\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/opam/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/opam/default.nix)



## dots\.profile\.base\.enable



Whether to enable the home base profile: home-manager managing itself, fontconfig, and the checkout’s bin on PATH\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/profiles/base\.nix](https://github.com/thecathe/dots/blob/main/modules/home/profiles/base.nix)



## dots\.profile\.gaming\.enable



Whether to enable the home gaming profile: the Steam launcher entry\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/profiles/gaming\.nix](https://github.com/thecathe/dots/blob/main/modules/home/profiles/gaming.nix)



## dots\.profile\.gaming\.steamEnv



` NAME=value ` pairs set for Steam (and so for gamescope and the games) by its
launcher entry, in this order, and for nothing else in the session\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[
  "GBM_BACKEND=nvidia-drm"
  "__GLX_VENDOR_LIBRARY_NAME=nvidia"
]
```

*Declared by:*
 - [modules/home/profiles/gaming\.nix](https://github.com/thecathe/dots/blob/main/modules/home/profiles/gaming.nix)



## dots\.profile\.gnome\.enable



Whether to enable the home gnome profile: GNOME Shell extensions and a dark GTK theme\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/profiles/gnome\.nix](https://github.com/thecathe/dots/blob/main/modules/home/profiles/gnome.nix)



## dots\.profile\.office\.enable



Whether to enable the home office profile: LibreOffice\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/profiles/office\.nix](https://github.com/thecathe/dots/blob/main/modules/home/profiles/office.nix)



## dots\.rebuild\.enable



Whether to enable the ` rebuild ` and ` rebuild-pinned ` aliases, which switch this machine from its hosts flake\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/rebuild/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/rebuild/default.nix)



## dots\.rebuild\.dots



The dots checkout that ` rebuild ` builds with (as a snapshot of its tracked files)\.



*Type:*
string



*Default:*

```nix
config.dots.checkout
```

*Declared by:*
 - [modules/home/rebuild/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/rebuild/default.nix)



## dots\.rebuild\.flake



The absolute path of the local checkout of the hosts flake this machine is built from\.



*Type:*
string



*Example:*

```nix
"/home/alice/src/hosts"
```

*Declared by:*
 - [modules/home/rebuild/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/rebuild/default.nix)



## dots\.rebuild\.input



The name of the hosts flake’s input that is dots\.



*Type:*
string



*Default:*

```nix
"dots"
```

*Declared by:*
 - [modules/home/rebuild/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/rebuild/default.nix)



## dots\.rebuild\.localInputs



Inputs besides dots (always included) that ` rebuild ` takes from local checkouts (input name -> flake ref) instead of the lock file\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  minecraft = "path:$HOME/src/minecraft";
}
```

*Declared by:*
 - [modules/home/rebuild/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/rebuild/default.nix)



## dots\.rebuild\.switch



How the host switches: nixos-rebuild, or standalone home-manager\.



*Type:*
one of “nixos”, “home-manager”

*Declared by:*
 - [modules/home/rebuild/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/rebuild/default.nix)



## dots\.rebuild\.target



The host’s output: its nixosConfigurations or homeConfigurations name\.



*Type:*
string



*Example:*

```nix
"nixos"
```

*Declared by:*
 - [modules/home/rebuild/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/rebuild/default.nix)



## dots\.repos\.enable



Whether to enable the repos CLI and, with DMS, the repositories bar menu\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/repos/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/repos/default.nix)



## dots\.repos\.package



The ` repos ` CLI; the DMS menu runs this one\.



*Type:*
package



*Default:*
the ` repos ` CLI built from the options above

*Declared by:*
 - [modules/home/repos/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/repos/default.nix)



## dots\.repos\.bump



Whether ` repos push ` makes each group record the pushed heads of its
members kept like clones (` ignore = all ` and ` update = none ` in its
` .gitmodules `, the ` group ` CLI’s layout), whose new commits git does not
show\. Each such member is pushed first, then its group commits the new
head (one ` chore: bump PATH to ABC1234 ` commit of that path only) and is
pushed, and so on outward, so a group’s record never lags behind what
its members have pushed\. Only a head that is on a remote and follows the
recorded commit is recorded; other submodules are never touched\.
` repos push --bump `/` --no-bump ` overrides this for one run, and ` repos bump ` records one level without pushing whatever this says\. On by
default: a repository with no kept members (every one outside such a
group) is pushed exactly as without it\. The package built on its own
(` package.nix ` with no arguments) leaves it off\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
false
```

*Declared by:*
 - [modules/home/repos/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/repos/default.nix)



## dots\.repos\.exclude



Repositories (` <owner>/<name> `) to leave out, e\.g\. a huge checkout that is slow to status\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[
  "facebook/infer"
]
```

*Declared by:*
 - [modules/home/repos/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/repos/default.nix)



## dots\.repos\.extra



Repositories that do not live at ` <root>/<owner>/<name> `, each declared
as the ID it is to have (` <owner>/<name> `) and its absolute directory\.
The ID is what everything else reads: the owner filter and the menu’s
grouping take its owner, ` exclude `, ` integrationBranch ` and ` nested `
name it, and ` repos path ID ` finds it\. A listed one is an ordinary
repository (fetched, pulled and pushed with the rest, its submodules
counted when it is in ` nested `)\. A directory that is not a repository
on a machine is skipped there, so one declaration serves every host; an
entry replaces a repository of the same ID under ` root `\. Give it the
owner it has on its remote, so that the ` owners ` filter keeps it\.



*Type:*
attribute set of string matching the pattern /\.+



*Default:*

```nix
{ }
```



*Example:*

```nix
{"thecathe/workspaces" = "${config.home.homeDirectory}/workspaces";}
```

*Declared by:*
 - [modules/home/repos/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/repos/default.nix)



## dots\.repos\.hoverDelayMs



How long, in milliseconds, the pointer must rest on the bar pill before
it grows to the overview of counts (and checks the repositories again if
the last check is old)\. A pointer sweeping past does nothing; ` 0 ` shows
the overview at once\. Read by the DMS menu only\.



*Type:*
integer between 0 and 10000 (both inclusive)



*Default:*

```nix
250
```



*Example:*

```nix
600
```

*Declared by:*
 - [modules/home/repos/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/repos/default.nix)



## dots\.repos\.integrationBranch



The branch finished work is merged into, per repository (` <owner>/<name> `),
for repositories where it is not ` main ` (or ` master `)\. Branches are
reported as merged or not against it\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  "thecathe/ocaml-forester" = "redirect-meta";
}
```

*Declared by:*
 - [modules/home/repos/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/repos/default.nix)



## dots\.repos\.nested



Repositories (` <owner>/<name> `) whose submodules count as repositories
too\. Each submodule checked out on this machine’s clone (its directory
holds a repository: ` git submodule foreach ` visits it whether or not git
has initialised it) is listed right after its superproject as
` <owner>/<name>/<path> `, and a fetch, pull or push of the superproject,
bare or named, covers it as well\. Submodules of submodules count too,
at any depth (` <owner>/<name>/a/b ` is ` b ` inside ` a `), and a push takes
each repository after everything under it\. Which submodules a clone has
checked out is that clone’s own choice, so machines can carry different
ones\.



*Type:*
list of string



*Default:*

```nix
[ ]
```



*Example:*

```nix
[
  "thecathe/latex-papers"
]
```

*Declared by:*
 - [modules/home/repos/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/repos/default.nix)



## dots\.repos\.nestedOwners



Owners whose every repository counts as named in ` nested `: the
submodules checked out in any of their repositories are listed, fetched,
pulled and pushed with it, without naming each repository\. For an owner
whose submodules are all their own work\. **Limitation:** it goes by the
owner of the repository holding the submodule, not by where the
submodule points, so a submodule of someone else’s repository inside
one of these is counted too (a push to it would be refused by its
remote, a pull would pull it)\. List that submodule’s ID
(` <owner>/<name>/<path> `) in ` exclude ` to leave it out\.



*Type:*
list of string matching the pattern \[^/]+



*Default:*

```nix
[ ]
```



*Example:*

```nix
[
  "thecathe"
]
```

*Declared by:*
 - [modules/home/repos/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/repos/default.nix)



## dots\.repos\.owners



Only list the repositories of these owners (the directory under ` root `)\.
Empty, the default, lists every owner\. This is what the menu, the
` repos ` table and a bare ` repos fetch ` cover; ` exclude ` still removes
single repositories from what is left\. A repository named to ` repos `
explicitly (` repos path owner/name `) is found whatever this says\.



*Type:*
list of string matching the pattern \[^/]+



*Default:*

```nix
[ ]
```



*Example:*

```nix
[
  "thecathe"
]
```

*Declared by:*
 - [modules/home/repos/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/repos/default.nix)



## dots\.repos\.root

The directory holding the repositories, laid out as ` <root>/<owner>/<name> `\.



*Type:*
string



*Default:*

```nix
"${config.home.homeDirectory}/Documents/git"
```

*Declared by:*
 - [modules/home/repos/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/repos/default.nix)



## dots\.services



Services switched on and off by hand\. See the comment at the top of modules/shared/services\.nix\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{ }
```

*Declared by:*
 - [modules/shared/services\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/services.nix)



## dots\.services\.\<name>\.actions



Extra actions for the services menu\. A service with any gets a “…”
button on its row that lists them; one without has no button\. The
` services ` CLI runs them too (` services action <service> <id> `); the
per-service ` command ` CLI does not\.



*Type:*
list of (submodule)



*Default:*

```nix
[ ]
```



*Example:*

```nix
[
  {
    argv = [
      "tmux"
      "attach"
    ];
    icon = "terminal";
    label = "Attach to console";
    terminal = true;
  }
]
```

*Declared by:*
 - [modules/shared/services\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/services.nix)



## dots\.services\.\<name>\.actions\.\*\.argv



The command (argv) the action runs\.



*Type:*
list of string



*Default:*

```nix
[ ]
```

*Declared by:*
 - [modules/shared/services\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/services.nix)



## dots\.services\.\<name>\.actions\.\*\.icon



A Material Symbols icon name for the action\.



*Type:*
string



*Default:*

```nix
"chevron_right"
```

*Declared by:*
 - [modules/shared/services\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/services.nix)



## dots\.services\.\<name>\.actions\.\*\.id



The name the ` services ` CLI knows the action by
(` services action <service> <id> `)\. It must differ from every other
action’s id and short name on the same service\.



*Type:*
string matching the pattern \[A-Za-z0-9_-]+



*Default:*
the label in lower case, each run of other characters as one ` - ` (` Start / stop recording ` is ` start-stop-recording `)



*Example:*

```nix
"toggle-record"
```

*Declared by:*
 - [modules/shared/services\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/services.nix)



## dots\.services\.\<name>\.actions\.\*\.label



The name the menu shows for the action\.



*Type:*
string

*Declared by:*
 - [modules/shared/services\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/services.nix)



## dots\.services\.\<name>\.actions\.\*\.requiresUp



List the action only while the service is up: for commands that talk
to the running service and would just fail while it is down\. The
` services ` CLI refuses it in the same case\.



*Type:*
boolean



*Default:*

```nix
false
```

*Declared by:*
 - [modules/shared/services\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/services.nix)



## dots\.services\.\<name>\.actions\.\*\.short



A shorter name for the same action, accepted wherever the id is\.



*Type:*
null or string matching the pattern \[A-Za-z0-9_-]+



*Default:*

```nix
null
```



*Example:*

```nix
"tr"
```

*Declared by:*
 - [modules/shared/services\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/services.nix)



## dots\.services\.\<name>\.actions\.\*\.terminal



Run the command in a terminal window (kitty) rather than in the
background: for commands that are interactive or stay up, e\.g\.
attaching to a tmux session\. The window closes when the command
ends, and waits for Enter if it failed so the error can be read\.



*Type:*
boolean



*Default:*

```nix
false
```

*Declared by:*
 - [modules/shared/services\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/services.nix)



## dots\.services\.\<name>\.command



If set, installs a ` <command> up|down|status ` CLI\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"immich"
```

*Declared by:*
 - [modules/shared/services\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/services.nix)



## dots\.services\.\<name>\.detail



A command (argv) that prints one short word about what an up service
is doing right now (e\.g\. “recording”), or nothing\. The menu shows the
word in the error colour in place of “up”\. It runs after ` status `
succeeds, each time the menu opens, so keep it cheap\. The menu and
the ` services ` CLI use it\.



*Type:*
null or (list of string)



*Default:*

```nix
null
```

*Declared by:*
 - [modules/shared/services\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/services.nix)



## dots\.services\.\<name>\.down



The command (argv) that takes the service down\.



*Type:*
list of string



*Default:*

```nix
[ ]
```

*Declared by:*
 - [modules/shared/services\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/services.nix)



## dots\.services\.\<name>\.fallback



A program the CLI hands any other arguments to, for a command whose name a real program already uses\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [modules/shared/services\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/services.nix)



## dots\.services\.\<name>\.icon



A Material Symbols icon name for the services menu\.



*Type:*
string



*Default:*

```nix
"settings"
```

*Declared by:*
 - [modules/shared/services\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/services.nix)



## dots\.services\.\<name>\.id



The name the ` services ` CLI knows the service by (` services up <id> `)\.
Set it to rename an entry that a dots module defines, since the
attribute name cannot be changed from outside\. It must differ from
every other service’s id and short name\.



*Type:*
string matching the pattern \[A-Za-z0-9_-]+



*Default:*
the attribute name



*Example:*

```nix
"rec"
```

*Declared by:*
 - [modules/shared/services\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/services.nix)



## dots\.services\.\<name>\.label



The name the services menu shows\.



*Type:*
string



*Default:*

```nix
"‹name›"
```

*Declared by:*
 - [modules/shared/services\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/services.nix)



## dots\.services\.\<name>\.short



A shorter name for the same service, accepted wherever the id is\.



*Type:*
null or string matching the pattern \[A-Za-z0-9_-]+



*Default:*

```nix
null
```



*Example:*

```nix
"rec"
```

*Declared by:*
 - [modules/shared/services\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/services.nix)



## dots\.services\.\<name>\.status



The command (argv) that exits 0 while the service is up\. It runs each time the services menu opens, so keep it cheap\.



*Type:*
list of string



*Default:*

```nix
[ ]
```

*Declared by:*
 - [modules/shared/services\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/services.nix)



## dots\.services\.\<name>\.switchTimeout



How many seconds the services menu waits for ` up ` or ` down ` to finish
before it reports the switch as failed (it then also stops the command it
started)\. Ten suits a command that returns at once; raise it for a
service whose stop takes longer, to a little above what the service
itself allows (a unit with ` TimeoutStopSec = "3min" `: 200)\. Only the menu
reads it; the ` services ` CLI waits as long as the command takes\.



*Type:*
positive integer, meaning >0



*Default:*

```nix
10
```



*Example:*

```nix
200
```

*Declared by:*
 - [modules/shared/services\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/services.nix)



## dots\.services\.\<name>\.unit



A systemd unit (with its suffix) that is the service\. up, down and
status then default to starting, stopping and checking it, and on
NixOS the dots user may start and stop it without a password\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"immich.target"
```

*Declared by:*
 - [modules/shared/services\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/services.nix)



## dots\.services\.\<name>\.up



The command (argv) that brings the service up\.



*Type:*
list of string



*Default:*

```nix
[ ]
```

*Declared by:*
 - [modules/shared/services\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/services.nix)



## dots\.services\.\<name>\.userUnit



Whether unit is a user unit (systemctl --user) rather than a system one\.



*Type:*
boolean



*Default:*

```nix
false
```

*Declared by:*
 - [modules/shared/services\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/services.nix)



## dots\.servicesCli\.enable



Install the ` services ` command\.



*Type:*
boolean



*Default:*
whether this machine has any ` dots.services ` entry

*Declared by:*
 - [modules/home/services/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/services/default.nix)



## dots\.servicesCli\.package



The ` services ` command\.



*Type:*
package



*Default:*
the command built from ` dots.services ` and the options above

*Declared by:*
 - [modules/home/services/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/services/default.nix)



## dots\.servicesCli\.name



The name of the command\.



*Type:*
string matching the pattern \[A-Za-z0-9_-]+



*Default:*

```nix
"services"
```



*Example:*

```nix
"svc"
```

*Declared by:*
 - [modules/home/services/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/services/default.nix)



## dots\.servicesCli\.timeout



How many seconds each status check (and ` detail `) may take before the
service is reported as ` unknown `; 0 for no limit\. ` -t ` on the command
line replaces it for one run\.



*Type:*
nonnegative integer or floating point number, meaning >=0



*Default:*

```nix
3
```



*Example:*

```nix
1.5
```

*Declared by:*
 - [modules/home/services/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/services/default.nix)



## dots\.shell\.enable



Whether to enable the shell setup (zsh, kitty, tmux, starship, zoxide, direnv, mddog)\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/shell/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/default.nix)



## dots\.shell\.starship\.layers\.enable



Whether to enable a prompt segment for each nix-shell, nix develop and direnv layer the shell is in\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/shell/starship-layers/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship-layers/default.nix)



## dots\.shell\.starship\.layers\.kinds



The symbol, text and colours of each kind of layer\. A ` nix shell ` (the newer command)
sets nothing that marks it and is not covered\.



*Type:*
submodule



*Default:*

```nix
{ }
```

*Declared by:*
 - [modules/home/shell/starship-layers/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship-layers/default.nix)



## dots\.shell\.starship\.layers\.kinds\.direnv



The segment for a directory whose ` .envrc ` direnv has loaded (it comes and goes as you ` cd `, and wins over the ` nix develop ` reading, which a ` use flake ` directory has exactly)\.



*Type:*
submodule



*Default:*

```nix
{ }
```

*Declared by:*
 - [modules/home/shell/starship-layers/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship-layers/default.nix)



## dots\.shell\.starship\.layers\.kinds\.direnv\.colors



Background colours, in order of preference\. Either ` #rrggbb ` or the name of an entry of the prompt’s palette (` dots.shell.starship.palette `,
for example ` color_faded_red `): naming one keeps the segment in step with the rest of the prompt\.

A layer takes the first one that differs from the layer directly outside it, so
that a nested layer never looks like its parent and the first one is what the kind
looks like on its own\. At least two different ones are needed, and none may be the
prompt’s first segment’s colour (` color_orange `) or the directory’s
(` color_yellow `), which sit either side\.



*Type:*
list of string



*Default:*

```nix
[
  "color_faded_green"
  "color_green"
]
```

*Declared by:*
 - [modules/home/shell/starship-layers/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship-layers/default.nix)



## dots\.shell\.starship\.layers\.kinds\.direnv\.symbol



The glyph shown first in the segment (a Nerd Font symbol)\. May not contain any of ` []()$\" `\.



*Type:*
string matching the pattern \[^]\[()$\\\\"]\*



*Default:*

```nix
""
```

*Declared by:*
 - [modules/home/shell/starship-layers/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship-layers/default.nix)



## dots\.shell\.starship\.layers\.kinds\.direnv\.text



A short word after the symbol; never the derivation’s name\. May not contain any of ` []()$\" `\.



*Type:*
string matching the pattern \[^]\[()$\\\\"]\*



*Default:*

```nix
""
```

*Declared by:*
 - [modules/home/shell/starship-layers/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship-layers/default.nix)



## dots\.shell\.starship\.layers\.kinds\.nix-develop



The segment for a ` nix develop `\.



*Type:*
submodule



*Default:*

```nix
{ }
```

*Declared by:*
 - [modules/home/shell/starship-layers/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship-layers/default.nix)



## dots\.shell\.starship\.layers\.kinds\.nix-develop\.colors



Background colours, in order of preference\. Either ` #rrggbb ` or the name of an entry of the prompt’s palette (` dots.shell.starship.palette `,
for example ` color_faded_red `): naming one keeps the segment in step with the rest of the prompt\.

A layer takes the first one that differs from the layer directly outside it, so
that a nested layer never looks like its parent and the first one is what the kind
looks like on its own\. At least two different ones are needed, and none may be the
prompt’s first segment’s colour (` color_orange `) or the directory’s
(` color_yellow `), which sit either side\.



*Type:*
list of string



*Default:*

```nix
[
  "color_blue"
  "color_aqua"
]
```

*Declared by:*
 - [modules/home/shell/starship-layers/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship-layers/default.nix)



## dots\.shell\.starship\.layers\.kinds\.nix-develop\.symbol



The glyph shown first in the segment (a Nerd Font symbol)\. May not contain any of ` []()$\" `\.



*Type:*
string matching the pattern \[^]\[()$\\\\"]\*



*Default:*

```nix
""
```

*Declared by:*
 - [modules/home/shell/starship-layers/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship-layers/default.nix)



## dots\.shell\.starship\.layers\.kinds\.nix-develop\.text



A short word after the symbol; never the derivation’s name\. May not contain any of ` []()$\" `\.



*Type:*
string matching the pattern \[^]\[()$\\\\"]\*



*Default:*

```nix
""
```

*Declared by:*
 - [modules/home/shell/starship-layers/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship-layers/default.nix)



## dots\.shell\.starship\.layers\.kinds\.nix-shell



The segment for a ` nix-shell ` (also ` nix-shell --pure `)\.



*Type:*
submodule



*Default:*

```nix
{ }
```

*Declared by:*
 - [modules/home/shell/starship-layers/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship-layers/default.nix)



## dots\.shell\.starship\.layers\.kinds\.nix-shell\.colors



Background colours, in order of preference\. Either ` #rrggbb ` or the name of an entry of the prompt’s palette (` dots.shell.starship.palette `,
for example ` color_faded_red `): naming one keeps the segment in step with the rest of the prompt\.

A layer takes the first one that differs from the layer directly outside it, so
that a nested layer never looks like its parent and the first one is what the kind
looks like on its own\. At least two different ones are needed, and none may be the
prompt’s first segment’s colour (` color_orange `) or the directory’s
(` color_yellow `), which sit either side\.



*Type:*
list of string



*Default:*

```nix
[
  "color_faded_red"
  "color_red"
]
```

*Declared by:*
 - [modules/home/shell/starship-layers/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship-layers/default.nix)



## dots\.shell\.starship\.layers\.kinds\.nix-shell\.symbol



The glyph shown first in the segment (a Nerd Font symbol)\. May not contain any of ` []()$\" `\.



*Type:*
string matching the pattern \[^]\[()$\\\\"]\*



*Default:*

```nix
""
```

*Declared by:*
 - [modules/home/shell/starship-layers/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship-layers/default.nix)



## dots\.shell\.starship\.layers\.kinds\.nix-shell\.text



A short word after the symbol; never the derivation’s name\. May not contain any of ` []()$\" `\.



*Type:*
string matching the pattern \[^]\[()$\\\\"]\*



*Default:*

```nix
""
```

*Declared by:*
 - [modules/home/shell/starship-layers/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship-layers/default.nix)



## dots\.shell\.starship\.layers\.maxShown



How many layers are shown, the innermost ones\. Nested layers are shown side by side
and the colour rule looks at all of them, shown or not\. Each shown depth multiplies
the number of generated starship configs (one per state of the prompt), so it stops
at two\.



*Type:*
integer between 1 and 2 (both inclusive)



*Default:*

```nix
2
```

*Declared by:*
 - [modules/home/shell/starship-layers/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship-layers/default.nix)



## dots\.shell\.starship\.layers\.ssh\.enable



Whether to enable a prompt segment while the shell is in an ssh session (SSH_CONNECTION is set): this machine’s prompt, drawn when you ssh into it\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/shell/starship-layers/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship-layers/default.nix)



## dots\.shell\.starship\.layers\.ssh\.color



The segment’s background\. Either ` #rrggbb ` or the name of an entry of the prompt’s palette (` dots.shell.starship.palette `,
for example ` color_faded_red `): naming one keeps the segment in step with the rest of the prompt\.

It may not be the colour of any layer kind, nor the prompt’s first segment’s
(` color_orange `) or the directory’s (` color_yellow `): the segment sits first and the
layers follow it, so its arrows would not show\.



*Type:*
string



*Default:*

```nix
"color_faded_orange"
```

*Declared by:*
 - [modules/home/shell/starship-layers/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship-layers/default.nix)



## dots\.shell\.starship\.layers\.ssh\.hosts



Machines that show something other than ` text `\. The prompt is drawn by the machine
you ssh into, so this is looked up against that machine’s own host name (short, so
` worklaptop ` for ` worklaptop.example.net `, in lower case): one table in shared
configuration serves every machine\. A machine that is listed shows its host name
after the symbol, unless ` text ` gives another string, and the default ` symbol `
unless it gives another\. A machine that is not listed shows ` text `\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{
  nixos = {
    text = "nixos";
  };
  nixos-laptop = {
    text = "nixos-laptop";
  };
  worklaptop = {
    text = "worklaptop";
  };
}
```



*Example:*

```nix
{
  worklaptop.text = "work";            # "work" in place of "ssh"
  nixos-laptop = {};                   # the host name, "nixos-laptop"
  cluster1 = {symbol = "C"; text = "cluster";};
}

```

*Declared by:*
 - [modules/home/shell/starship-layers/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship-layers/default.nix)



## dots\.shell\.starship\.layers\.ssh\.hosts\.\<name>\.symbol



A glyph in place of the default symbol (an empty string for none)\. May not contain any of ` []()$\" `\.



*Type:*
null or string matching the pattern \[^]\[()$\\\\"]\*



*Default:*

```nix
null
```

*Declared by:*
 - [modules/home/shell/starship-layers/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship-layers/default.nix)



## dots\.shell\.starship\.layers\.ssh\.hosts\.\<name>\.text



A string in place of the host name\. May not contain any of ` []()$\" `\.



*Type:*
null or string matching the pattern \[^]\[()$\\\\"]\*



*Default:*

```nix
null
```

*Declared by:*
 - [modules/home/shell/starship-layers/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship-layers/default.nix)



## dots\.shell\.starship\.layers\.ssh\.symbol



The glyph shown first in the ssh segment (a Nerd Font symbol)\. May not contain any of ` []()$\" `\.



*Type:*
string matching the pattern \[^]\[()$\\\\"]\*



*Default:*

```nix
"󰌚"
```

*Declared by:*
 - [modules/home/shell/starship-layers/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship-layers/default.nix)



## dots\.shell\.starship\.layers\.ssh\.text



The word shown after the symbol on a machine that is not in ` hosts `\. May not contain any of ` []()$\" `\.



*Type:*
string matching the pattern \[^]\[()$\\\\"]\*



*Default:*

```nix
"ssh"
```

*Declared by:*
 - [modules/home/shell/starship-layers/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship-layers/default.nix)



## dots\.shell\.starship\.palette



The prompt’s palette: starship colour names (` color_orange `) and their ` #rrggbb `\. It is
handed to starship as its ` gruvbox_dark ` palette, so every segment draws from it, and
the layer and ssh segments (` dots.shell.starship.layers `) name their colours from it\.
Entries set here are added to the defaults (in ` palette.nix ` beside this module) and
replace the one of the same name\. The preset’s segments use ` color_fg0 `, ` color_bg1 `,
` color_bg3 `, ` color_blue `, ` color_aqua `, ` color_orange ` and ` color_yellow `; leave
those names in\.



*Type:*
attribute set of string matching the pattern \#\[0-9a-fA-F]{6}



*Default:*

```nix
{ }
```

*Declared by:*
 - [modules/home/shell/starship\.nix](https://github.com/thecathe/dots/blob/main/modules/home/shell/starship.nix)



## dots\.stylix\.enable



Whether to enable stylix theming (colours, fonts and the per-application targets)\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/stylix/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/stylix/default.nix)



## dots\.terminfo\.enable



Whether to enable kitty’s terminfo entry in ~/\.terminfo\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/terminfo\.nix](https://github.com/thecathe/dots/blob/main/modules/home/terminfo.nix)



## dots\.user\.git\.email



The email git records on commits\. Unset leaves git’s user\.email alone\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [modules/shared/identity\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/identity.nix)



## dots\.user\.git\.name



The name git records on commits\. Unset leaves git’s user\.name alone\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [modules/shared/identity\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/identity.nix)



## dots\.user\.name



The dots user’s login name\.



*Type:*
string

*Declared by:*
 - [modules/shared/identity\.nix](https://github.com/thecathe/dots/blob/main/modules/shared/identity.nix)



## dots\.vscode\.enable



Whether to enable VS Code with dots’ settings, keybindings and profiles\.



*Type:*
boolean



*Default:*

```nix
false
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/vscode/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/vscode/default.nix)



## dots\.vscode\.profileUiState\.enable



Create globalStorage for declared profiles and seed their UI layout from the default profile\.



*Type:*
boolean



*Default:*

```nix
true
```

*Declared by:*
 - [modules/home/vscode/profile-ui-state\.nix](https://github.com/thecathe/dots/blob/main/modules/home/vscode/profile-ui-state.nix)



## dots\.vscode\.profileUiState\.filesContainer



ID of the (generated) view container that holds the file tree in the
default profile\. If set, and the default profile’s saved layout
contains it, Open Editors, Outline and Timeline are moved into it
(they can end up stranded in the never-shown Remote Explorer
container)\. Container IDs are per-install; leave null to skip\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"workbench.views.service.sidebar.4337fe0b-3e0d-40ce-9701-c62f345cfd7a"
```

*Declared by:*
 - [modules/home/vscode/profile-ui-state\.nix](https://github.com/thecathe/dots/blob/main/modules/home/vscode/profile-ui-state.nix)



## dots\.vscode\.profileUiState\.seed



Run the activation step that seeds profile UI layout from the default profile\. Disable to only create the globalStorage dirs\.



*Type:*
boolean



*Default:*

```nix
true
```

*Declared by:*
 - [modules/home/vscode/profile-ui-state\.nix](https://github.com/thecathe/dots/blob/main/modules/home/vscode/profile-ui-state.nix)



## dots\.vscode\.profiles



The profiles to build besides ` default `, which is always built\. Names are those in groups\.nix\.



*Type:*
list of (one of “cloakaml”, “erlang”, “forester”, “go”, “haskell”, “indimo”, “java”, “latex”, “mebi”, “ocaml”, “python”, “rocq”, “webserver”)



*Default:*
every profile in ` groups.nix `



*Example:*

```nix
[
  "python"
  "rocq"
]
```

*Declared by:*
 - [modules/home/vscode/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/vscode/default.nix)



## dots\.vscode\.remoteSsh



Whether to add Remote-SSH (Microsoft’s proprietary extension, with Remote
Explorer and Remote-SSH Edit) to every profile, and have it install Claude Code
on each host a remote window connects to\. A remote window resolves its
connection with the extensions of the profile it opens in, so a workspace pinned
to any profile needs it, not only the profiles whose group already lists the
` ssh ` feature\. Off by default: it is unfree and most setups never connect out\.



*Type:*
boolean



*Default:*

```nix
false
```

*Declared by:*
 - [modules/home/vscode/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/vscode/default.nix)



## dots\.vscode\.workspaces\.dir



Directory of \*\.code-workspace files plus a manifest\.json (profiles, repos,
untracked)\. Folder paths inside the workspace files are relative to this
directory, which must therefore be a real directory and not reached through
a symlink: VSCode resolves those paths against the path a file was opened by,
and its file dialog returns the real path, so through a symlink the same file
points at two different places\. ` code-workspace --check ` verifies this\.
Null disables the feature\.



*Type:*
null or string



*Default:*

```nix
null
```



*Example:*

```nix
"/home/me/workspaces/vscode"
```

*Declared by:*
 - [modules/home/vscode/workspaces\.nix](https://github.com/thecathe/dots/blob/main/modules/home/vscode/workspaces.nix)



## dots\.wallpaper\.enable



Whether to enable the Bing wallpaper tools\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/wallpaper/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/wallpaper/default.nix)



## dots\.zathura\.enable



Whether to enable the zathura PDF reader\.



*Type:*
boolean



*Default:*

```nix
true
```



*Example:*

```nix
true
```

*Declared by:*
 - [modules/home/zathura/default\.nix](https://github.com/thecathe/dots/blob/main/modules/home/zathura/default.nix)


