# The old names of six features, `homeModules.<name>`, for a second user's flake that
# was written when each had a `dots.<name>.enable` switch. They are the modules of the
# features of the same name, with the switch still accepted: `true` does nothing (importing is what turns
# a feature on), and `false`, which can no longer be honoured, is refused with a message.
#
# Delete this file once that flake imports `features.home.*` (devlog dots/dendritic.md,
# pass 3). Nothing else may use these names.
{
  config,
  lib,
  ...
}: {
  flake.homeModules = lib.genAttrs ["flameshot" "globalprotect" "nvim" "repos" "shell" "vscode"] (name: {
    key = "dots-compat-home-${name}";
    # Its own modules, without what it `needs`: that would add the `services` command
    # to a home that imports globalprotect, which never had it from this name.
    imports =
      config.features.home.${name}.modules
      ++ [
        ({
          config,
          options,
          ...
        }: {
          options.dots.${name}.enable = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Deprecated: importing the feature turns it on.";
          };
          config = {
            warnings = lib.optional (options.dots.${name}.enable.highestPrio < (lib.mkOptionDefault null).priority) "dots.${name}.enable is no longer needed: importing the feature turns it on. Import `features.home.${name}` instead of `homeModules.${name}` and delete the line.";
            assertions = [
              {
                assertion = config.dots.${name}.enable;
                message = "dots.${name}.enable = false has no effect any more: leave `homeModules.${name}` out of the imports instead.";
              }
            ];
          };
        })
      ];
  });
}
