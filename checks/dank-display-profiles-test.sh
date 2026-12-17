#!/usr/bin/env bash
# Behaviour of dank-display-profiles against a stand-in dms: the keys of the
# profile entries (the digit a profile's name starts with, otherwise the lowest free one, in
# DMS's order, shown in key order) and the other entries of the menu.
# Run by checks/dank-display-profiles.nix (dank-display-profiles and jq on PATH); run by hand the same way.
set -u

root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
export STUB_DIR=$root

fails=0
ok() { printf 'ok    %s\n' "$1"; }
bad() {
  printf 'FAIL  %s\n' "$1"
  fails=$((fails + 1))
}
check() { # check NAME CONDITION-COMMAND...
  local name=$1
  shift
  if "$@"; then ok "$name"; else bad "$name"; fi
}

profiles() { # profiles NAME...: DMS's listing of those profiles, the first one active
  local first=1 n
  : >"$root/profiles.txt"
  for n in "$@"; do
    if [ "$first" = 1 ]; then
      echo "$n [active] -> [\"DP-2\",\"DP-1\"]" >>"$root/profiles.txt"
      first=0
    else
      echo "$n -> [\"DP-2\",\"DP-1\"]" >>"$root/profiles.txt"
    fi
  done
}
menu() { dank-display-profiles menu >"$root/menu.json"; }
# keys_are "n a 1 2 3": the keys of the entries, in order ("-" for an entry without one)
keys_are() { test "$(jq -r '[.[] | .key // "-" | if . == "" then "-" else . end] | join(" ")' "$root/menu.json")" = "$1"; }
labels_are() { test "$(jq -r '[.[] | .label] | join("|")' "$root/menu.json")" = "$1"; }
key_of() { jq -r --arg l "$1" '.[] | select(.label | startswith($l)) | .key' "$root/menu.json"; }
command_of() { jq -c --arg l "$1" '.[] | select(.label | startswith($l)) | .command[1:]' "$root/menu.json"; }

# The author's three, in the order DMS keeps them: the keys follow the numbers in the names.
profiles "2 Screens" "1 Screen" "TV HDMI"
menu
check "valid JSON" jq -e 'type == "array"' "$root/menu.json"
check "1 Screen is key 1, 2 Screens key 2, TV HDMI key 3" test \
  "$(key_of "1 Screen") $(key_of "2 Screens") $(key_of "TV HDMI")" = "1 2 3"
check "shown in key order" labels_are \
  "Next profile|Automatic selection: off (toggle)|1 Screen|2 Screens (active)|TV HDMI"
check "keys in order" keys_are "n a 1 2 3"
check "the active profile has the check icon" test \
  "$(jq -r '.[] | select(.label == "2 Screens (active)") | .icon' "$root/menu.json")" = check_circle
check "choosing a profile runs set NAME" test "$(command_of "1 Screen")" = '["set","1 Screen"]'

# The same profiles in the other order: the same keys.
profiles "TV HDMI" "1 Screen" "2 Screens"
menu
check "the other DMS order: the same keys" keys_are "n a 1 2 3"
check "the other DMS order: TV HDMI is still 3" test "$(key_of "TV HDMI")" = 3

# No numbers: DMS's order, from 1.
profiles "Desk" "Laptop only"
menu
check "no numbers in the names: 1 and 2 in DMS's order" test "$(key_of Desk) $(key_of Laptop)" = "1 2"

# A number already taken by an earlier profile: the later one takes the lowest free key.
profiles "2 Screens" "2 Monitors" "TV"
menu
check "two profiles for 2: the first keeps it" test "$(key_of "2 Screens")" = 2
check "two profiles for 2: the second takes the lowest free key" test "$(key_of "2 Monitors")" = 1
check "two profiles for 2: the one without a number takes the next" test "$(key_of TV)" = 3

# Not a single digit: no claim.
profiles "10 Screens" "2 Screens"
menu
check "10 Screens does not claim 1: it takes the lowest free key" test "$(key_of "10 Screens")" = 1
check "2 Screens keeps 2" test "$(key_of "2 Screens")" = 2
profiles "0 Screens" "4K TV" "3 Screens"
menu
check "0 Screens and 4K TV claim neither 0 nor 4" test "$(key_of "3 Screens") $(key_of "0 Screens") $(key_of "4K TV")" = "3 1 2"

# Past nine there is no key, and the entry is last of the profiles.
profiles p1 p2 p3 p4 p5 p6 p7 p8 p9 p10
menu
check "ten profiles: the tenth has no key" test "$(jq -r '.[] | select(.label == "p10") | .key' "$root/menu.json")" = ""
check "ten profiles: it still comes after the ninth" test \
  "$(jq -r '[.[] | .label] | index("p10") - index("p9")' "$root/menu.json")" = 1

# No profiles: the way to Display configuration.
rm "$root/profiles.txt"
menu
check "no profiles: Display configuration only" keys_are "d"
check "no profiles: no profile entries" test "$(jq 'length' "$root/menu.json")" = 1

# Automatic selection on.
profiles "1 Screen" "2 Screens"
echo on >"$root/auto"
menu
check "automatic selection on is shown" test "$(key_of "Automatic selection")" = a
check "automatic selection on: the word" test \
  "$(jq -r '.[] | select(.key == "a") | .label' "$root/menu.json")" = "Automatic selection: on (toggle)"
rm "$root/auto"

# The actions.
: >"$root/calls.log"
dank-display-profiles set "2 Screens"
check "set: the profile is set" grep -q "^setProfile 2 Screens$" "$root/calls.log"
check "set: reported as a toast" grep -q "^toast info Display profile:2 Screens$" "$root/calls.log"
dank-display-profiles cycle
check "cycle: the profile is cycled" grep -q "^cycleProfile$" "$root/calls.log"
dank-display-profiles auto
check "auto: toggled and reported" grep -q "^toggleAuto$" "$root/calls.log"
dank-display-profiles bogus 2>/dev/null
check "unknown command: exit status 2" test $? -eq 2

if [ "$fails" -ne 0 ]; then
  printf '%s check(s) failed\n' "$fails"
  exit 1
fi
echo "all checks passed"
