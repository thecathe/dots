# niri-firefox-reopen
#
# Reopens what Firefox closed last (Ctrl+Shift+T) on the workspace you are on,
# without leaving a spare window behind.
#
# Why: Ctrl+Shift+T undoes the last *action*, and Firefox keeps tabs and windows
# apart (SessionWindowUI.restoreLastClosedTabOrWindowOrSession, Firefox 159):
#   - last action a closed tab: the tab is restored into the window you pressed
#     the keys in, and if that window holds only one empty tab, that tab is
#     replaced. Mod+B then Ctrl+Shift+T is already tidy.
#   - last action a closed window (Mod+Q on Firefox, or closing its last tab):
#     the whole window is restored as a new one. Mod+B's window stays too, so
#     there is one more window than wanted.
# Firefox has no command line or D-Bus way to undo a close, and a WebExtension
# (sessions.restore()) would have to be signed, so the keys are pressed for you.
#
# How:
#   1. A tiled Firefox window on this workspace is focused and used as it is
#      (the focused one, else the most recently used).
#   2. Otherwise a window is opened on about:blank (so that a restored tab
#      replaces it: the home page would not be replaced), and used.
#   3. Ctrl+Shift+T is pressed with dotool, which acts through /dev/uinput.
#   4. If a window was opened in step 2 and a further Firefox window shows up
#      (the closed window came back), the blank one is closed. If none does, the
#      tab went into the blank window, and that is what you wanted.
# The keys go to the focused window, so nothing is pressed unless niri says the
# window meant to receive them is the focused one. Picture-in-Picture and other
# floating Firefox windows are never used or counted.
#
# Pressing the keys a moment after the bind (SETTLE) lets you let go of the
# bind's own Ctrl and Alt first: they would otherwise join the chord. A Firefox
# that was not running needs longer before it reads keys (COLD_SETTLE). All the
# timings are overridable through the environment, which the check does.

settle="${NIRI_FIREFOX_REOPEN_SETTLE:-0.4}"
cold_settle="${NIRI_FIREFOX_REOPEN_COLD_SETTLE:-2}"
poll="${NIRI_FIREFOX_REOPEN_POLL:-0.1}"
open_tries="${NIRI_FIREFOX_REOPEN_OPEN_TRIES:-100}"
restore_tries="${NIRI_FIREFOX_REOPEN_RESTORE_TRIES:-20}"

say() {
  echo "niri-firefox-reopen: $1${2:+ ($2)}" >&2
  notify-send --app-name="Reopen in Firefox" "$1" "${2:-}" >/dev/null 2>&1 || true
}

# The ids of Firefox's tiled windows, one per line (app-id "firefox", or the
# Flatpak's "org.mozilla.firefox", as in the Picture-in-Picture window rule).
firefox_ids() {
  niri msg --json windows | jq -r '
    .[] | select((.app_id // "") | test("firefox$")) | select(.is_floating | not) | .id'
}

# Firefox windows that are not in $known.
new_ids() {
  firefox_ids | grep -vxF -f <(printf '%s\n' "$known") || true
}

focused_id() { niri msg --json focused-window | jq -r '.id // empty'; }

ws="$(niri msg --json workspaces | jq -r '.[] | select(.is_focused) | .id')"
if [ -z "$ws" ]; then
  say "No workspace is focused"
  exit 1
fi

# The window to use on this workspace: the focused one, else the most recently focused.
target="$(niri msg --json windows | jq -r --argjson ws "$ws" '
  [ .[] | select((.app_id // "") | test("firefox$")) | select(.is_floating | not)
        | select(.workspace_id == $ws) ]
  | sort_by([(.is_focused | not), -((.focus_timestamp.secs // 0) * 1000000000 + (.focus_timestamp.nanos // 0))])
  | (.[0].id // empty)')"

created=""
known=""
wait_for_keys="$settle"
if [ -z "$target" ]; then
  known="$(firefox_ids)"
  [ -n "$known" ] || wait_for_keys="$cold_settle"
  niri msg action spawn -- firefox --new-window about:blank
  tries=0
  while [ -z "$target" ] && [ "$tries" -lt "$open_tries" ]; do
    sleep "$poll"
    target="$(new_ids | sed -n 1p)"
    tries=$((tries + 1))
  done
  if [ -z "$target" ]; then
    say "Firefox did not open a window" "nothing was pressed"
    exit 1
  fi
  created="$target"
  known="$known"$'\n'"$created"
fi

niri msg action focus-window --id "$target"
sleep "$wait_for_keys"

if [ "$(focused_id)" != "$target" ]; then
  # Once more: the pointer may have crossed another window meanwhile (focus follows it).
  niri msg action focus-window --id "$target"
  sleep "$poll"
  if [ "$(focused_id)" != "$target" ]; then
    say "Firefox is not the focused window" "nothing was pressed"
    exit 1
  fi
fi

if ! printf 'key ctrl+shift+t\n' | dotool; then
  say "Could not press Ctrl+Shift+T" "dotool needs access to /dev/uinput"
  exit 1
fi

# A window opened here, and the closed one came back as a window of its own:
# the blank one is spare. If the closed thing was a tab it is in the blank
# window, and no further window ever shows up.
if [ -n "$created" ]; then
  restored=""
  tries=0
  while [ -z "$restored" ] && [ "$tries" -lt "$restore_tries" ]; do
    sleep "$poll"
    restored="$(new_ids | sed -n 1p)"
    tries=$((tries + 1))
  done
  if [ -n "$restored" ]; then
    niri msg action close-window --id "$created"
    niri msg action focus-window --id "$restored"
  fi
fi
