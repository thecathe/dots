# Meelo, a self-hosted music server (https://github.com/Arthi-chaud/Meelo). It is
# a stack of nine containers (server, scanner, matcher, front, nginx, Postgres,
# Meilisearch, RabbitMQ and a transcoder) that upstream ships as Docker images
# and a compose file, so this module wraps that, it does not repackage it
# (nothing of it is in nixpkgs, and building it from source would be a project
# of its own): the compose file and the nginx template are fetched at the pinned
# release (releases.nix), and only the `.env` with the passwords stays outside
# the store, in `dots.meelo.directory`.
#
# Up only when wanted, like Immich: nothing starts at boot. `meelo up` / `meelo
# down` (or the DMS services menu) start and stop meelo.service, which brings
# the whole stack up and waits until it is healthy, and stops it as one. Any other
# `meelo` arguments go to `docker compose` for the stack (`meelo logs`, `meelo
# ps`, `meelo pull`).
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.dots.meelo;
  releases = import ./releases.nix;
  meelo = import ./package.nix {
    inherit pkgs;
    inherit (cfg) version directory;
    docker = "${config.virtualisation.docker.package}/bin/docker";
  };
in {
  options.dots.meelo = {
    enable = lib.mkEnableOption "Meelo, a self-hosted music server run in Docker, started by hand (`meelo up`)";

    directory = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/meelo";
      example = "/mnt/data/Multimedia/Meelo";
      description = ''
        The folder that holds Meelo's `.env`: its Postgres, RabbitMQ and Meilisearch
        passwords, the API keys and the paths of the music and of the configuration
        (upstream's `.env.example` lists them). It is read at every start and never
        copied into the Nix store, which anyone on the machine can read. The folder
        the `.env` names as `CONFIG_DIR` (with Meelo's `settings.json`) is not
        touched by this module; they are usually the same folder.
      '';
    };

    version = lib.mkOption {
      type = lib.types.enum (lib.attrNames releases);
      default = "v3.13.2";
      description = ''
        The Meelo release to run: the images (a `TAG` in the `.env` is ignored),
        the compose file and the nginx template all come from this tag. A release
        must be listed in releases.nix. After changing it, `meelo pull` downloads
        its images (a start never does, so that it cannot run into the menu's
        time limit), and the next start migrates the database forward.
      '';
    };

    url = lib.mkOption {
      type = lib.types.str;
      default = "http://localhost:5000";
      description = "Where Meelo answers (the `PORT` in the `.env`), opened by the menu's \"Open in browser\".";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = config.virtualisation.docker.enable;
        message = "dots.meelo runs Meelo in Docker: also set dots.docker.enable = true.";
      }
    ];

    systemd.services.meelo = {
      description = "Meelo, a self-hosted music server, started by hand (meelo up)";
      requires = ["docker.service"];
      after = ["docker.service"];
      unitConfig = {
        RequiresMountsFor = cfg.directory;
        # An assertion, not a condition: a missing .env must fail the start with
        # a message, not skip it quietly while the menu shows "down".
        AssertPathExists = "${cfg.directory}/.env";
      };
      # A rebuild that changes the release must not stop a stack in use; the new
      # release runs from the next start.
      restartIfChanged = false;
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        # `--wait` returns when every service is running (healthy where it has a
        # health check) and fails when one is not. `--pull never`: the images are
        # `meelo pull`ed, because a pull of several GB would not fit the time
        # the menu allows, and a start that cannot find an image should say so at once.
        ExecStart = "${meelo.compose} up --detach --wait --wait-timeout 270 --pull never --remove-orphans";
        # After a stop and after a failed start: the containers are stopped, not
        # removed, so their logs stay readable (`meelo logs`) and nothing half
        # up is left running.
        ExecStopPost = "${meelo.compose} stop";
        TimeoutStartSec = "5min";
        TimeoutStopSec = "2min";
      };
    };

    dots.services.meelo = {
      label = "Meelo";
      icon = "library_music";
      unit = "meelo.service";
      status = ["${meelo.status}"];
      command = "meelo";
      fallback = "${meelo.compose}";
      # A little above the unit's own start limit (5 minutes).
      switchTimeout = 330;
      actions = [
        {
          label = "Open in browser";
          icon = "open_in_new";
          argv = ["${pkgs.xdg-utils}/bin/xdg-open" cfg.url];
          requiresUp = true;
        }
        {
          label = "Logs";
          icon = "article";
          argv = ["${meelo.logs}"];
          terminal = true;
        }
        {
          label = "Pull images";
          icon = "download";
          argv = ["${meelo.compose}" "pull"];
          terminal = true;
        }
      ];
    };
  };
}
