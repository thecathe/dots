# gpu-screen-recorder: GPU Screen Recorder, a ShadowPlay-style recorder with an
# instant-replay buffer and an overlay UI (its key binds are in the niri feature).
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.nixos.gpu-screen-recorder = ./_nixos.nix;
}
