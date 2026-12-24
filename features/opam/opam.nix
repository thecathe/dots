# opam: the opam global switch and the OCaml build tools.
{
  features.home.opam = {
    description = "The opam global switch and the OCaml build tools.";
    modules = [./_home.nix];
  };
}
