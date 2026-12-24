# Offline voice dictation: press Mod+D, speak, press Mod+D again, and the text is
# typed into the focused window. Everything runs on this machine; nothing is sent
# anywhere.
#
# The pieces:
#   voxtype  the dictation daemon (nixpkgs), built with ONNX support so it can run
#            NVIDIA's Parakeet speech model on the CPU (its default, Whisper, is
#            what you get without it). It records from the default microphone,
#            transcribes, and types the result with dotool (which the nixpkgs
#            package puts on its own PATH, with wtype and wl-clipboard).
#
# Why dotool and not voxtype's first choice, wtype: wtype does not press the keys of
# your layout. It builds a temporary keymap and gives each distinct character in the
# text the next evdev keycode from 1 up, so the 14th and 15th distinct characters
# are keycodes 14 and 15, Backspace and Tab. VS Code (and any Electron app) acts on
# the keycode, so those two characters edit the text instead of being typed: a
# dictated "and still the pain" came out as "andt ll the pa n". (Measured in VS Code
# on 2026-11-07; the 28th distinct character would be Enter.) dotool presses the real
# key of the layout for each character through a uinput virtual keyboard, so it
# behaves like a keyboard in every app. It needs /dev/uinput: on `nixos` the user
# has it only because programs.steam installs Steam's udev rules, so a host without
# that needs its own rule. Without access dotool fails, and the text goes to the
# clipboard instead (wtype is deliberately not a fallback: it would silently
# corrupt the text in VS Code). Characters the layout cannot type, such as "—" or
# "✓", are dropped with a warning; Parakeet v2 writes plain English.
#   the model  models.nix: Parakeet TDT 0.6B v2 (English only), fetched from
#            Hugging Face by hash when a build first needs it.
#   a user service  `voxtype daemon`, started with the graphical session.
#   a niri bind  `voxtype record toggle` on Mod+D. niri binds fire on press only
#            (there is no release trigger), so this is start/stop, not hold to
#            talk. voxtype's own hotkey would give hold to talk but needs the
#            `input` group and a grab on every keyboard, so it is off.
#   a bar indicator  the DMS plugin in ../../dank/_home/dictation-status.nix (installed
#            only where this is enabled): a microphone in the bar that is dim
#            while idle, pulses red while recording, becomes a waveform while the
#            speech is transcribed, and warns when the daemon is down. It runs
#            `voxtype status --follow`, so it needs no setting of its own.
#   continuous sessions  Mod+Shift+D keeps dictating, chunk after chunk, until it is
#            pressed again; Mod+Ctrl+D types what has been said so far and goes on
#            listening (a pause point); Mod+D, pressed during a session, ends it.
#            session.nix and dictation-ctl.sh say how, and why a silent chunk ends
#            the session. Needs the output hook set below (it tells the supervisor
#            that a chunk produced text) and a separator between chunks.
#
# The text goes to whichever window has focus when transcription finishes, so
# keep the target focused. (A VS Code extension that takes text for its own editor
# whatever has focus is a planned later step.)
#
# voxtype's config file is generated from `settings` and installed read-only. The
# daemon never writes it, but `voxtype config set`, `voxtype configure` and
# `voxtype setup model` do: the first two would replace the link with a plain file
# (home-manager then refuses to overwrite it at the next switch), the last fails.
# Change settings here. To try something without touching the managed file, stop
# the service and run `voxtype -c /tmp/try.toml daemon`.
#
# The CPU speed of both model variants and the reasoning behind the defaults are in
# the devlog entry dots/voice-dictation.md.
{
  config,
  lib,
  pkgs,
  ...
}: let
  cfg = config.dots.dictation;

  tomlFormat = pkgs.formats.toml {};
  models = pkgs.callPackage ./models.nix {};

  voxtype = "${cfg.package}/bin/voxtype";

  configFile = tomlFormat.generate "voxtype-config.toml" cfg.settings;

  session = cfg.session;

  # Where the daemon's output hook and dictation-ctl meet, under $XDG_RUNTIME_DIR.
  runtimeSubdir = "dictation";
  ctl = pkgs.callPackage ./session.nix {
    voxtype = cfg.package;
    subdir = runtimeSubdir;
  };
  ctlBin = "${ctl}/bin/dictation-ctl";

  # Run by the daemon just before it types text (and only then: not for silence,
  # not for a cancel), so the supervisor can tell a chunk that produced text from
  # one that did not. voxtype's state is `transcribing` either way.
  typedHook = "${pkgs.coreutils}/bin/mkdir -p \"$XDG_RUNTIME_DIR/${runtimeSubdir}\" && ${pkgs.coreutils}/bin/touch \"$XDG_RUNTIME_DIR/${runtimeSubdir}/typed\"";

  # Added to niri's config the way gsr-binds.kdl is: binds in an included file
  # are merged into the main `binds` block (a second block in config.kdl itself
  # would be an error).
  #   repeat=false  holding the key would otherwise toggle again and again
  # allow-inhibiting is left at its default (true), so a game or remote desktop
  # that asks niri to stop processing shortcuts also stops dictation.
  # With sessions on, Mod+D goes through dictation-ctl, which does exactly what
  # `voxtype record toggle` does unless a session is running (then it ends it).
  bindLine = key: title: argv: ''${key} repeat=false hotkey-overlay-title="${title}" { spawn ${lib.concatMapStringsSep " " (a: ''"${a}"'') argv}; }'';
  binds =
    [
      (bindLine cfg.bind "Dictation: start/stop" (
        if session.enable
        then [ctlBin "dictate"]
        else [voxtype "record" "toggle"]
      ))
    ]
    ++ lib.optionals session.enable [
      (bindLine session.bind "Dictation: continuous session on/off" [ctlBin "session"])
      (bindLine session.commitBind "Dictation: type what I have said, keep listening" [ctlBin "commit"])
    ];
  bindsFile = pkgs.writeText "dictation-binds.kdl" ''
    // Voice dictation (features/dictation/_home). Start/stop dictating into the
    // focused window.
    binds {
    ${lib.concatMapStringsSep "\n" (l: "    " + l) binds}
    }
  '';

  logLines = import ./log-lines.nix;

  # Follows the daemon's log and raises a notification when a dictation did not
  # reach the window. voxtype itself says nothing about where text went: its
  # "Transcribed" popup appears for typed and copied text alike, and when every
  # method fails it only logs an error. The lines it reacts to are in log-lines.nix.
  # The unit to follow is the first argument, so a copy under another name can be
  # tested. It matches on _SYSTEMD_USER_UNIT, the unit's own processes, and not on
  # `journalctl --unit`: that also returns systemd's "Started ..." message about the
  # unit, which carries the unit's whole command line.
  noticeScript = pkgs.writeShellScript "voxtype-fallback-notice" ''
    export PATH=${lib.makeBinPath [pkgs.systemd pkgs.libnotify]}
    set -o pipefail
    journalctl --user --follow --lines 0 --output cat "_SYSTEMD_USER_UNIT=''${1:-voxtype.service}" \
      | while IFS= read -r line; do
          case $line in
            *${lib.escapeShellArg logLines.clipboard.text}*)
              notify-send --app-name Dictation --icon edit-paste \
                "Your dictation is on the clipboard" \
                "It was not typed into the window. Paste it with Ctrl+V."
              ;;
            *${lib.escapeShellArg logLines.failed.text}*)
              notify-send --app-name Dictation --icon dialog-error --urgency critical \
                "Your dictation was lost" \
                "It could neither be typed nor copied. See: journalctl --user -u voxtype"
              ;;
          esac
        done
  '';
