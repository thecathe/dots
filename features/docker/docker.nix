# docker: Docker, opt-in (membership of the docker group is root-equivalent).
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.nixos.docker = ./_nixos.nix;
}
