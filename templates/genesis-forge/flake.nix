{
  description = "Genesis Forge project (an unofficial Nix environment for upstream's Copier template)";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs?ref=nixos-unstable";
  };

  outputs = {nixpkgs, ...}: let
    # Linux only: the library path below is Linux's (torch's CUDA, the GL and
    # X11 libraries pyglet loads). Only x86_64-linux with an NVIDIA GPU has
    # been tried; aarch64-linux is offered on the assumption that it follows.
    systems = [
      "x86_64-linux"
      "aarch64-linux"
    ];

    forAllSystems = f:
      nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
  in {
    devShells = forAllSystems (pkgs: {
      default = pkgs.mkShell {
        # Nix provides the interpreter and tooling. Python packages
        # themselves are managed by uv (pyproject.toml / uv.lock) in a
        # local .venv. copier scaffolds the project (see NIX.md).
        packages = with pkgs; [
          python3
          uv
          ruff
          copier
        ];

        # Make uv use the interpreter above rather than downloading its own
        # (uv's downloaded builds are dynamically linked against paths that
        # don't exist on NixOS).
        UV_PYTHON = pkgs.python3.interpreter;
        UV_PYTHON_DOWNLOADS = "never";

        # The wheels torch and Genesis pull in are not built for NixOS, so the
        # libraries they load at run time have to be found some other way.
        LD_LIBRARY_PATH =
          pkgs.lib.makeLibraryPath (with pkgs; [
            stdenv.cc.cc.lib # libstdc++, libgcc_s, libgomp
            zlib
            libGL # pygel3d, pyglet
            libx11
            libxcb
            libxrender
            libxext
            libxi
            libxinerama
            libxxf86vm
            libxcursor
            libxrandr # pyglet
          ])
          + ":/run/opengl-driver/lib"; # libcuda.so.1 for torch's CUDA

        shellHook = ''
          if [ ! -f "$PWD/pyproject.toml" ]; then
            # An empty project: the files come from Genesis Forge's own
            # template, not from this one.
            echo "No project here yet. Scaffold one from Genesis Forge's template:"
            echo "    copier copy gh:jgillick/genesis-forge ."

          # Test for the interpreter rather than just .venv/, so a
          # half-built or dangling venv is caught too. Editors (and the
          # language server) have nothing to attach to until it exists.
          elif [ ! -x "$PWD/.venv/bin/python" ]; then
            echo "No virtual environment in ./.venv (or it is incomplete)."
            echo "Create it with:"
            echo "    uv sync"

            # nix-direnv *executes* this hook, and direnv can inherit the
            # terminal's stdin -- a bare `read` there would hang every `cd`
            # into the project. direnv sets DIRENV_IN_ENVRC while evaluating
            # .envrc, so only prompt outside it, and only on a tty.
            if [ -z "''${DIRENV_IN_ENVRC:-}" ] && [ -t 0 ]; then
              printf 'Create it now? [y/N] '
              read -r reply
              case "$reply" in
                [yY]*) uv sync ;;
                *) echo "Skipped." ;;
              esac
              unset reply
            else
              echo "Run 'nix develop' for an interactive prompt."
            fi
          fi
        '';
      };
    });
  };
}
