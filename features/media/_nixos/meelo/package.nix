# The files and scripts of dots.meelo (default.nix has the options and the unit),
# kept apart so that checks/meelo.nix builds exactly these against stand-ins for
# docker and systemctl and a directory of its own.
#
#   deploy   the compose file and nginx template of the pinned release, fetched
#            from upstream and checked against releases.nix, and override.yml
#   compose  `docker compose` for the stack: every call goes through it, so the
#            release, the project and the files are the same for the unit, the
#            `meelo` command and the menu's actions
#   status   exits 0 while Meelo is up (the services menu runs it)
#   logs     the stack's logs in a pager (a menu action, run in a terminal)
{
  pkgs,
  version,
  # Where the stack's `.env` is (its passwords and API keys, so never a Nix value).
  directory,
  projectName ? "meelo",
  releases ? import ./releases.nix,
  docker ? "${pkgs.docker}/bin/docker",
  systemctl ? "${pkgs.systemd}/bin/systemctl",
}: let
  inherit (pkgs) lib;

  release =
    releases.${
      version
    } or (throw "dots.meelo: no release ${version} in releases.nix (${lib.concatStringsSep ", " (lib.attrNames releases)})");

  upstream = file: hash:
    pkgs.fetchurl {
      url = "https://raw.githubusercontent.com/Arthi-chaud/Meelo/${version}/${file}";
      inherit hash;
    };

  # What upstream's compose file gets changed by, in one place:
  #  - `restart: "no"` for every service that has a policy. A policy brings a
  #    container back when Docker starts, without the services it depends on
  #    (`depends_on` is compose's, not the daemon's): after a crash or a power cut
  #    the server came back alone and failed for as long as the machine was on
  #    (`Can't reach database server at db:5432`). Here the stack is brought up
  #    and down as one, by hand.
  #  - the `.env` the containers read is the one in `directory`, not one next to
  #    the compose file (which is in the store).
  withRestartPolicy = ["server" "matcher" "meilisearch" "transcoder" "nginx"];
  withEnvFile = ["server" "db"];
  override = pkgs.writeText "meelo-override.yml" (lib.concatStringsSep "\n" (
      ["services:"]
      ++ lib.concatMap (s:
        ["  ${s}:"]
        # A plain string: an indented one (''...'') would lose the leading spaces.
        ++ lib.optional (lib.elem s withRestartPolicy) "    restart: \"no\""
        ++ lib.optionals (lib.elem s withEnvFile) [
          "    env_file: !override"
          "      - ${directory}/.env"
        ]) (lib.unique (withRestartPolicy ++ withEnvFile))
    )
    + "\n");

  deploy = pkgs.runCommand "meelo-${version}" {} ''
    mkdir $out
    cp ${upstream "docker-compose.prod.yml" release.compose} $out/docker-compose.yml
    cp ${upstream "nginx.conf.template" release.nginx} $out/nginx.conf.template
    cp ${override} $out/override.yml
  '';

  compose = pkgs.writeShellScript "meelo-compose" ''
    # The release is the module's: a TAG in the folder's .env (it says `edge`
    # there) loses to one in the environment.
    export TAG=${version}
    exec ${pkgs.docker-compose}/bin/docker-compose \
      --project-name ${projectName} \
      --project-directory ${deploy} \
      --env-file ${lib.escapeShellArg "${directory}/.env"} \
      --file ${deploy}/docker-compose.yml \
      --file ${deploy}/override.yml \
      "$@"
  '';

  status = pkgs.writeShellScript "meelo-status" ''
    # Docker may be socket-activated: ask systemd first, so that opening the
    # menu never starts it.
    ${systemctl} is-active --quiet docker.service || exit 1
    state() { ${docker} inspect --format "$2" "${projectName}-$1-1" 2>/dev/null; }
    # Up is: the server answers its health check, and nginx, which serves it, runs.
    [ "$(state server '{{.State.Status}} {{if .State.Health}}{{.State.Health.Status}}{{end}}')" = "running healthy" ] &&
      [ "$(state nginx '{{.State.Status}}')" = running ]
  '';

  logs = pkgs.writeShellScript "meelo-logs" ''
    ${compose} logs --no-color --timestamps --tail 500 | ${pkgs.less}/bin/less +G
  '';
in {
  inherit deploy compose status logs;
}
