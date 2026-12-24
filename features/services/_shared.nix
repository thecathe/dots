# dots.services: things that are switched on and off by hand rather than
# running all the time (Immich, Tailscale, a game server, ...). Each entry says
# how to bring it up, take it down and check it, which gives:
#   - optionally a `<command> up|down|status` CLI (dots.services.<name>.command),
#   - on the home-manager side, the `services` CLI over every entry, with its
#     actions and `detail` (features/services/_home),
#   - the list the DMS services menu shows (features/dank/_home/services-menu.nix),
#     where an entry's optional `actions` (e.g. "attach to its console") are
#     listed behind a "..." button on its row, its optional `detail` (what
#     it is doing right now) replaces "up" on the row, and its `switchTimeout`
#     says how long a click may wait for `up` or `down`,
#   - on NixOS, a polkit rule letting the dots user start and stop the entry's
#     system unit without a password (features/services/_nixos.nix).
# Imported by both the NixOS and the home-manager module sets: NixOS entries
# are system-wide, home-manager entries belong to the user (e.g. a user unit).
{
  config,
  lib,
  pkgs,
  ...
}: let
  inherit (lib) mkOption mkDefault types;
  systemctl = "${pkgs.systemd}/bin/systemctl";

  # What the `services` CLI accepts as the name of a service or an action: it is
  # typed on a command line and printed in columns, so no spaces.
  nameType = types.strMatching "[A-Za-z0-9_-]+";

  # A label as a name: "Start / stop recording" becomes "start-stop-recording".
  slug = label:
    lib.concatStringsSep "-" (lib.filter (part: builtins.isString part && part != "") (builtins.split "[^a-z0-9]+" (lib.toLower label)));

  # An extra thing to do with a service besides switching it, offered in the
  # services menu behind the "..." button on the service's row.
  action = types.submodule ({config, ...}: {
    options = {
      label = mkOption {
        type = types.str;
        description = "The name the menu shows for the action.";
      };
      id = mkOption {
        type = nameType;
        default = slug config.label;
        defaultText = lib.literalMD "the label in lower case, each run of other characters as one `-` (`Start / stop recording` is `start-stop-recording`)";
        example = "toggle-record";
        description = ''
          The name the `services` CLI knows the action by
          (`services action <service> <id>`). It must differ from every other
          action's id and short name on the same service.
        '';
      };
      short = mkOption {
        type = types.nullOr nameType;
        default = null;
        example = "tr";
        description = "A shorter name for the same action, accepted wherever the id is.";
      };
      icon = mkOption {
        type = types.str;
        default = "chevron_right";
        description = "A Material Symbols icon name for the action.";
      };
      argv = mkOption {
        type = types.listOf types.str;
        description = "The command (argv) the action runs.";
      };
      terminal = mkOption {
        type = types.bool;
        default = false;
        description = ''
          Run the command in a terminal window (kitty) rather than in the
          background: for commands that are interactive or stay up, e.g.
          attaching to a tmux session. The window closes when the command
          ends, and waits for Enter if it failed so the error can be read.
        '';
      };
      requiresUp = mkOption {
        type = types.bool;
        default = false;
        description = ''
          List the action only while the service is up: for commands that talk
          to the running service and would just fail while it is down. The
          `services` CLI refuses it in the same case.
        '';
      };
    };
  });

  service = types.submodule ({
    name,
    config,
    ...
  }: {
    options = {
      label = mkOption {
        type = types.str;
        default = name;
        description = "The name the services menu shows.";
      };
      id = mkOption {
        type = nameType;
        default = name;
        defaultText = lib.literalMD "the attribute name";
        example = "rec";
        description = ''
          The name the `services` CLI knows the service by (`services up <id>`).
          Set it to rename an entry that a dots module defines, since the
          attribute name cannot be changed from outside. It must differ from
          every other service's id and short name.
        '';
      };
      short = mkOption {
        type = types.nullOr nameType;
        default = null;
        example = "rec";
        description = "A shorter name for the same service, accepted wherever the id is.";
      };
      icon = mkOption {
        type = types.str;
        default = "settings";
        description = "A Material Symbols icon name for the services menu.";
      };
      unit = mkOption {
        type = types.nullOr types.str;
        default = null;
        example = "immich.target";
        description = ''
          A systemd unit (with its suffix) that is the service. up, down and
          status then default to starting, stopping and checking it, and on
          NixOS the dots user may start and stop it without a password.
        '';
      };
      userUnit = mkOption {
        type = types.bool;
        default = false;
        description = "Whether unit is a user unit (systemctl --user) rather than a system one.";
      };
      up = mkOption {
        type = types.listOf types.str;
        description = "The command (argv) that brings the service up.";
      };
      down = mkOption {
        type = types.listOf types.str;
        description = "The command (argv) that takes the service down.";
      };
      status = mkOption {
        type = types.listOf types.str;
        description = "The command (argv) that exits 0 while the service is up. It runs each time the services menu opens, so keep it cheap.";
      };
      detail = mkOption {
        type = types.nullOr (types.listOf types.str);
        default = null;
        description = ''
          A command (argv) that prints one short word about what an up service
          is doing right now (e.g. "recording"), or nothing. The menu shows the
          word in the error colour in place of "up". It runs after `status`
          succeeds, each time the menu opens, so keep it cheap. The menu and
          the `services` CLI use it.
        '';
      };
      switchTimeout = mkOption {
        type = types.ints.positive;
        default = 10;
        example = 200;
        description = ''
          How many seconds the services menu waits for `up` or `down` to finish
          before it reports the switch as failed (it then also stops the command it
          started). Ten suits a command that returns at once; raise it for a
          service whose stop takes longer, to a little above what the service
          itself allows (a unit with `TimeoutStopSec = "3min"`: 200). Only the menu
          reads it; the `services` CLI waits as long as the command takes.
        '';
      };
      actions = mkOption {
        type = types.listOf action;
        default = [];
        example = [
          {
            label = "Attach to console";
            icon = "terminal";
            argv = ["tmux" "attach"];
            terminal = true;
          }
        ];
        description = ''
          Extra actions for the services menu. A service with any gets a "..."
          button on its row that lists them; one without has no button. The
          `services` CLI runs them too (`services action <service> <id>`); the
          per-service `command` CLI does not.
        '';
      };
      command = mkOption {
        type = types.nullOr types.str;
        default = null;
        example = "immich";
        description = "If set, installs a `<command> up|down|status` CLI.";
      };
      fallback = mkOption {
        type = types.nullOr types.str;
        default = null;
        description = "A program the CLI hands any other arguments to, for a command whose name a real program already uses.";
      };
    };
    config = lib.mkIf (config.unit != null) (let
      ctl = [systemctl] ++ lib.optional config.userUnit "--user";
    in {
      up = mkDefault (ctl ++ ["start" config.unit]);
      down = mkDefault (ctl ++ ["stop" config.unit]);
      status = mkDefault (ctl ++ ["is-active" "--quiet" config.unit]);
    });
  });

  cli = s:
    pkgs.writeShellScriptBin s.command ''
      case "''${1:-status}" in
        up) exec ${lib.escapeShellArgs s.up} ;;
        down) exec ${lib.escapeShellArgs s.down} ;;
        status)
          if ${lib.escapeShellArgs s.status} >/dev/null 2>&1; then echo up; else echo down; exit 3; fi ;;
        *)
          ${
        if s.fallback != null
        then ''exec ${s.fallback} "$@"''
        else ''echo "usage: ${s.command} [up|down|status]" >&2; exit 2''
      } ;;
      esac
    '';
in {
  options.dots = {
    services = mkOption {
      type = types.attrsOf service;
      default = {};
      description = "Services switched on and off by hand. See the comment at the top of features/services/_shared.nix.";
    };
    servicesPackages = mkOption {
      type = types.listOf types.package;
      readOnly = true;
      internal = true;
      default = map cli (lib.filter (s: s.command != null) (lib.attrValues config.dots.services));
      description = "The CLIs for dots.services, installed by the NixOS or home-manager side.";
    };
  };
}
