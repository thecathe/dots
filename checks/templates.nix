# Evaluation-only checks that the host templates still produce a working
# machine, so a change to dots' constructors or modules can't silently break
# them, and that the Nix-configuration templates declare a formatter. Only
# derivation paths are computed; nothing is built.
{inputs}: let
  system = "x86_64-linux";
  pkgs = inputs.nixpkgs.legacyPackages.${system};
  lib = inputs.nixpkgs.lib;
  hostLib = import ../lib/hosts.nix {inherit inputs;};

  check = name: drv:
    pkgs.writeText name (builtins.unsafeDiscardStringContext drv.drvPath);

  # A host built from a template gets kitty's terminfo entry in ~/.terminfo
  # (features/terminfo/_home.nix) without being told to. Without it, ssh from
  # kitty into the host garbles the line editor. `files` is the host user's
  # home.file.
  withKittyTerminfo = name: files:
    lib.throwIfNot
    (files ? ".terminfo" && lib.hasSuffix "-terminfo/share/terminfo" (toString files.".terminfo".source))
    "${name}: kitty's terminfo is not installed in ~/.terminfo";

  # On NixOS it is also in the system packages, which is what root sees
  # (features/terminfo/_nixos.nix); ~/.terminfo cannot reach root's own home.
  withSystemKittyTerminfo = name: packages:
    lib.throwIfNot
    (lib.any (p: let s = toString p; in lib.hasInfix "-kitty-" s && lib.hasSuffix "-terminfo" s) packages)
    "${name}: kitty's terminfo is not in the system packages, so root lacks it";

  # Stands in for the hardware-configuration.nix that nixos-generate-config
  # writes on the machine, which a template can't ship.
  hardware = {
    fileSystems."/" = {
      device = "/dev/disk/by-label/nixos";
      fsType = "ext4";
    };
  };

  hostNixos = hostLib.mkNixos {
    user = "NEW_USER";
    modules = [hardware ../templates/host-nixos/configuration.nix];
    home = ../templates/host-nixos/home.nix;
  };

  # The template's own flake.nix, called with this dots.
  hostHome = (import ../templates/host-home/flake.nix).outputs {dots = inputs.self;};
  hostHomeConfig = hostHome.homeConfigurations."NEW_USER@NEW_HOST";

  # The other two Nix-configuration templates' flake.nix, called the same way:
  # host-nixos with this dots, home-manager-user with dots' own nixpkgs and
  # home-manager (it is independent of dots and takes only those two).
  hostNixosFlake = (import ../templates/host-nixos/flake.nix).outputs {dots = inputs.self;};
  homeManagerUserFlake =
    (import ../templates/home-manager-user/flake.nix).outputs
    {inherit (inputs) nixpkgs home-manager;};

  # `nix fmt` does nothing in a flake that declares no `formatter`, and a
  # project made from a template would then be formatted by whatever the
  # editor has, if anything. Each Nix-configuration template declares one, and
  # it is alejandra (the store path of the formatter names it).
  withFormatter = name: outputs:
    lib.throwIfNot
    (lib.hasInfix "-alejandra-" (toString (outputs.formatter.${system} or "")))
    "${name}: it declares no alejandra `formatter`, so `nix fmt` does nothing in a project made from it";
in {
  template-formatters =
    withFormatter "template-host-nixos" hostNixosFlake
    (withFormatter "template-host-home" hostHome
      (withFormatter "template-home-manager-user" homeManagerUserFlake
        (pkgs.writeText "template-formatters-declared" "")));

  template-host-nixos =
    withSystemKittyTerminfo "template-host-nixos" hostNixos.config.environment.systemPackages
    (withKittyTerminfo "template-host-nixos" hostNixos.config.home-manager.users.NEW_USER.home.file
      (check "template-host-nixos-evaluates" hostNixos.config.system.build.toplevel));

  template-host-home =
    withKittyTerminfo "template-host-home" hostHomeConfig.config.home.file
    (check "template-host-home-evaluates" hostHomeConfig.activationPackage);
}