in {
  options.dots.dictation = {
    enable = lib.mkEnableOption "offline voice dictation (voxtype with a Parakeet model)";

    notifyOnFallback = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Show a notification when a dictation could not be typed and went to the
        clipboard instead ("paste it with Ctrl+V"), and a critical one when it was
        lost altogether. This needs the extra user service voxtype-fallback-notice,
        which watches the daemon's log. With `output.mode` set to something other
        than "type" there is no fallback, and the service is not created.
      '';
    };

    package = lib.mkOption {
      type = lib.types.package;
      # nixpkgs 177d054's voxtype does not list two system libraries its crates
      # use: oniguruma (`onig_sys` is told to use the system one,
      # RUSTONIG_SYSTEM_LIBONIG, but is not given it: "Unable to find oniguruma in
      # pkg-config") and sqlite (`libsqlite3-sys` is not bundled: "cannot find
      # -lsqlite3" at link time). Drop the overrideAttrs once nixpkgs lists them.
      default =
        (pkgs.voxtype.override {onnxSupport = true;}).overrideAttrs
        (old: {buildInputs = old.buildInputs ++ [pkgs.oniguruma pkgs.sqlite];});
      defaultText = lib.literalExpression "pkgs.voxtype.override { onnxSupport = true; }, plus oniguruma and sqlite";
      description = ''
        The voxtype package. It has to be built with ONNX support, or the
        Parakeet engine is missing.
      '';
    };

    model = lib.mkOption {
      type = lib.types.enum (builtins.attrNames models);
      default = "v2-int8";
      description = ''
        Which Parakeet model directory to use (see models.nix): `v2-int8` is the
        8-bit quantised model, `v2` the full-precision one. On the CPU they are as
        fast and gave the same text, but `v2` needs over twice the memory.
      '';
    };

    bind = lib.mkOption {
      type = lib.types.str;
      default = "Mod+D";
      example = "Mod+Alt+D";
      description = ''
        The niri key that starts and stops dictation. Takes effect on hosts that
        use dots' niri module.
      '';
    };

    keyboardLayout = lib.mkOption {
      type = lib.types.str;
      default = "gb";
      example = "us";
      description = ''
        The XKB layout of the keyboard, which dotool needs in order to press the
        right keys for each character. It has to match the layout niri uses (the
        `xkb { layout }` setting in niri's config.kdl, "gb" there): dotool does
        not follow a layout change made while it runs.
      '';
    };

    typeDelayMs = lib.mkOption {
      type = lib.types.nullOr (lib.types.ints.between 1 100);
      default = 1;
      example = 4;
      description = ''
        How long dotool waits per character, in milliseconds, between and during key
        presses (voxtype's `output.type_delay_ms`, which sets dotool's `typedelay`
        and `typehold`). dotool's own defaults are 2 and 8 ms, about 10 ms a
        character or 100 characters a second; 1 makes it about 2 ms a character, five
        times faster. That matters because the daemon cannot record while it types, so
        typing is the larger part of the gap after a long dictation (32 s for 3,000
        characters at the default speed). The risk is an application that loses or
        reorders keys when they come that fast; Electron apps such as VS Code are the
        likeliest, and only a live test shows it (see the devlog entry). Raise it if
        text arrives damaged. `null` keeps dotool's defaults.
      '';
    };

    separator = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = " ";
      description = ''
        Text typed after every dictation (voxtype's `output.append_text`). Without it
        a dictation is glued to the next one ("...market.Then..."). voxtype has no
        way to add it for continuous sessions only, so it applies to every dictation,
        plain Mod+D ones included. `null` leaves voxtype's default (nothing).
      '';
    };

    session = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Continuous dictation: a key that keeps dictating, chunk after chunk, until
          pressed again, and a key that types what has been said so far and goes on
          listening (see dictation-ctl.sh). Mod+D then goes through the same script,
          so that pressing it during a session ends the session; outside one it does
          exactly what `voxtype record toggle` does. This takes over voxtype's
          `output.pre_output_command` (the supervisor learns from it that a chunk
          produced text), so a host that sets its own has to turn this off.
        '';
      };

      bind = lib.mkOption {
        type = lib.types.str;
        default = "Mod+Shift+D";
        description = "The niri key that starts a continuous session, or ends the running one.";
      };

      commitBind = lib.mkOption {
        type = lib.types.str;
        default = "Mod+Ctrl+D";
        description = ''
          The niri key that stops the current recording, so that what has been said
          so far is typed, without ending a session: the next chunk starts as soon as
          the typing is done. It is a pause point, for cutting a long dictation at a
          natural break instead of in the middle of a sentence at the length limit.
        '';
      };
    };

    settings = lib.mkOption {
      type = tomlFormat.type;
      default = {};
      example = {
        text.spoken_punctuation = true;
      };
      description = ''
        voxtype's config.toml, as an attribute set. Only what differs from
        voxtype's own defaults needs to be here; the defaults set by this module
        can be replaced with a plain assignment.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    dots.dictation.settings = {
      engine = lib.mkDefault "parakeet";
      parakeet = {
        model = lib.mkDefault "${models.${cfg.model}}";
        # The directory is detected as a TDT model by looking for the
        # full-precision file names, which the int8 variant does not have.
        model_type = lib.mkDefault "tdt";
        # Keep the model in memory between dictations. Loading it for each
        # recording would add a delay before the first word is heard.
        on_demand_loading = lib.mkDefault false;
      };
      # voxtype's own default is on, and would grab every keyboard to watch for
      # its key. The niri bind owns the key.
      hotkey.enabled = lib.mkDefault false;
      # See the top of this file for why dotool, and why not wtype as a fallback.
      output =
        {
          driver_order = lib.mkDefault ["dotool" "clipboard"];
          dotool_xkb_layout = lib.mkDefault cfg.keyboardLayout;
        }
        // lib.optionalAttrs (cfg.separator != null) {
          append_text = lib.mkDefault cfg.separator;
        }
        // lib.optionalAttrs (cfg.typeDelayMs != null) {
          type_delay_ms = lib.mkDefault cfg.typeDelayMs;
        }
        # No mkDefault: two different hooks cannot both run, and a host's own hook
        # would silently stop sessions from continuing, so a clash fails the build.
        // lib.optionalAttrs session.enable {
          pre_output_command = typedHook;
        };
      # With a toggle bind and no window of its own, a short sound on start, stop
      # and finish is the only sign that anything happened.
      audio.feedback.enabled = lib.mkDefault true;
      # How long one recording may run before voxtype stops it and types what it has.
      # voxtype's own limit is 60 s. 3 minutes is safe on this CPU: the model reads the
      # whole recording in one pass, and 180 s took 16 s and 2.8 GB at peak (360 s took
      # 57 s and 5.3 GB: the cost grows faster than the length), with the text complete
      # and in order. The cost of a longer limit is on the other side: the daemon cannot
      # record while it transcribes and types, so a recording cut at the limit leaves
      # about a fifth of its own length (typing is the larger part) in which nothing is
      # heard. See the devlog entry dots/voice-dictation.md, "Continuous dictation".
      audio.max_duration_secs = lib.mkDefault 180;
      # voxtype's recording overlay is on by default, but this build ships only
      # the Quickshell frontend's binary, not the QML it needs: the daemon starts
      # it, it exits at once, and after three tries voxtype logs an ERROR and gives
      # up (the daemon itself carries on). Off, it is not started at all.
      osd.enabled = lib.mkDefault false;
    };

    home.packages = [cfg.package];

    xdg.configFile."voxtype/config.toml".source = configFile;

    systemd.user.services.voxtype = {
      Unit = {
        Description = "voxtype: offline voice dictation";
        After = ["graphical-session.target"];
        PartOf = ["graphical-session.target"];
        # The config is read once at start; a changed file means a new store
        # path, which would otherwise leave the old daemon running on the old one.
        X-Restart-Triggers = [configFile];
        # A bad config or a missing model makes the daemon exit at once. Retry a
        # few times, then stay failed (visible in `systemctl --user status`)
        # instead of loading the model every 5 s forever.
        StartLimitIntervalSec = 60;
        StartLimitBurst = 5;
      };
      Service = {
        ExecStart = "${voxtype} daemon";
        Restart = "on-failure";
        RestartSec = 5;
      };
      Install.WantedBy = ["graphical-session.target"];
    };

    # Started by dictation-ctl on a key press, never at login: no Install section.
    # Restarting or stopping the daemon (a new config, a rebuild) ends the session.
    systemd.user.services.voxtype-session = lib.mkIf session.enable {
      Unit = {
        Description = "voxtype: continuous dictation session";
        After = ["voxtype.service"];
        PartOf = ["voxtype.service"];
      };
      Service = {
        ExecStart = "${ctlBin} supervise";
        # The supervisor removes its marker when it is stopped, but not when it is
        # killed outright; a marker left behind would make the next Mod+D only clear it.
        ExecStopPost = "${pkgs.coreutils}/bin/rm -f %t/${runtimeSubdir}/session";
      };
    };

    systemd.user.services.voxtype-fallback-notice = lib.mkIf (cfg.notifyOnFallback && (cfg.settings.output.mode or "type") == "type") {
      Unit = {
        Description = "voxtype: say when a dictation went to the clipboard";
        After = ["graphical-session.target"];
        PartOf = ["graphical-session.target"];
      };
      Service = {
        ExecStart = "${noticeScript} voxtype.service";
        # journalctl only ends if the journal does; start following again.
        Restart = "always";
        RestartSec = 5;
      };
      Install.WantedBy = ["graphical-session.target"];
    };

    wayland.windowManager.niri.extraConfig = ''
      include "${bindsFile}"
    '';
  };
}
