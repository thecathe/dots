# dank-display-profiles: the "Display profiles" submenu of the curated menu (Mod+A, p) and the
# actions its entries run. Built by display-profiles.nix, which gives it the program it calls:
#   DANK_DMS         the dms binary; profiles go through its documented `outputs` IPC
#                    (listProfiles, setProfile, cycleProfile, toggleAuto), not DMS's internal QML state
#
#   menu         print the submenu's entries as JSON (the menu runs this every time it opens)
#   set NAME     switch to the profile NAME and report DMS's answer as a toast
#   cycle        the same, for the next profile
#   auto         toggle DMS's automatic profile selection (DMS refuses manual switches while it is on)
dms=${DANK_DMS:?DANK_DMS is not set}
self=$(readlink -f "$0")

report() { # $1: IPC reply; PROFILE_SET_SUCCESS is the only success shape
  case "$1" in
  PROFILE_SET_SUCCESS:*) "$dms" ipc call toast info "Display profile:${1#PROFILE_SET_SUCCESS:}" >/dev/null ;;
  *) "$dms" ipc call toast error "$1" >/dev/null ;;
  esac
}

case "${1:-}" in
menu)
  # listProfiles prints "No profiles configured" or one line per
  # profile: NAME[ [active,matched]] -> ["DP-1",...]
  list=$("$dms" ipc call outputs listProfiles) || list=
  auto=$("$dms" ipc call outputs status | sed -n 's/^auto: //p') || auto=
  # shellcheck disable=SC2016 # the dollar signs are jq's variables
  printf '%s\n' "$list" | jq -R -s \
    --arg self "$self" --arg dms "$dms" --arg auto "$auto" '
    [split("\n")[] | select(test(" -> \\[")) |
      capture("^(?<name>.*?)(?: \\[(?<flags>[a-z,]+)\\])? -> \\[.*\\]$")] as $p

    # The keys. A profile named for a number of screens ("2 Screens") gets that digit, so the
    # key matches the name whatever order DMS keeps its profiles in. The first profile that names
    # a digit keeps it (a digit that is not followed by a digit or a letter: "4K TV" names no
    # number); every other one ("TV HDMI", or a second "2 ...") takes the lowest digit
    # nobody asked for, in DMS order; past nine there is no key (j/k and Enter still reach it).
    | ($p | map(.name | [match("^[1-9](?![0-9A-Za-z])").string][0])) as $want
    | (reduce range(0; $p | length) as $i ({};
        if $want[$i] != null and (has($want[$i]) | not) then .[$want[$i]] = $i else . end)) as $claimed
    | ($claimed | to_entries | map({key: (.value | tostring), value: .key}) | from_entries) as $named
    | (reduce range(0; $p | length) as $i (
        {keys: [], free: [range(1; 10) | tostring | select(in($claimed) | not)]};
        if $named[$i | tostring] != null then .keys += [$named[$i | tostring]]
        else .keys += [.free[0] // ""] | .free |= .[1:] end) | .keys) as $keys

    | (if ($p | length) == 0 then
        [{key: "d", label: "No display profiles: open Display configuration",
          icon: "display_settings",
          command: [$dms, "ipc", "call", "settings", "openWith", "display_config"]}]
      else
        [{key: "n", label: "Next profile", icon: "sync", command: [$self, "cycle"]},
         {key: "a", label: "Automatic selection: \($auto) (toggle)", icon: "auto_mode",
          command: [$self, "auto"]}]
        + ([$p | to_entries[]
            | ((.value.flags // "") | split(",") | any(. == "active")) as $active
            | {key: $keys[.key],
               label: (.value.name + (if $active then " (active)" else "" end)),
               icon: (if $active then "check_circle" else "monitor" end),
               command: [$self, "set", .value.name]}]
           | sort_by(if .key == "" then 10 else (.key | tonumber) end))
      end)'
  ;;
set)
  report "$("$dms" ipc call outputs setProfile "${2:?profile name}")"
  ;;
cycle)
  report "$("$dms" ipc call outputs cycleProfile)"
  ;;
auto) "$dms" ipc call toast info "$("$dms" ipc call outputs toggleAuto)" >/dev/null ;;
*)
  echo "usage: dank-display-profiles menu|set NAME|cycle|auto" >&2
  exit 2
  ;;
esac
