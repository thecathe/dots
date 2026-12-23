# How the niri helpers are wired into a home configuration (evaluation only; the scripts'
# behaviour is checked by niri-firefox-reopen and niri-close-view). The listener was once
# started by a `spawn-at-startup` line, which runs only when niri starts, so after a
# rebuild nothing ran it until the next login, and its check, which runs the script
# against stand-ins, could not notice. This is the check that would have.
{inputs}: let
  system = "x86_64-linux";
  lib = inputs.nixpkgs.lib;
  dots = inputs.self;
  pkgs = import inputs.nixpkgs {
    inherit system;
    config.allowUnfree = true;
  };

  eval = extra:
    inputs.home-manager.lib.homeManagerConfiguration {
      inherit pkgs;
      modules = [
        {
          home.username = "consumer";
          home.homeDirectory = "/home/consumer";
          home.stateVersion = "25.11";
        }
        dots.homeModules.default
        extra
      ];
    };

  on = eval {};
  off = eval {dots.niri.closeView.enable = false;};
  unit = on.config.systemd.user.services.niri-close-view;
  kdl = on.config.wayland.windowManager.niri.extraConfig;
  packageNames = c: map (p: p.name or "") c.config.home.packages;
  hasPackage = c: prefix: lib.any (n: lib.hasPrefix prefix n) (packageNames c);
in {
  niri-wiring =
    assert lib.assertMsg (unit.Install.WantedBy == ["graphical-session.target"])
    "niri-wiring: the close-view listener is not wanted by the graphical session, so nothing starts it";
    assert lib.assertMsg (lib.any (lib.hasSuffix "/bin/niri-close-view") unit.Service.ExecStart)
    "niri-wiring: the close-view service does not run niri-close-view";
    assert lib.assertMsg (unit.Unit.ConditionEnvironment == "NIRI_SOCKET")
    "niri-wiring: the close-view service is not limited to niri sessions (a GNOME session has no NIRI_SOCKET)";
    assert lib.assertMsg (unit.Service.Restart == "on-failure")
    "niri-wiring: the close-view service is not restarted when it fails";
    assert lib.assertMsg (!(lib.hasInfix ''spawn-at-startup "niri-close-view"'' kdl))
    "niri-wiring: niri-close-view is started by a spawn-at-startup line again: that runs only at login, so after a rebuild it would not be running";
    assert lib.assertMsg (!(off.config.systemd.user.services ? niri-close-view))
    "niri-wiring: dots.niri.closeView.enable = false still defines the service";
    assert lib.assertMsg (hasPackage on "niri-close-view" && hasPackage on "niri-firefox-reopen")
    "niri-wiring: niri-close-view or niri-firefox-reopen is not installed";
    assert lib.assertMsg (lib.hasInfix "Mod+Alt+B" kdl && lib.hasInfix ''spawn "niri-firefox-reopen"'' kdl)
    "niri-wiring: the Mod+Alt+B bind for niri-firefox-reopen is missing";
    assert lib.assertMsg (hasPackage on "niri-close-window")
    "niri-wiring: niri-close-window is not installed";
    assert lib.assertMsg (lib.hasInfix ''Mod+Q repeat=false { spawn "niri-close-window"; }'' kdl)
    "niri-wiring: Mod+Q does not run niri-close-window: a second close could land on a neighbour while niri-close-view moves the focus";
      pkgs.writeText "niri-wiring" (builtins.unsafeDiscardStringContext on.activationPackage.drvPath);
}
