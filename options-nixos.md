# dots options: NixOS

The NixOS features of dots (`dots.features.nixos.<name>`) and their `dots.*` options.

Generated from the modules' option declarations by a GitHub Action on every push to `main`
(`nix build github:thecathe/dots#options-reference` makes the same pages): to change anything
here, change the option's `description` (or its type, default or example) in the module named
under "Declared by". The home-manager side is in [options-home.md](options-home.md).

**Features.** A host has what it imports: `imports = with dots.features.nixos; [base desktop];`.
There are no switches; what a host does not import is not there, its options included.

| Feature | What importing it adds | Brings along |
| --- | --- | --- |
| `base` | What every NixOS machine of this setup has: nix housekeeping, boot, the user account, networking, audio, printing and everyday tools. | `identity`, `services`, `git`, `zsh`, `terminfo`, `direnv`, `nix-ld` |
| `dank` | The system half of DankMaterialShell: the upstream modules alone. |  |
| `desktop` | The system half of the niri desktop: the compositor, theme, fonts, Firefox, Nautilus and login sessions. | `niri`, `dank`, `theme`, `fonts`, `firefox`, `nautilus`, `login-sessions` |
| `dev` | development: VS Code and Docker. | `vscode`, `docker` |
| `direnv` | direnv with nix-direnv. |  |
| `docker` | Docker, with the user in the docker group. Membership of it is root-equivalent: anyone in it can start a privileged container. | `identity` |
| `firefox` | Firefox with dots' policies. |  |
| `fonts` | dots' font packages. |  |
| `gaming` | Steam, gamemode, the Wine and Proton tools, Lutris and the nix-gaming cache. | `services` |
| `git` | git with LFS and dots' defaults. | `identity` |
| `gnome` | GNOME and GDM, the GNOME portals and its core apps less the ones this setup does not use. |  |
| `gpu-screen-recorder` | GPU Screen Recorder, a ShadowPlay-style recorder with an instant-replay buffer and an overlay UI, which niri binds to Mod+Alt+Z. Installs two setcap wrappers: gsr-kms-server (cap_sys_admin, for promptless capture) and gsr-global-hotkeys (cap_setuid, which only the recorder's own hotkeys use). | `services` |
| `identity` | Who the machine's dots user is (`dots.user`); the host sets the name (`mkNixos` does). |  |
| `immich` | Immich, self-hosted photo and video management. | `services` |
| `login-sessions` | Which session the login screen starts for each account (`dots.loginSessions`); nothing until an account is listed. |  |
| `media` | The music player and the thumbnail generators. | `services` |
| `meelo` | Meelo, a self-hosted music server run in Docker, started by hand (`meelo up`). | `services`, `docker` |
| `nautilus` | The Nautilus file manager and gvfs. |  |
| `niri` | The niri compositor (the system side). |  |
| `nix-ld` | nix-ld, so prebuilt Linux binaries run unmodified. |  |
| `samba` | Samba file sharing, advertised on the local network (wsdd, avahi). | `identity` |
| `services` | `dots.services`, things switched on and off by hand, with the rule that lets the user switch them without a password. | `identity` |
| `tailscale` | Tailscale, with the per-user tools. | `services` |
| `terminfo` | kitty's terminfo for every user, root included. |  |
| `theme` | One palette and font list, applied to the console, Qt and the login screen. |  |
| `torrent` | qBittorrent and Tor Browser. |  |
| `vscode` | Stock VS Code, system-wide. |  |
| `waydroid` | Waydroid, Android in a container (started by hand). |  |
| `zsh` | zsh as the system shell, with dots' defaults. |  |

**Every option**, in alphabetical order:

## dots\.gpuScreenRecorder\.settings

Settings of the UI (keys of ~/\.config/gpu-screen-recorder/config_ui, as
that file spells them) to set to these values each time the service
starts\. Everything else stays whatever the UI saved\. See pinScript in
features/gpu-screen-recorder/_nixos\.nix for the limits: nothing is set
before the UI has written the file once, and a key that repeats (audio
tracks) cannot be set\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  "record.save_directory" = "/mnt/data/Videos";
}
```

*Declared by:*
 - [features/gpu-screen-recorder/_nixos\.nix](https://github.com/thecathe/dots/blob/main/features/gpu-screen-recorder/_nixos.nix)



## dots\.immich\.mediaLocation



Where Immich keeps the photos and videos it manages\.



*Type:*
string



*Default:*

```nix
"/var/lib/immich"
```



*Example:*

```nix
"/mnt/data/Multimedia/immich"
```

*Declared by:*
 - [features/media/_nixos/immich/default\.nix](https://github.com/thecathe/dots/blob/main/features/media/_nixos/immich/default.nix)



## dots\.loginSessions



Account name -> login session GDM starts for it, enforced at every start of the login screen\.



*Type:*
attribute set of string



*Default:*

```nix
{ }
```



*Example:*

```nix
{
  alice = "niri";
  bob = "gnome";
}
```

*Declared by:*
 - [features/login-sessions/_nixos\.nix](https://github.com/thecathe/dots/blob/main/features/login-sessions/_nixos.nix)



## dots\.meelo\.directory



The folder that holds Meelo’s ` .env `: its Postgres, RabbitMQ and Meilisearch
passwords, the API keys and the paths of the music and of the configuration
(upstream’s ` .env.example ` lists them)\. It is read at every start and never
copied into the Nix store, which anyone on the machine can read\. The folder
the ` .env ` names as ` CONFIG_DIR ` (with Meelo’s ` settings.json `) is not
touched by this module; they are usually the same folder\.



*Type:*
string



*Default:*

```nix
"/var/lib/meelo"
```



*Example:*

```nix
"/mnt/data/Multimedia/Meelo"
```

*Declared by:*
 - [features/media/_nixos/meelo/default\.nix](https://github.com/thecathe/dots/blob/main/features/media/_nixos/meelo/default.nix)



## dots\.meelo\.url



Where Meelo answers (the ` PORT ` in the ` .env `), opened by the menu’s “Open in browser”\.



*Type:*
string



*Default:*

```nix
"http://localhost:5000"
```

*Declared by:*
 - [features/media/_nixos/meelo/default\.nix](https://github.com/thecathe/dots/blob/main/features/media/_nixos/meelo/default.nix)



## dots\.meelo\.version



The Meelo release to run: the images (a ` TAG ` in the ` .env ` is ignored),
the compose file and the nginx template all come from this tag\. A release
must be listed in releases\.nix\. After changing it, ` meelo pull ` downloads
its images (a start never does, so that it cannot run into the menu’s
time limit), and the next start migrates the database forward\.



*Type:*
value “v3\.13\.2” (singular enum)



*Default:*

```nix
"v3.13.2"
```

*Declared by:*
 - [features/media/_nixos/meelo/default\.nix](https://github.com/thecathe/dots/blob/main/features/media/_nixos/meelo/default.nix)



## dots\.services



Services switched on and off by hand\. See the comment at the top of features/services/_shared\.nix\.



*Type:*
attribute set of (submodule)



*Default:*

```nix
{ }
```

*Declared by:*
 - [features/services/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/services/_shared.nix)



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
 - [features/services/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/services/_shared.nix)



## dots\.services\.\<name>\.actions\.\*\.argv



The command (argv) the action runs\.



*Type:*
list of string



*Default:*

```nix
[ ]
```

*Declared by:*
 - [features/services/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/services/_shared.nix)



## dots\.services\.\<name>\.actions\.\*\.icon



A Material Symbols icon name for the action\.



*Type:*
string



*Default:*

```nix
"chevron_right"
```

*Declared by:*
 - [features/services/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/services/_shared.nix)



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
 - [features/services/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/services/_shared.nix)



## dots\.services\.\<name>\.actions\.\*\.label



The name the menu shows for the action\.



*Type:*
string

*Declared by:*
 - [features/services/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/services/_shared.nix)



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
 - [features/services/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/services/_shared.nix)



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
 - [features/services/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/services/_shared.nix)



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
 - [features/services/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/services/_shared.nix)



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
 - [features/services/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/services/_shared.nix)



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
 - [features/services/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/services/_shared.nix)



## dots\.services\.\<name>\.down



The command (argv) that takes the service down\.



*Type:*
list of string



*Default:*

```nix
[ ]
```

*Declared by:*
 - [features/services/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/services/_shared.nix)



## dots\.services\.\<name>\.fallback



A program the CLI hands any other arguments to, for a command whose name a real program already uses\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [features/services/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/services/_shared.nix)



## dots\.services\.\<name>\.icon



A Material Symbols icon name for the services menu\.



*Type:*
string



*Default:*

```nix
"settings"
```

*Declared by:*
 - [features/services/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/services/_shared.nix)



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
 - [features/services/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/services/_shared.nix)



## dots\.services\.\<name>\.label



The name the services menu shows\.



*Type:*
string



*Default:*

```nix
"‹name›"
```

*Declared by:*
 - [features/services/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/services/_shared.nix)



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
 - [features/services/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/services/_shared.nix)



## dots\.services\.\<name>\.status



The command (argv) that exits 0 while the service is up\. It runs each time the services menu opens, so keep it cheap\.



*Type:*
list of string



*Default:*

```nix
[ ]
```

*Declared by:*
 - [features/services/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/services/_shared.nix)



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
 - [features/services/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/services/_shared.nix)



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
 - [features/services/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/services/_shared.nix)



## dots\.services\.\<name>\.up



The command (argv) that brings the service up\.



*Type:*
list of string



*Default:*

```nix
[ ]
```

*Declared by:*
 - [features/services/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/services/_shared.nix)



## dots\.services\.\<name>\.userUnit



Whether unit is a user unit (systemctl --user) rather than a system one\.



*Type:*
boolean



*Default:*

```nix
false
```

*Declared by:*
 - [features/services/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/services/_shared.nix)



## dots\.theme\.fonts\.emoji



The emoji font: fontconfig’s ` emoji `\.



*Type:*
submodule

*Declared by:*
 - [features/theme/_options\.nix](https://github.com/thecathe/dots/blob/main/features/theme/_options.nix)



## dots\.theme\.fonts\.emoji\.package



The package that provides the emoji font\.



*Type:*
package

*Declared by:*
 - [features/theme/_options\.nix](https://github.com/thecathe/dots/blob/main/features/theme/_options.nix)



## dots\.theme\.fonts\.emoji\.name



The emoji font’s family name, as fontconfig knows it (` fc-list : family `)\.



*Type:*
string

*Declared by:*
 - [features/theme/_options\.nix](https://github.com/thecathe/dots/blob/main/features/theme/_options.nix)



## dots\.theme\.fonts\.monospace



The monospace font: terminals, code, fontconfig’s ` monospace `\.



*Type:*
submodule

*Declared by:*
 - [features/theme/_options\.nix](https://github.com/thecathe/dots/blob/main/features/theme/_options.nix)



## dots\.theme\.fonts\.monospace\.package



The package that provides the monospace font\.



*Type:*
package

*Declared by:*
 - [features/theme/_options\.nix](https://github.com/thecathe/dots/blob/main/features/theme/_options.nix)



## dots\.theme\.fonts\.monospace\.name



The monospace font’s family name, as fontconfig knows it (` fc-list : family `)\.



*Type:*
string

*Declared by:*
 - [features/theme/_options\.nix](https://github.com/thecathe/dots/blob/main/features/theme/_options.nix)



## dots\.theme\.fonts\.sansSerif



The sans-serif font: fontconfig’s ` sans-serif `, Firefox’s default\.



*Type:*
submodule

*Declared by:*
 - [features/theme/_options\.nix](https://github.com/thecathe/dots/blob/main/features/theme/_options.nix)



## dots\.theme\.fonts\.sansSerif\.package



The package that provides the sans-serif font\.



*Type:*
package

*Declared by:*
 - [features/theme/_options\.nix](https://github.com/thecathe/dots/blob/main/features/theme/_options.nix)



## dots\.theme\.fonts\.sansSerif\.name



The sans-serif font’s family name, as fontconfig knows it (` fc-list : family `)\.



*Type:*
string

*Declared by:*
 - [features/theme/_options\.nix](https://github.com/thecathe/dots/blob/main/features/theme/_options.nix)



## dots\.theme\.fonts\.serif



The serif font: fontconfig’s ` serif `\.



*Type:*
submodule

*Declared by:*
 - [features/theme/_options\.nix](https://github.com/thecathe/dots/blob/main/features/theme/_options.nix)



## dots\.theme\.fonts\.serif\.package



The package that provides the serif font\.



*Type:*
package

*Declared by:*
 - [features/theme/_options\.nix](https://github.com/thecathe/dots/blob/main/features/theme/_options.nix)



## dots\.theme\.fonts\.serif\.name



The serif font’s family name, as fontconfig knows it (` fc-list : family `)\.



*Type:*
string

*Declared by:*
 - [features/theme/_options\.nix](https://github.com/thecathe/dots/blob/main/features/theme/_options.nix)



## dots\.theme\.fonts\.sizes\.applications



The size, in points, of windows’ text\.



*Type:*
positive integer, meaning >0

*Declared by:*
 - [features/theme/_options\.nix](https://github.com/thecathe/dots/blob/main/features/theme/_options.nix)



## dots\.theme\.fonts\.sizes\.terminal



The size, in points, of terminals’ text\.



*Type:*
positive integer, meaning >0

*Declared by:*
 - [features/theme/_options\.nix](https://github.com/thecathe/dots/blob/main/features/theme/_options.nix)



## dots\.theme\.palette



The base16 palette: ` base00 ` to ` base0F ` as hex without the ` # `, and the ` name ` and
` author ` of the scheme\. Setting it replaces the whole palette\.



*Type:*
attribute set of string



*Default:*

```nix
import features/theme/_palette.nix (base16 Gruvbox dark, hard)
```

*Declared by:*
 - [features/theme/_options\.nix](https://github.com/thecathe/dots/blob/main/features/theme/_options.nix)



## dots\.theme\.polarity



Whether the palette is dark or light: picks the Qt style’s variant\.



*Type:*
one of “dark”, “light”



*Default:*

```nix
"dark"
```

*Declared by:*
 - [features/theme/_options\.nix](https://github.com/thecathe/dots/blob/main/features/theme/_options.nix)



## dots\.user\.git\.email



The email git records on commits\. Unset leaves git’s user\.email alone\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [features/identity/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/identity/_shared.nix)



## dots\.user\.git\.name



The name git records on commits\. Unset leaves git’s user\.name alone\.



*Type:*
null or string



*Default:*

```nix
null
```

*Declared by:*
 - [features/identity/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/identity/_shared.nix)



## dots\.user\.name



The dots user’s login name\.



*Type:*
string

*Declared by:*
 - [features/identity/_shared\.nix](https://github.com/thecathe/dots/blob/main/features/identity/_shared.nix)


