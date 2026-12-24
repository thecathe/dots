{
  config,
  lib,
  ...
}: let
  # The theme's monospace font (features/theme), or null where this module is used without it
  # (a flake that imports only the shell), which leaves kitty's own default.
  monoFont = lib.attrByPath ["dots" "theme" "fonts" "monospace" "name"] null config;
in {
  imports = [../../../features/checkout/_home.nix];

  # kitty runs draw_title() from this file for `{custom}` in tab_title_template. It is loaded from kitty's
  # config directory, so it cannot live next to the config in the store.

  config = lib.mkIf config.dots.shell.enable {
    xdg.configFile."kitty/tab_bar.py".source = ./kitty-tab-bar.py;

    programs.kitty = lib.mkForce {
      enable = true;
      shellIntegration.enableZshIntegration = true;
      keybindings = {
        "alt+enter" = "launch --cwd=current --location=vsplit";
        "alt+shift+enter" = "launch --cwd=current --location=hsplit";
        # vim-flavoured pane and tab keys, as two prefixes (kitty waits `map_timeout` for the second key):
        #   alt+w  panes, like vim's ctrl+w     alt+g  tabs, like vim's g
        # Not alt+hjkl (nvim mini.move) or ctrl+hjkl/ctrl+w (nvim, readline). Reminders: navi/cheats/kitty.cheat.
        "alt+w>h" = "neighboring_window left";
        "alt+w>j" = "neighboring_window down";
        "alt+w>k" = "neighboring_window up";
        "alt+w>l" = "neighboring_window right";
        "alt+w>shift+h" = "layout_action move_to_screen_edge left";
        "alt+w>shift+j" = "layout_action move_to_screen_edge bottom";
        "alt+w>shift+k" = "layout_action move_to_screen_edge top";
        "alt+w>shift+l" = "layout_action move_to_screen_edge right";
        "alt+w>x" = "move_window_forward";
        "alt+w>r" = "layout_action rotate"; # flips the split's axis, not vim's ctrl+w r
        "alt+w>equal" = "layout_action equalize";
        "alt+w>z" = "layout_action maximize horizontal";
        "alt+w>shift+z" = "layout_action maximize vertical";
        "alt+w>v" = "launch --cwd=current --location=vsplit";
        "alt+w>s" = "launch --cwd=current --location=hsplit";
        "alt+w>c" = "close_window";
        "alt+w>w" = "next_window";
        "alt+w>shift+t" = "detach_window new-tab";
        "alt+w>m" = "detach_window ask"; # also turns a one-pane tab into a pane of another tab
        "alt+w>shift+o" = "detach_window"; # into its own OS window
        "alt+g>t" = "next_tab";
        "alt+g>shift+t" = "previous_tab";
        "alt+g>o" = "detach_tab"; # into its own OS window
        "alt+g>shift+o" = "detach_tab ask"; # into another OS window

        "ctrl+shift+d" = ''
          launch --type=overlay --title='nvim dots' zsh -c 'tmux attach -t dots:0.0 2>/dev/null || tmux new-session -s dots -c ${config.dots.checkout} nvim'
        '';
        # launch --type=overlay --title='nvim dots' zsh -c 'tmux attach -t dots:0.0 2>/dev/null || (tmux new-session -d -s dots -c ~/dots nvim && tmux split-window -v -t dots:0 -c ~/dots && tmux resize-pane -t dots:0.1 -y 2 && tmux attach -t dots)'

        # free up so these can be used for select
        # just use ctrl+tab/ctrl+shift+tab
        "ctrl+shift+left" = "no_op";
        "ctrl+shift+right" = "no_op";
        # stop kitty intercepting these
        "ctrl+shift+up" = "no_op";
        "ctrl+shift+down" = "no_op";
        "ctrl+shift+home" = "no_op";
        "ctrl+shift+end" = "no_op";
      };
      settings =
        {
          ##
          confirm_os_window_close = 0;
          map_timeout = "2.0";
          allow_remote_control = "yes";
          listen_on = "unix:/tmp/kitty-{kitty_pid}";
          ##
          dynamic_background_opacity = true;
          background_opacity = "0.9";
          background_blur = 5;
          ##
          enable_audio_bell = false;
          ##
          enabled_layouts = "splits";
          #      window_padding_width = 5;
          #      window_border_width = "0.2pt";
          ##
          tab_bar_style = "powerline";
          tab_powerline_style = "angled";
          # The default template plus a persistent status marker (kitty-tab-bar.py, installed above as tab_bar.py):
          # working / ready / done / blocked / error. Claude Code stops putting a glyph in the title once the
          # terminal answers its probe for the Program Status Protocol (kitty >= 0.50), and kitty's own
          # {tab.program_status} shows nothing for idle and drops `done` once seen, so the marker is built here.
          tab_title_template = "{fmt.fg.red}{bell_symbol}{activity_symbol}{fmt.fg.tab}{custom}{tab.last_focused_progress_percent}{title}";
          ##
          cursor_trail = 10;
          cursor_trail_decay = "0.1 0.4";
          cursor_blink_interval = "1.0";
          cursor_stop_blinking_after = "0";
        }
        // lib.optionalAttrs (monoFont == "JetBrainsMono Nerd Font Mono") {
          # JetBrains Mono draws `***` as a ligature with a raised middle star, so the
          # stars a password prompt echoes (sudo-rs) shift as the run grows. Draw `*`
          # from the same family's no-ligature twin (installed with it): every other
          # ligature stays, only those containing `*` (`/*`, `**`, `*>`) are lost.
          symbol_map = "U+002A JetBrainsMonoNL Nerd Font Mono";
        };
    };
  };
}
