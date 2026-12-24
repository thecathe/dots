# The palette every themed program draws from: base16's sixteen colours, as hex without the `#`.
#
# This is base16 "Gruvbox dark, hard" as the tinted-theming collection has it
# (https://github.com/tinted-theming/schemes, base16/gruvbox-dark-hard.yaml), the scheme stylix
# applied until dots dropped it: the bright tier of gruvbox's accents. base16's roles:
#   base00..base07  backgrounds to foregrounds, darkest first (00 the background, 05 the text)
#   base08 red, 09 orange, 0A yellow, 0B green, 0C aqua, 0D blue, 0E purple, 0F brown
#
# Only the default: a host changes it with `dots.theme.palette` (NixOS; home-manager follows the
# system's), and `name` and `author` are what the generated theme files say they were made from.
# The prompt's own palette (the neutral tier) is ./_starship-palette.nix.
{
  name = "Gruvbox dark, hard";
  author = "Dawid Kurek (dawikur@gmail.com), morhetz (https://github.com/morhetz/gruvbox)";

  base00 = "1d2021";
  base01 = "3c3836";
  base02 = "504945";
  base03 = "665c54";
  base04 = "bdae93";
  base05 = "d5c4a1";
  base06 = "ebdbb2";
  base07 = "fbf1c7";
  base08 = "fb4934";
  base09 = "fe8019";
  base0A = "fabd2f";
  base0B = "b8bb26";
  base0C = "8ec07c";
  base0D = "83a598";
  base0E = "d3869b";
  base0F = "d65d0e";
}
