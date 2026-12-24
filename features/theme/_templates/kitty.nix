# tinted-kitty's base16 template (https://github.com/tinted-theming/tinted-kitty, MIT), filled with a
# palette: the file stylix used to include into kitty.conf, so the same colours land in the same places.
p: ''
  # vim:ft=kitty

  ## name:     base16 ${p.name}
  ## author:   ${p.author}
  ## license:  MIT
  ## upstream: https://github.com/tinted-theming/tinted-kitty
  ## blurb:    ${p.name}

  # Scheme name: base16 ${p.name}
  # Scheme author: ${p.author}
  # Template author: Tinted Theming (https://github.com/tinted-theming/tinted-kitty)

  # The basic colors
  background #${p.base00}
  foreground #${p.base05}
  selection_background #${p.base03}
  selection_foreground #${p.base05}

  # Cursor colors
  cursor #${p.base05}
  cursor_text_color #${p.base00}

  # URL underline color when hovering with mouse
  url_color #${p.base04}

  # Kitty window border colors
  active_border_color #${p.base03}
  inactive_border_color #${p.base01}

  # OS Window titlebar colors
  wayland_titlebar_color #${p.base00}
  macos_titlebar_color #${p.base00}

  # Tab bar colors
  active_tab_background #${p.base00}
  active_tab_foreground #${p.base05}
  inactive_tab_background #${p.base01}
  inactive_tab_foreground #${p.base04}
  tab_bar_background #${p.base01}

  # The 16 terminal colors
  # normal
  color0 #${p.base00}
  color1 #${p.base08}
  color2 #${p.base0B}
  color3 #${p.base0A}
  color4 #${p.base0D}
  color5 #${p.base0E}
  color6 #${p.base0C}
  color7 #${p.base05}

  # bright
  color8 #${p.base02}
  color9 #${p.base08}
  color10 #${p.base0B}
  color11 #${p.base0A}
  color12 #${p.base0D}
  color13 #${p.base0E}
  color14 #${p.base0C}
  color15 #${p.base07}

  # extended base16 colors
  color16 #${p.base09}
  color17 #${p.base0F}
  color18 #${p.base01}
  color19 #${p.base02}
  color20 #${p.base04}
  color21 #${p.base06}
''
