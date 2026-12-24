# identity: who the machine's dots user is (dots.user), the same options for NixOS
# and home-manager.
{
  features.home.identity = {
    description = "Who the user is (`dots.user`); the name defaults to home-manager's.";
    modules = [
      ./_shared.nix
      ({
        config,
        lib,
        ...
      }: {dots.user.name = lib.mkDefault config.home.username;})
    ];
  };

  features.nixos.identity = {
    description = "Who the machine's dots user is (`dots.user`); the host sets the name (`mkNixos` does).";
    modules = [./_shared.nix];
  };
}
