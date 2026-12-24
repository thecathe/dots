# The formatter, the tools a consumer runs (`check`, `check-each`) and the
# options reference.
{
  config,
  inputs,
  ...
}: let
  inherit (config) features;
in {
  perSystem = {pkgs, ...}: let
    checkTool = import ../../tools/check/package.nix {inherit pkgs;};
    checkEachTool = import ../../tools/check-each/package.nix {inherit pkgs;};
  in {
    # `nix fmt` formats the repo with alejandra.
    formatter = pkgs.alejandra;

    packages = {
      # The generated reference for the `dots.*` options (lib/options-doc.nix). The
      # GitHub Action in .github/workflows builds it on every push to `main` and
      # publishes the pages to the `options-reference` branch.
      options-reference = (import ../../lib/options-doc.nix {inherit inputs features;}).reference;
      # Evaluates every machine of a flake that consumes dots, against a local dots
      # if given (tools/check/check.sh): `nix run github:thecathe/dots#check -- --help`.
      check = checkTool;
      # Runs every check of this flake in a process of its own under a memory ceiling,
      # one after another (tools/check-each/check-each.sh): `nix run .#check-each`.
      check-each = checkEachTool;
    };

    apps = {
      check = {
        type = "app";
        program = "${checkTool}/bin/check";
        meta.description = "Evaluate every machine of a flake that consumes dots, optionally against a local dots";
      };
      check-each = {
        type = "app";
        program = "${checkEachTool}/bin/check-each";
        meta.description = "Run every check of this flake one at a time, each in its own memory-capped process";
      };
    };
  };
}
