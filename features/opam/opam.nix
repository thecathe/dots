# opam: the opam global switch and the OCaml build tools.
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.homeManager.opam = ./_home.nix;
}
