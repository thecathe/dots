# gpu-screen-recorder: GPU Screen Recorder, a ShadowPlay-style recorder with an
# instant-replay buffer and an overlay UI (its key binds are in the niri feature).
{
  features.nixos.gpu-screen-recorder = {
    description = "GPU Screen Recorder, a ShadowPlay-style recorder with an instant-replay buffer and an overlay UI, which niri binds to Mod+Alt+Z. Installs two setcap wrappers: gsr-kms-server (cap_sys_admin, for promptless capture) and gsr-global-hotkeys (cap_setuid, which only the recorder's own hotkeys use).";
    modules = [./_nixos.nix];
    needs = ["services"];
  };
}
