# The project templates (`nix flake init -t github:thecathe/dots#<name>`), one
# directory each under templates/.
{
  flake.templates = {
    ocaml = {
      path = ../../templates/ocaml;
      description = "OCaml project with opam, dune and direnv";
    };
    rocq = {
      path = ../../templates/rocq;
      description = "Rocq (Coq) project with opam, dune and direnv, extending the OCaml template";
    };
    erlang = {
      path = ../../templates/erlang;
      description = "Erlang/OTP project with rebar3 and direnv";
    };
    go = {
      path = ../../templates/go;
      description = "Go project with gopls, gotools and direnv";
    };
    haskell = {
      path = ../../templates/haskell;
      description = "Haskell project with cabal, GHC, haskell-language-server and direnv";
    };
    python = {
      path = ../../templates/python;
      description = "Python project with uv, pyproject.toml, ruff and direnv";
    };
    genesis-forge = {
      path = ../../templates/genesis-forge;
      description = "Genesis Forge (robot RL) environment with uv, ruff, copier, the CUDA/GL library path and direnv, for upstream's Copier template (unofficial)";
    };
    java = {
      path = ../../templates/java;
      description = "Java project with a plain JDK (javac), jdtls and direnv";
    };
    java-gradle = {
      path = ../../templates/java-gradle;
      description = "Java project with Gradle (Kotlin DSL), JUnit 5, jdtls and direnv, extending the Java template";
    };
    latex = {
      path = ../../templates/latex;
      description = "LaTeX project with Tectonic and direnv";
    };
    latex-texlive = {
      path = ../../templates/latex-texlive;
      description = "LaTeX project needing real texlive (packages outside Tectonic's bundle, LuaTeX, etc.) and direnv";
    };
    host-nixos = {
      path = ../../templates/host-nixos;
      description = "A NixOS machine built on dots (dots.lib.mkNixos), for a hosts repo";
    };
    host-home = {
      path = ../../templates/host-home;
      description = "A non-NixOS machine's standalone home-manager config built on dots (dots.lib.mkHome), for a hosts repo";
    };
    kitty = {
      path = ../../templates/kitty;
      description = "A kitty session (nvim above a shell) that opens in the project it is placed in";
    };
    home-manager-user = {
      path = ../../templates/home-manager-user;
      description = "Standalone home-manager flake for a new user on a shared NixOS host (e.g. nixos-laptop), independent of this repo's nixosConfigurations";
    };
  };
}
