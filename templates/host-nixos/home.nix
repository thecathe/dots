# The user's home-manager configuration on this machine.
{inputs, ...}: {
  # What this home has of dots, by feature: a feature is there when it is imported, and
  # `dots.features.home` lists them (the options reference says what each adds). `base`
  # is the shell, git, Neovim and the Nix tools; `desktop` the niri desktop; `dev` VS
  # Code, LaTeX and OCaml.
  imports = with inputs.dots.features.home; [base desktop dev];

  home.username = "NEW_USER";
  home.homeDirectory = "/home/NEW_USER";

  # Several of dots' modules and scripts read and write files in a checkout of dots,
  # expected at ~/dots; set dots.checkout if it lives elsewhere.
  # dots.checkout = "/home/NEW_USER/dots";

  # The home-manager release this config was first written for. Leave it as it
  # is; read the home-manager release notes before ever changing it.
  home.stateVersion = "26.05";
}
