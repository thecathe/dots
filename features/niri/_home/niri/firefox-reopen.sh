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
#   4. If a window was opened in step 2, what the keys did shows in one of three ways:
#      a further Firefox window (the closed window came back: the blank one is closed),
#      or a change of the blank window's title (the closed tab went into it: that is what
#      you wanted), or neither. Neither means Firefox had nothing to reopen (it keeps only
#      what was closed since it started, and each press uses one up), so the blank window
#      is closed again, the focus goes back to where it was, and a notification says so:
#      a blank page left behind looks like a bind that does not work.
# The keys go to the focused window, so nothing is pressed unless niri says the
# window meant to receive them is the focused one. Picture-in-Picture and other
# floating Firefox windows are never used or counted.
#
# The keys are pressed no sooner than SETTLE_MS after the bind (not that long after the
# window appeared: opening a window takes most of that time anyway, and a wait on top of
# it was what made the bind slow), so that you have let go of the bind's own Mod and Alt:
# they would otherwise join the chord. A Firefox that was not running needs longer before
# it reads keys (COLD_SETTLE_MS, after its window appeared). All the timings are
# overridable through the environment, which the check does.

settle_ms="${NIRI_FIREFOX_REOPEN_SETTLE_MS:-300}"
cold_settle_ms="${NIRI_FIREFOX_REOPEN_COLD_SETTLE_MS:-1000}"
poll_ms="${NIRI_FIREFOX_REOPEN_POLL_MS:-30}"
open_timeout_ms="${NIRI_FIREFOX_REOPEN_OPEN_TIMEOUT_MS:-10000}"
restore_timeout_ms="${NIRI_FIREFOX_REOPEN_RESTORE_TIMEOUT_MS:-1500}"
# The command that opens a window: what Mod+B runs, unless overridden (a live test of this
# script uses a Firefox of its own, a separate profile, so that no real window is touched).
read -ra firefox_cmd <<<"${NIRI_FIREFOX_REOPEN_FIREFOX:-firefox}"

now_us() { echo "${EPOCHREALTIME/./}"; }
start_us=$(now_us)
ms_sleep() { sleep "$(printf '%d.%03d' $(($1 / 1000)) $(($1 % 1000)))"; }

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
window_title() { niri msg --json windows | jq -r --argjson id "$1" '.[] | select(.id == $id) | .title // ""'; }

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
prev_focus=""
cold=0
if [ -z "$target" ]; then
  known="$(firefox_ids)"
  if [ -z "$known" ]; then cold=1; fi
  prev_focus="$(focused_id)"
  niri msg action spawn -- "${firefox_cmd[@]}" --new-window about:blank
  deadline=$(($(now_us) + open_timeout_ms * 1000))
  while [ -z "$target" ] && [ "$(now_us)" -lt "$deadline" ]; do
    ms_sleep "$poll_ms"
    target="$(new_ids | sed -n 1p)"
  done
  if [ -z "$target" ]; then
    say "Firefox did not open a window" "nothing was pressed"
    exit 1
  fi
  created="$target"
  known="$known"$'\n'"$created"
fi

niri msg action focus-window --id "$target"
if [ "$cold" = 1 ]; then ms_sleep "$cold_settle_ms"; fi
remaining_us=$((settle_ms * 1000 - ($(now_us) - start_us)))
if [ "$remaining_us" -gt 0 ]; then ms_sleep $((remaining_us / 1000)); fi

if [ "$(focused_id)" != "$target" ]; then
  # Once more: the pointer may have crossed another window meanwhile (focus follows it).
  niri msg action focus-window --id "$target"
  ms_sleep "$poll_ms"
  if [ "$(focused_id)" != "$target" ]; then
    say "Firefox is not the focused window" "nothing was pressed"
    exit 1
  fi
fi

# (the blank window's title, to tell a restored tab from nothing; taken just before)
title0=""
if [ -n "$created" ]; then title0="$(window_title "$created")"; fi
if ! printf 'key ctrl+shift+t\n' | dotool; then
  say "Could not press Ctrl+Shift+T" "dotool needs access to /dev/uinput"
  exit 1
fi

# A window opened here. The closed window came back as a window of its own (the blank
# one is spare), or the closed tab went into the blank window (its title changed: a
# restored tab shows the title it had at once, before it loads), or neither, and then
# there was nothing to reopen.
if [ -n "$created" ]; then
  restored=""
  changed=0
  deadline=$(($(now_us) + restore_timeout_ms * 1000))
  while [ -z "$restored" ] && [ "$changed" = 0 ] && [ "$(now_us)" -lt "$deadline" ]; do
    ms_sleep "$poll_ms"
    restored="$(new_ids | sed -n 1p)"
    if [ "$(window_title "$created")" != "$title0" ]; then changed=1; fi
  done
  if [ -n "$restored" ]; then
    niri msg action close-window --id "$created"
    niri msg action focus-window --id "$restored"
  elif [ "$changed" = 0 ]; then
    niri msg action close-window --id "$created"
    if [ -n "$prev_focus" ]; then niri msg action focus-window --id "$prev_focus" || true; fi
    say "Nothing to reopen" "Firefox has no recently closed tab or window"
  fi
fi
