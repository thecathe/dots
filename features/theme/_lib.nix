# Helpers the theme's modules share.
lib: let
  roles = ["monospace" "sansSerif" "serif" "emoji"];
  sizes = ["applications" "terminal"];
in {
  # The fonts (as in _fonts.nix) with every setting passed through `mk` (lib.mkDefault, ...):
  # one at a time, so that setting one role, or one size, keeps the rest. The names are fixed,
  # not read from `fonts`, so that the result's shape never depends on its values (home-manager's
  # osConfig is a module argument: a shape that depended on it would be infinite recursion).
  fontsAt = mk: fonts:
    lib.genAttrs roles (role: {
      name = mk fonts.${role}.name;
      package = mk fonts.${role}.package;
    })
    // {sizes = lib.genAttrs sizes (size: mk fonts.sizes.${size});};
}
