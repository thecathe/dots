{
  config,
  pkgs,
  lib,
  osConfig ? null,
  ...
}: let
  # GPU Screen Recorder is a NixOS-side opt-in (features/gpu-screen-recorder/_nixos.nix),
  # so the hosts that have it are the ones that get its key binds.
  gpuScreenRecorder = osConfig != null && (osConfig.dots.gpuScreenRecorder.enable or false);

  # The gap between windows, from the one `gaps` line of config.kdl's layout
  # block: niri-move-column judges "full width" as the monitor's width less a gap
  # on each side. Fails the build, not the keybind, if that line ever changes shape.
  niriGaps = let
    found = lib.findFirst (m: m != null) null (map (builtins.match "    gaps ([0-9]+)") (lib.splitString "\n" (builtins.readFile ./config.kdl)));
  in
    if found == null
    then throw "features/niri/_home/niri/config.kdl has no `    gaps N` line; niri-move-column needs it"
    else builtins.head found;

  # Bound to Mod+Shift+Ctrl+arrows/hjkl in config.kdl instead of the plain
  # move-column-to-monitor-* actions: a column moved onto a portrait monitor is
  # maximized there and un-maximized when it leaves (see move-column.sh for why
  # niri can't do that by itself). `niri` is the compositor's own package, so
  # the `niri msg` client and the running compositor are the same version.
  niriMoveColumn = pkgs.writeShellApplication {
    name = "niri-move-column";
    runtimeInputs = [config.wayland.windowManager.niri.package pkgs.jq];
    runtimeEnv.NIRI_GAPS = niriGaps;
    text = builtins.readFile ./move-column.sh;
  };

  # Started by `spawn-at-startup` in config.kdl: turns off the outputs DMS has
  # marked `off`, which a host's own `output` block for them would otherwise
  # shadow (see dms-outputs.sh).
  niriDmsOutputs = import ./dms-outputs.nix {
    inherit pkgs;
    niri = config.wayland.windowManager.niri.package;
  };

  # Bound to Mod+Alt+B in config.kdl: Ctrl+Shift+T for Firefox on the workspace
  # you are on, without the spare window that Mod+B then Ctrl+Shift+T leaves when
  # a whole window was the last thing closed (see firefox-reopen.sh). It presses
  # the keys with dotool, which needs access to /dev/uinput (a host without it
  # gets a notification instead).
  niriFirefoxReopen = import ./firefox-reopen.nix {
    inherit pkgs;
    niri = config.wayland.windowManager.niri.package;
  };

  # Runs for the whole session as the user service below: after the focused window
  # closes, brings the neighbours of the window niri focuses next into view (see
  # close-view.sh for what it does and why niri does not).
  niriCloseView = import ./close-view.nix {
    inherit pkgs;
    niri = config.wayland.windowManager.niri.package;
    gaps = niriGaps;
  };

  # Bound to Mod+Q in config.kdl in place of close-window: the same close, but never in the
  # middle of niri-close-view's focus moves (see close-window.sh).
  niriCloseWindow = import ./close-window.nix {
    inherit pkgs;
    niri = config.wayland.windowManager.niri.package;
  };
