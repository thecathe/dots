# How a feature is declared, and how a host chooses it.
#
# A feature's own file (features/<name>/<name>.nix) sets `features.home.<name>` and
# `features.nixos.<name>`: what it is, its modules, and the features it `needs` because
# it reads or sets their options. A bundle (base, desktop, dev) is a feature that is
# mostly `needs`. Every one is published as `dots.features.<class>.<name>`, a module a
# host imports. Importing is the only switch: a machine has what it imports, and adding
# a feature is adding its directory.
#
# The upstream modules a feature configures (DankMaterialShell, nix-gaming) are imported
# by the feature that needs them, from dots' own inputs, so a feature works in a plain
# home-manager or NixOS configuration (checks/features.nix imports each one alone).
{
  config,
  lib,
  ...
}: let
  inherit (lib) mkOption types;

  feature = types.submodule {
    options = {
      description = mkOption {
        type = types.str;
        description = "What importing it adds, for the options reference.";
      };
      modules = mkOption {
        type = types.listOf types.raw;
        default = [];
        description = "Its NixOS or home-manager modules. A path dedupes by itself; an inline module that others import needs a `key`.";
      };
      needs = mkOption {
        type = types.listOf types.str;
        default = [];
        description = "The features of the same class that come with it.";
      };
    };
  };

  # Keyed, so a feature that arrives by several routes is one module.
  publish = class: features: let
    published =
      lib.mapAttrs (name: f: {
        key = "dots-feature-${class}-${name}";
        imports =
          f.modules
          ++ map (need: published.${need} or (throw "features.${class}.${name} needs `${need}`, which is not a ${class} feature")) f.needs;
      })
      features;
  in
    published;
in {
  options.features = lib.genAttrs ["home" "nixos"] (class:
    mkOption {
      type = types.lazyAttrsOf feature;
      default = {};
      description = "The ${class} features, by name.";
    });

  config.flake.features = lib.mapAttrs publish config.features;
}
