# login-sessions: dots.loginSessions, which session GDM starts for each account.
{
  features.nixos.login-sessions = {
    description = "Which session the login screen starts for each account (`dots.loginSessions`); nothing until an account is listed.";
    modules = [./_nixos.nix];
  };
}