in {
  options.dots.niri.enable = lib.mkEnableOption "the niri window manager configuration" // {default = true;};

  options.dots.niri.closeView.enable =
    lib.mkEnableOption "niri-close-view: after the focused window closes, the neighbours of the window niri focuses next are scrolled into view, and the focus stays on it (a listener on niri's event stream, run as a systemd user service)"
    // {default = true;};

  config = lib.mkIf config.dots.niri.enable {
    wayland.windowManager.niri = {
      enable = true;
      package = pkgs.niri;
      extraConfig = lib.mkMerge [
        (builtins.readFile ./config.kdl)
        # A second `binds` block in this file would be an error ("duplicate node"),
        # but binds in an included file are merged into the ones above.
        (lib.mkIf gpuScreenRecorder ''
          include "${./gsr-binds.kdl}"
        '')
        # DMS's display settings GUI applies mode/position/scale/transform live over
        # IPC, but anything it can only express in KDL (the per-output `layout {}`
        # overrides, e.g. a portrait monitor's 100% default column width) goes to
        # ~/.config/niri/dms/outputs.kdl, which niri only reads if it is included.
        # DMS's own "Setup" button would add this line itself, but fails because
        # config.kdl is a read-only store symlink. The path is relative (and has to
        # stay so: DMS greps for the literal `"dms/outputs.kdl"` to decide whether
        # the include exists); niri resolves it against the config's own location,
        # not the symlink target. optional=true since only hosts that run DMS's
        # display GUI have the file.
        #
        # mkAfter puts it below any host `output` block: niri uses the first block
        # that matches an output's name, without merging, so a host's declarative
        # block (e.g. hosts/nixos' DP-1 with VRR) must come first to win over the
        # GUI-generated one.
        (lib.mkAfter ''
          include optional=true "dms/outputs.kdl"
        '')
      ];
    };

    # A user service and not a `spawn-at-startup` line: that runs only when niri starts, so
    # after a rebuild the listener would be missing until the next login (it was, on
    # 2026-11-28), whereas home-manager starts a new or changed service at once, restarts
    # it when its package changes, and the journal keeps what it says. It starts with the
    # graphical session, by which time niri has put NIRI_SOCKET in the manager's
    # environment, and does not start at all in a session that is not niri's.
    systemd.user.services.niri-close-view = lib.mkIf config.dots.niri.closeView.enable {
      Unit = {
        Description = "niri: bring the next focused window's neighbours into view after a close";
        After = ["graphical-session.target"];
        PartOf = ["graphical-session.target"];
        ConditionEnvironment = "NIRI_SOCKET";
        # A crash is retried a few times, then stays failed and visible in
        # `systemctl --user status niri-close-view`.
        StartLimitIntervalSec = 60;
        StartLimitBurst = 5;
      };
      Service = {
        ExecStart = "${niriCloseView}/bin/niri-close-view";
        Restart = "on-failure";
        RestartSec = 2;
      };
      Install.WantedBy = ["graphical-session.target"];
    };

    # programs.alacritty.enable = true; # ~ changed to kitty ~Super+T in the default setting (terminal)~~
    # programs.fuzzel.enable = true; # replaced by DMS's own Spotlight launcher, Mod+Space (see config.kdl)
    programs.swaylock.enable = true; # Super+Alt+L in the default setting (screen locker)
    # programs.waybar = {
    #   enable = true; # launch on startup in the default setting (bar)
    #   settings = {
    #     mainBar = {
    #       height = 30;
    #       spacing = 4;

    #       "modules-left" = ["niri/workspaces"];
    #       "modules-center" = ["niri/window"];
    #       "modules-right" = [
    #         "pulseaudio"
    #         "network"
    #         "backlight"
    #         "battery"
    #         "clock"
    #         "tray"
    #         "custom/power"
    #       ];

    #       "niri/workspaces" = {};
    #       "niri/window" = {
    #         "max-length" = 50;
    #       };

    #       clock = {
    #         "tooltip-format" = "<big>{:%Y %B}</big>\n<tt><small>{calendar}</small></tt>";
    #         "format-alt" = "{:%Y-%m-%d}";
    #       };

    #       tray = {
    #         spacing = 10;
    #       };

    #       backlight = {
    #         format = "{percent}% {icon}";
    #         "format-icons" = ["" "" "" "" "" "" "" "" ""];
    #       };

    #       battery = {
    #         states = {
    #           warning = 30;
    #           critical = 15;
    #         };
    #         format = "{capacity}% {icon}";
    #         "format-charging" = "{capacity}% ";
    #         "format-plugged" = "{capacity}% ";
    #         "format-icons" = ["" "" "" "" ""];
    #       };

    #       network = {
    #         "format-wifi" = "{essid} ({signalStrength}%) ";
    #         "format-ethernet" = "{ipaddr}/{cidr} ";
    #         "format-linked" = "{ifname} (No IP) ";
    #         "format-disconnected" = "Disconnected ⚠";
    #       };

    #       pulseaudio = {
    #         format = "{volume}% {icon} {format_source}";
    #         "format-muted" = " {format_source}";
    #         "format-source" = "{volume}% ";
    #         "format-source-muted" = "";
    #         "format-icons" = {
    #           default = ["" "" ""];
    #         };
    #         "on-click" = "pavucontrol";
    #       };

    #       "custom/power" = {
    #         format = "⏻ ";
    #         tooltip = false;
    #         menu = "on-click";
    #         "menu-file" = "$HOME/.config/waybar/power_menu.xml";
    #         "menu-actions" = {
    #           shutdown = "shutdown";
    #           reboot = "reboot";
    #           suspend = "systemctl suspend";
    #           hibernate = "systemctl hibernate";
    #         };
    #       };
    #     };
    #   };
    # };

    # Referenced by the "custom/power" module above (menu-file). Without this,
    # clicking the power icon throws on the missing file and kills waybar.
    # xdg.configFile."waybar/power_menu.xml".text = ''
    #   <?xml version="1.0" encoding="UTF-8"?>
    #   <interface>
    #     <object class="GtkMenu" id="power-menu">
    #       <child>
    #         <object class="GtkMenuItem" id="shutdown">
    #           <property name="visible">True</property>
    #           <property name="can-focus">False</property>
    #           <property name="label" translatable="yes">Shutdown</property>
    #         </object>
    #       </child>
    #       <child>
    #         <object class="GtkMenuItem" id="reboot">
    #           <property name="visible">True</property>
    #           <property name="can-focus">False</property>
    #           <property name="label" translatable="yes">Reboot</property>
    #         </object>
    #       </child>
    #       <child>
    #         <object class="GtkMenuItem" id="suspend">
    #           <property name="visible">True</property>
    #           <property name="can-focus">False</property>
    #           <property name="label" translatable="yes">Suspend</property>
    #         </object>
    #       </child>
    #       <child>
    #         <object class="GtkMenuItem" id="hibernate">
    #           <property name="visible">True</property>
    #           <property name="can-focus">False</property>
    #           <property name="label" translatable="yes">Hibernate</property>
    #         </object>
    #       </child>
    #     </object>
    #   </interface>
    # '';
    # No notification daemon here on purpose: DMS is the notification server (popups,
    # history behind the bar's bell). A second daemon such as mako is D-Bus-activated
    # by the first notification at login, a few seconds before DMS has claimed
    # org.freedesktop.Notifications, and then keeps the name for the whole session.
    services.polkit-gnome.enable = true; # polkit
    home.packages = [
      pkgs.swaybg # wallpaper
      niriMoveColumn
      niriDmsOutputs
      niriFirefoxReopen
      niriCloseView
      niriCloseWindow
    ];
  };
}
