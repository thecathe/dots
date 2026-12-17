# Nix environment for Genesis Forge

This folder's `flake.nix` and `.envrc` give a [Genesis Forge](https://github.com/jgillick/genesis-forge)
project a Nix development shell: `python`, `uv`, `ruff` and `copier`, and the library path torch's CUDA and
pyglet need to run on NixOS. It is **unofficial**: not part of, or endorsed by, Genesis Forge. None of its
code is copied here. The project files come from Genesis Forge's own
[Copier](https://copier.readthedocs.io) template, under its own licence (Apache-2.0), and this file is called
`NIX.md` so that it does not collide with the `README.md` that template writes.

## Setup

```
nix flake init -t github:thecathe/dots#genesis-forge   # already done if you are reading this
git init                     # a flake only sees files git knows about
git add flake.nix .envrc
direnv allow                 # or: nix develop
copier copy gh:jgillick/genesis-forge .
uv sync
```

Copier asks four questions (project name, package name, environment class, description), then writes
`environment.py`, `train.py`, `eval.py`, `pyproject.toml`, a `.gitignore` and a `README.md`; that README says
how to train and watch the robot (`uv run ./train.py`, `uv run ./eval.py`). Copier uses the newest release of
the template unless you give `--vcs-ref`.

Afterwards:

- Add `.direnv/` to `.gitignore`: the template's does not cover it.
- Commit `flake.lock` and `uv.lock`; they are what make the environment reproducible.
- `copier update` (with a clean git tree) brings in changes made to Genesis Forge's template since you
  scaffolded the project.

## Notes

- Nix supplies the interpreter, and `UV_PYTHON_DOWNLOADS=never` stops uv fetching its own, which would not
  run on NixOS. It is nixpkgs' `python3` (3.14 when this was written, and the stack ran on it); if a wheel is
  missing for a newer one, name an older interpreter (`python313`) in `flake.nix`.
- `LD_LIBRARY_PATH` in `flake.nix` lists what the wheels load at run time. `/run/opengl-driver/lib` is where
  NixOS keeps the NVIDIA driver's `libcuda.so.1`; on another distribution with Nix the driver is elsewhere.
- Only `x86_64-linux` with an NVIDIA GPU has been tried.
