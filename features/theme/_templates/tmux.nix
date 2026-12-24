# tinted-tmux's base16 template (https://github.com/tinted-theming/tinted-tmux, MIT), filled with a
# palette: the file stylix used to source from tmux.conf.
p: ''
  # Base16 ${p.name}
  # Scheme author: ${p.author}
  # Template author: Tinted Theming: (https://github.com/tinted-theming)

  # default statusbar colors
  set-option -g status-style "fg=#${p.base05},bg=#${p.base00}"

  # default window title colors
  set-window-option -g window-status-style "fg=#${p.base05},bg=#${p.base00}"

  # active window title colors
  set-window-option -g window-status-current-style "fg=#${p.base0A},bg=#${p.base00}"

  # pane border
  set-option -g pane-border-style "fg=#${p.base01}"
  set-option -g pane-active-border-style "fg=#${p.base04}"

  # message text
  set-option -g message-style "fg=#${p.base06},bg=#${p.base01}"

  # pane number display
  set-option -g display-panes-active-colour "#${p.base04}"
  set-option -g display-panes-colour "#${p.base01}"

  # clock
  set-window-option -g clock-mode-colour "#${p.base0D}"

  # copy mode highlight
  set-window-option -g mode-style "fg=#${p.base04},bg=#${p.base01}"

  # bell
  set-window-option -g window-status-bell-style "fg=#${p.base00},bg=#${p.base08}"

  # style for window titles with activity
  set-window-option -g window-status-activity-style "fg=#${p.base05},bg=#${p.base00}"

  # style for command messages
  set-option -g message-command-style "fg=#${p.base06},bg=#${p.base01}"

  # Optional active/inactive pane state
  # BASE16_TMUX_OPTION_ACTIVE is a legacy variable
  if-shell '[ "$TINTED_TMUX_OPTION_ACTIVE" = "1" ] || [ "$BASE16_TMUX_OPTION_ACTIVE" = "1" ]' {
    set-window-option -g window-active-style "fg=#${p.base05},bg=#${p.base00}"
    set-window-option -g window-style "fg=#${p.base05},bg=#${p.base00}"
  }

  # Optional statusbar
  # BASE16_TMUX_OPTION_STATUSBAR is a legacy variable
  if-shell '[ "$TINTED_TMUX_OPTION_STATUSBAR" = "1" ] || [ "$BASE16_TMUX_OPTION_STATUSBAR" = "1" ]' {
    set-option -g status "on"
    set-option -g status-justify "left"
    set-option -g status-left "#[fg=#${p.base05},bg=#${p.base02}] #S #[fg=#${p.base02},bg=#${p.base00},nobold,noitalics,nounderscore]"
    set-option -g status-left-length "80"
    set-option -g status-left-style none
    set-option -g status-right "#[fg=#${p.base01},bg=#${p.base00} nobold, nounderscore, noitalics]#[fg=#${p.base04},bg=#${p.base01}] %Y-%m-%d  %H:%M #[fg=#${p.base05},bg=#${p.base01},nobold,noitalics,nounderscore]#[fg=#${p.base00},bg=#${p.base05}] #h "
    set-option -g status-right-length "80"
    set-option -g status-right-style none
    set-window-option -g window-status-current-format "#[fg=#${p.base00},bg=#${p.base0A},nobold,noitalics,nounderscore]#[fg=#${p.base01},bg=#${p.base0A}] #I #[fg=#${p.base01},bg=#${p.base0A},bold] #W#{?window_zoomed_flag,*Z,} #[fg=#${p.base0A},bg=#${p.base00},nobold,noitalics,nounderscore]"
    set-window-option -g window-status-format "#[fg=#${p.base00},bg=#${p.base01},noitalics]#[fg=#${p.base06},bg=#${p.base01}] #I #[fg=#${p.base06},bg=#${p.base01}] #W#{?window_zoomed_flag,*Z,} #[fg=#${p.base01},bg=#${p.base00},noitalics]"
    set-window-option -g window-status-separator ""
  }

  # vim: set ft=tmux tw=0:
''
