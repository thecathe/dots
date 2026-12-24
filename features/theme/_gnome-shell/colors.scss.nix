# stylix's GNOME Shell colours (https://github.com/nix-community/stylix, modules/gnome, MIT): the
# variables gnome-shell's sass reads, from a palette, in place of its own _colors.scss.
p: ''
  // _default-colors.scss

  $accent_color: #${p.base0D};

  $destructive_bg_color: #${p.base08};
  $destructive_fg_color: #${p.base00};
  $destructive_color: #${p.base08};

  $success_bg_color: #${p.base0B};
  $success_fg_color: #${p.base00};
  $success_color: #${p.base0B};

  $warning_bg_color: #${p.base0A};
  $warning_fg_color: #${p.base00};
  $warning_color: #${p.base0A};

  $error_bg_color: #${p.base08};
  $error_fg_color: #${p.base00};
  $error_color: #${p.base08};

  $link_color: #${p.base0D};
  $link_visited_color: transparentize($link_color, 0.4);

  $background_mix_factor: 0%;

  $shadow_color: transparent;
  $text_shadow_color: transparent;

  $border_opacity: .875;
  $focus_border_opacity: .2;

  // _colors.scss

  $base_color: #${p.base01};
  $bg_color: #${p.base00};
  $fg_color: #${p.base05};

  $osd_fg_color: #${p.base05};
  $osd_bg_color: #${p.base01};

  $system_base_color: #${p.base00};
  $system_fg_color: #${p.base05};

  $panel_bg_color: #${p.base01};
  $panel_fg_color: #${p.base05};
  $panel_border_color: transparent;

  $card_bg_color: #${p.base01};
  $card_shadow_color: transparent;
  $card_shadow_border_color: transparent;

  $borders_color: transparentize(#${p.base05}, 0.8);
  $outer_borders_color: transparentize(#${p.base05}, 0.9);

  $osd_borders_color: $borders_color;
  $osd_outer_borders_color: $outer_borders_color;

  $system_bg_color: #${p.base00};
  $system_borders_color: $borders_color;
  $system_insensitive_fg_color: #${p.base05};
  $system_overlay_bg_color: #${p.base01};

  $insensitive_fg_color: #${p.base04};
  $insensitive_bg_color: #${p.base00};
  $insensitive_borders_color: $borders_color;

  $checked_bg_color: #${p.base01};
  $checked_fg_color: #${p.base05};

  $hover_bg_color: #${p.base01};
  $hover_fg_color: #${p.base05};

  $active_bg_color: #${p.base01};
  $active_fg_color: #${p.base05};

  $accent_borders_color: transparentize(#${p.base0D}, 0.5);

  $card_insensitive_fg_color: if($variant =='light', darken($insensitive_fg_color, 5%), lighten($insensitive_fg_color, 9%));

  // Other required variables

  $_base_color_light: #${p.base00}; // Foreground color of screen sharing/recording indicator
  $light_1: #${p.base05}; // Foreground color of the panel in GDM
  $red_4: #${p.base08};
  $orange_4: #${p.base09};
''
