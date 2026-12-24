# login-sessions: dots.loginSessions, which session GDM starts for each account.
#
# The modules are plain files beside this one (import-tree skips a path with a
# component starting `_`), published by path: a path is also what dedupes a module
# that other features import.
{
  flake.modules.nixos.login-sessions = ./_nixos.nix;
}
