{
  config,
  lib,
  pkgs,
  ...
}: {
  config = {
    fonts.packages = import ./_fonts.nix pkgs; # ++ builtins.filter lib.attrsets.isDerivation (builtins.attrValues pkgs.nerd-fonts);
  };
}
