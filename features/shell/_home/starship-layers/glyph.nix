# `glyph "F120"`: the string of a codepoint, given as hex digits without the U+. Its own file so
# that checks/starship-layers.nix tests it directly, with codepoints of its own, instead of
# against whatever symbols defaults.nix happens to hold.
#
# Nix strings have no unicode escape, and a private-use glyph is not safe to paste in a chat, so
# a symbol is written by codepoint and built through JSON, whose escape takes exactly four hex
# digits: a codepoint above FFFF (the Material icons, F0000 and up) is a surrogate pair, and
# five digits after the backslash-u would be read as four and a stray digit.
{lib}: hex: let
  cp = lib.fromHexString hex;
  four = n: lib.fixedWidthString 4 "0" (lib.toHexString n);
  off = cp - 65536;
in
  builtins.fromJSON (
    if cp < 65536
    then ''"\u${four cp}"''
    else ''"\u${four (55296 + off / 1024)}\u${four (56320 + lib.mod off 1024)}"''
  )
