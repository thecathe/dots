# dots cannot see what depends on it. These stand in for consumers; the real
# test of the hosts is `check` in the hosts repo. `formatting` fails if any
# .nix file is not alejandra-formatted (fix with `nix fmt`).
#
# `nix flake check` runs all of these inside one Nix process, whose memory is the
# sum of the evaluations and outgrew 10 GiB on 2026-11-25. `nix run .#check-each`
# runs the same checks one process at a time under a memory ceiling instead.
#
# A feature's own check lives in its directory (features/<name>/), as its
# `perSystem.checks`; these are the ones not yet moved there.
{
  config,
  inputs,
  ...
}: let
  optionsDoc = import ../../lib/options-doc.nix {
    inherit inputs;
    inherit (config) features;
  };
in {
  perSystem = {pkgs, ...}: {
    checks =
      import ../../checks/consumer.nix {inherit inputs;}
      // import ../../checks/features.nix {inherit inputs;}
      // import ../../checks/feature-options.nix {inherit inputs;}
      // import ../../checks/templates.nix {inherit inputs;}
      // import ../../checks/repos.nix {inherit inputs;}
      // import ../../checks/group.nix {inherit inputs;}
      // import ../../checks/services.nix {inherit inputs;}
      // import ../../checks/meelo.nix {inherit inputs;}
      // import ../../checks/starship-layers.nix {inherit inputs;}
      // import ../../checks/niri-dms-outputs.nix {inherit inputs;}
      // import ../../checks/dank-display-profiles.nix {inherit inputs;}
      // import ../../checks/niri-firefox-reopen.nix {inherit inputs;}
      // import ../../checks/niri-close-view.nix {inherit inputs;}
      // import ../../checks/niri-wiring.nix {inherit inputs;}
      // import ../../checks/flameshot-screen.nix {inherit inputs;}
      // import ../../checks/check-each.nix {inherit inputs;}
      // import ../../checks/options-reference.nix {inherit inputs optionsDoc;}
      // import ../../checks/dictation-ctl.nix {inherit inputs;}
      // {
        formatting = pkgs.runCommand "formatting" {} ''
          ${pkgs.alejandra}/bin/alejandra --check --quiet ${inputs.self} && touch $out
        '';
      };
  };
}
