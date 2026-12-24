# What flake-parts itself needs: the systems the per-system outputs are built for,
# and the `flake.modules.<class>.<name>` option, where every feature publishes its
# home-manager (`homeManager`) and NixOS (`nixos`) modules.
{inputs, ...}: {
  imports = [inputs.flake-parts.flakeModules.modules];
  systems = ["x86_64-linux"];
}
