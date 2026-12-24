# The features a host imports by name (`features.home.*`, `features.nixos.*`,
# features/flake/feature-imports.nix). Each is imported alone into a plain
# configuration, which must evaluate: a feature that reads another's options without
# naming it in `needs` fails here. The three bundles are imported together as well.
#
# Split into several checks so that no single one holds every evaluation in memory.
{inputs}: let
  system = "x86_64-linux";
  lib = inputs.nixpkgs.lib;
  dots = inputs.self;
  pkgs = import inputs.nixpkgs {
    inherit system;
    config.allowUnfree = true;
  };

  # What a feature leaves to the host.
  hostValues = {
    home = {
      epi = {
        dots.epi = {
          package = pkgs.hello;
          forest = "/home/consumer/forest";
        };
      };
      globalprotect = {dots.globalprotect.portal = "vpn.example.com";};
      rebuild = {
        dots.rebuild = {
          flake = "/home/consumer/hosts";
          dots = "/home/consumer/dots";
          switch = "home-manager";
          target = "consumer";
        };
      };
    };
    nixos = {
      immich = {dots.immich.mediaLocation = "/srv/immich";};
      meelo = {dots.meelo.directory = "/srv/meelo";};
    };
  };

  eval = {
    home = modules:
      (inputs.home-manager.lib.homeManagerConfiguration {
        inherit pkgs;
        modules =
          [
            {
              home.username = "consumer";
              home.homeDirectory = "/home/consumer";
              home.stateVersion = "25.11";
            }
          ]
          ++ modules;
      }).activationPackage.drvPath;
    nixos = modules:
      (lib.nixosSystem {
        inherit system;
        modules =
          [
            # dots.user.name is the host's to set (mkNixos does), and only where declared.
            ({options, ...}: {config = lib.optionalAttrs (options ? dots && options.dots ? user) {dots.user.name = "consumer";};})
            {
              nixpkgs.config.allowUnfree = true;
              system.stateVersion = "25.11";
              fileSystems."/" = {
                device = "/dev/disk/by-label/nixos";
                fsType = "ext4";
              };
              boot.loader.grub.enable = false;
              users.users.consumer.isNormalUser = true;
            }
          ]
          ++ modules;
      }).config.system.build.toplevel.drvPath;
  };

  alone = class: name: eval.${class} [dots.features.${class}.${name} (hostValues.${class}.${name} or {})];
  bundles = ["base" "desktop" "dev"];

  # Checks of at most `size` features each.
  size = 6;
  chunks = xs:
    if xs == []
    then []
    else [(lib.take size xs)] ++ chunks (lib.drop size xs);
  write = name: text: pkgs.writeText name (builtins.unsafeDiscardStringContext text);
  aloneChecks = class:
    lib.listToAttrs (lib.imap1 (i: names: let
        name = "feature-imports-${class}-${toString i}";
      in
        lib.nameValuePair name (write name (lib.concatMapStrings (n: "${n} ${alone class n}\n") names)))
      (chunks (lib.subtractLists bundles (lib.attrNames dots.features.${class}))));
  bundleCheck = class: let
    name = "feature-imports-${class}-bundles";
  in {
    ${name} = write name (eval.${class} (map (b: dots.features.${class}.${b}) bundles));
  };
in
  aloneChecks "home"
  // aloneChecks "nixos"
  // bundleCheck "home"
  // bundleCheck "nixos"
