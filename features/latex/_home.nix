{
  config,
  lib,
  pkgs,
  ...
}: {
  config = {
    home.packages = [
      pkgs.tectonic
      (pkgs.texliveSmall.withPackages (ps: [ps.chktex]))
    ];
  };
}
