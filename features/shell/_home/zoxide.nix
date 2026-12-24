{
  config,
  lib,
  ...
}: {
  config = {
    programs.zoxide = {
      enable = true;
      enableZshIntegration = true;
    };
  };
}
