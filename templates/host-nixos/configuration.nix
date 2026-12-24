# The machine itself. What is shared comes from dots, by feature;
# add here only what is specific to this machine.
{inputs, ...}: {
  # The system half of the features in home.nix. `base` is boot, the user, networking,
  # sound and everyday tools, so what follows only names this machine.
  imports = with inputs.dots.features.nixos; [base desktop dev];

  networking.hostName = "NEW_HOST";

  time.timeZone = "Europe/London";
  i18n.defaultLocale = "en_GB.UTF-8";

  # The NixOS release this machine was first installed with: it fixes the
  # defaults for stateful data. Leave it as it is after the first install.
  system.stateVersion = "26.05";
}
