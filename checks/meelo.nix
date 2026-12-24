# dots.meelo (features/media/_nixos/meelo). Two things:
#
#  - What the module makes of a NixOS configuration, evaluated (nothing built):
#    off unless asked for, a clear refusal without Docker, a unit that nothing
#    starts at boot and a rebuild does not restart, the polkit rule that lets
#    the user switch it without a password, the `meelo` command, and a release
#    that releases.nix does not know is refused.
#  - The files and scripts it generates, built and run against stand-ins for
#    docker and systemctl and a throwaway `.env` (meelo-test.sh): what the
#    compose wrapper resolves to with the real docker-compose, and when the
#    menu's status check says "up". A version bump in releases.nix runs this
#    against the new release's compose file, so it fails there, not on the
#    first start, if upstream added a service or a restart policy.
{inputs}: let
  system = "x86_64-linux";
  lib = inputs.nixpkgs.lib;
  pkgs = inputs.nixpkgs.legacyPackages.${system};
  dots = inputs.self;

  nixos = modules:
    lib.nixosSystem {
      inherit system;
      modules =
        [
          {
            dots.user.name = "consumer";
            # dots.docker puts this user in the docker group, so it has to exist.
            users.users.consumer.isNormalUser = true;
            nixpkgs.config.allowUnfree = true;
            system.stateVersion = "25.11";
            fileSystems."/" = {
              device = "/dev/disk/by-label/nixos";
              fsType = "ext4";
            };
            boot.loader.grub.enable = false;
          }
        ]
        ++ modules;
    };

  enabled = {
    dots.docker.enable = true;
    dots.meelo = {
      enable = true;
      directory = "/mnt/data/Multimedia/Meelo";
    };
  };
  off = (nixos [dots.nixosModules.default]).config;
  on = (nixos [dots.nixosModules.default enabled]).config;
  withoutDocker = (nixos [dots.nixosModules.default {dots.meelo.enable = true;}]).config;

  failedAssertions = c: map (a: a.message) (lib.filter (a: !a.assertion) c.assertions);
  unit = on.systemd.services.meelo;
  entry = on.dots.services.meelo;

  # The pieces, against a throwaway `.env` that says TAG=edge, as the real one does.
  env = pkgs.writeTextDir ".env" ''
    TAG=edge
    PORT=5000
    PUBLIC_URL=http://localhost:5000
    CONFIG_DIR=/config-host
    DATA_DIR=/data-host
    INTERNAL_DATA_DIR=/data
    INTERNAL_CONFIG_DIR=/config
    POSTGRES_USER=dummyuser
    POSTGRES_PASSWORD=dummy
    POSTGRES_DB=dummy
    RABBITMQ_USER=dummy
    RABBITMQ_PASSWORD=dummy
    MEILI_MASTER_KEY=dummy
    API_KEYS=dummy
  '';
  pieces = import ../features/media/_nixos/meelo/package.nix {
    inherit pkgs;
    version = "v3.13.2";
    directory = "${env}";
    docker = "${pkgs.writeShellScript "docker" (builtins.readFile ./meelo-stub-docker.sh)}";
    systemctl = "${pkgs.writeShellScript "systemctl" (builtins.readFile ./meelo-stub-systemctl.sh)}";
  };
in {
  meelo =
    assert lib.assertMsg (!(off.dots.services ? meelo) && !(off.systemd.services ? meelo))
    "meelo: the module does something while dots.meelo.enable is off";
    assert lib.assertMsg (lib.any (m: lib.hasInfix "dots.docker.enable" m) (failedAssertions withoutDocker))
    "meelo: enabling it without Docker is not refused with a message that names dots.docker.enable";
    assert lib.assertMsg (failedAssertions on == [])
    "meelo: enabled with Docker it fails an assertion (${toString (failedAssertions on)})";
    assert lib.assertMsg (unit.wantedBy == [] && unit.serviceConfig.Type == "oneshot" && unit.serviceConfig.RemainAfterExit)
    "meelo: the unit is wanted by something (it must start only when asked), or is not a oneshot that stays active";
    assert lib.assertMsg (!unit.restartIfChanged)
    "meelo: a rebuild that changes the unit would restart a stack in use";
    assert lib.assertMsg (lib.hasInfix "--wait" unit.serviceConfig.ExecStart && lib.hasInfix "--pull never" unit.serviceConfig.ExecStart)
    "meelo: the start does not wait for a healthy stack, or can pull for minutes inside the menu's time limit";
    assert lib.assertMsg (lib.hasSuffix " stop" unit.serviceConfig.ExecStopPost)
    "meelo: nothing stops the containers after a stop or a failed start";
    assert lib.assertMsg (unit.unitConfig.AssertPathExists == "/mnt/data/Multimedia/Meelo/.env" && unit.unitConfig.RequiresMountsFor == "/mnt/data/Multimedia/Meelo")
    "meelo: the unit does not insist on the .env and on the mount that holds it";
    assert lib.assertMsg (entry.unit == "meelo.service" && entry.command == "meelo" && entry.switchTimeout > 300)
    "meelo: the services entry is not the unit, the `meelo` command, with a switch limit above the unit's start limit";
    assert lib.assertMsg (map (a: a.label) entry.actions == ["Open in browser" "Logs" "Pull images"] && (lib.head entry.actions).requiresUp && !(lib.elemAt entry.actions 1).requiresUp)
    "meelo: the menu's actions changed (logs must also work for a stack that failed to start)";
    assert lib.assertMsg (lib.hasInfix "\"meelo.service\"" on.security.polkit.extraConfig)
    "meelo: the user may not start and stop meelo.service without a password";
    assert lib.assertMsg (lib.any (p: lib.getName p == "meelo") on.environment.systemPackages)
    "meelo: the `meelo` command is not installed";
    assert lib.assertMsg (!(builtins.tryEval (nixos [dots.nixosModules.default enabled {dots.meelo.version = "v0.0.0";}]).config.dots.meelo.version).success)
    "meelo: a release releases.nix does not list was accepted";
      pkgs.runCommand "meelo-behaviour" {
        nativeBuildInputs = [pkgs.jq];
        COMPOSE = pieces.compose;
        STATUS = pieces.status;
        DEPLOY = pieces.deploy;
        ENVDIR = env;
        STUB_LOG = "stub.log";
      } ''
        bash ${./meelo-test.sh}
        touch $out
      '';
}
