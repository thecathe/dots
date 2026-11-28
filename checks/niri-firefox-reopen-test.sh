#!/usr/bin/env bash
# Behaviour of niri-firefox-reopen against stand-ins for niri, dotool and notify-send
# (checks/niri-firefox-reopen-stub.sh): which Firefox window it uses, when it opens
# one, when it closes the one it opened, and the cases where it must press nothing.
# Run by checks/niri-firefox-reopen.nix (niri-firefox-reopen and jq on PATH); run by
# hand the same way.
set -u

root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
export STUB_DIR=$root/stub
export NIRI_FIREFOX_REOPEN_SETTLE_MS=0 NIRI_FIREFOX_REOPEN_COLD_SETTLE_MS=0 NIRI_FIREFOX_REOPEN_POLL_MS=0
export NIRI_FIREFOX_REOPEN_OPEN_TIMEOUT_MS=300 NIRI_FIREFOX_REOPEN_RESTORE_TIMEOUT_MS=150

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

# Workspace 3 is the one being looked at; workspace 5 is another one.
workspaces='[
  {"id": 3, "idx": 2, "output": "DP-1", "is_active": true,  "is_focused": true},
  {"id": 5, "idx": 4, "output": "DP-1", "is_active": false, "is_focused": false}
]'

# win ID APP WORKSPACE FLOATING TIMESTAMP-SECS(or null)
win() {
  jq -n --argjson id "$1" --arg app "$2" --argjson ws "$3" --argjson fl "$4" --argjson ts "$5" '{
    id: $id, app_id: $app, title: "t", workspace_id: $ws, is_focused: false,
    is_floating: $fl, pid: 1,
    focus_timestamp: (if $ts == null then null else {secs: $ts, nanos: 0} end)}'
}

# setup WINDOW-JSON... : a fresh stub directory, kitty 16 focused on workspace 3.
setup() {
  rm -rf "$STUB_DIR"
  mkdir -p "$STUB_DIR"
  echo "$workspaces" >"$STUB_DIR/workspaces.json"
  { win 16 kitty 3 false 900 && for w in "$@"; do printf '%s\n' "$w"; done; } | jq -s '.' >"$STUB_DIR/windows.json"
  echo 16 >"$STUB_DIR/focused"
}

run() { niri-firefox-reopen >"$root/out" 2>&1; }
calls() { cat "$STUB_DIR/calls.log" 2>/dev/null || true; }
keys() { cat "$STUB_DIR/keys.log" 2>/dev/null || true; }
notified() { [ -s "$STUB_DIR/notify.log" ]; }
window_ids() { jq -r '[.[].id] | sort | join(",")' "$STUB_DIR/windows.json"; }
# (a condition made of several tests has to be one command: `check NAME [ a ] && [ b ]` would only
# hand the first to check)
started_and_pressed() { [ "$(calls)" = "$(printf 'spawn -- firefox --new-window about:blank\nfocus-window 100')" ] && [ "$(keys)" = "key ctrl+shift+t" ]; }
failed_and_idle() { [ "$rc" != 0 ] && [ -z "$(calls)" ] && [ -z "$(keys)" ]; }

ff_other_ws=$(win 30 firefox 5 false 100)
ff_other_ws2=$(win 31 firefox 5 false 200)

# 1. A Firefox window on this workspace is used as it is: nothing opened, nothing closed.
setup "$(win 20 firefox 3 false 100)" "$(win 21 firefox 3 false 300)" "$ff_other_ws"
run
rc=$?
check "uses a window here: exit 0" [ "$rc" = 0 ]
check "uses a window here: the most recently used one, nothing opened or closed" \
  [ "$(calls)" = "focus-window 21" ]
check "uses a window here: Ctrl+Shift+T pressed once" [ "$(keys)" = "key ctrl+shift+t" ]

# 2. The focused Firefox window is preferred to a more recently used one.
setup "$(win 20 firefox 3 false 500)" "$(win 21 firefox 3 false 300)"
echo 21 >"$STUB_DIR/focused"
jq 'map(if .id == 21 then .is_focused = true else . end)' "$STUB_DIR/windows.json" >"$root/w" && mv "$root/w" "$STUB_DIR/windows.json"
run
check "prefers the focused Firefox window" [ "$(calls)" = "focus-window 21" ]

# 3. A window that was never focused (null timestamp) does not break the choice.
setup "$(win 20 firefox 3 false null)"
run
check "a never-focused window is usable" [ "$(calls)" = "focus-window 20" ]

# 4. The Flatpak's app id counts as Firefox.
setup "$(win 20 org.mozilla.firefox 3 false 100)"
run
check "the Flatpak Firefox counts" [ "$(calls)" = "focus-window 20" ]

# 5. None here, the last thing closed was a tab: one blank window is opened and used, and
#    kept (the tab went into it, which shows in its title, and no further window shows up).
setup "$ff_other_ws" "$ff_other_ws2"
touch "$STUB_DIR/spawn-opens"
echo tab >"$STUB_DIR/restore"
run
rc=$?
check "tab case: exit 0" [ "$rc" = 0 ]
check "tab case: opens one blank window, focuses it, closes nothing" \
  [ "$(calls)" = "$(printf 'spawn -- firefox --new-window about:blank\nfocus-window 100')" ]
check "tab case: Ctrl+Shift+T pressed once" [ "$(keys)" = "key ctrl+shift+t" ]
check "tab case: the blank window stays, the others are untouched" [ "$(window_ids)" = "16,30,31,100" ]

# 6. None here, the last thing closed was a window: it comes back as a window of its own,
#    so the blank one is closed and the restored one focused.
setup "$ff_other_ws" "$ff_other_ws2"
touch "$STUB_DIR/spawn-opens"
echo window >"$STUB_DIR/restore"
run
rc=$?
check "window case: exit 0" [ "$rc" = 0 ]
check "window case: closes the blank window (and only it), focuses the restored one" \
  [ "$(calls)" = "$(printf 'spawn -- firefox --new-window about:blank\nfocus-window 100\nclose-window 100\nfocus-window 101')" ]
check "window case: the restored window is left, the other workspace's are untouched" \
  [ "$(window_ids)" = "16,30,31,101" ]

# 6b. None here, and Firefox has nothing to reopen (the keys did nothing): the blank window it
#     opened is closed again, the focus goes back to what had it, and it says so. Nothing else
#     is touched. (It used to leave the blank page, which looks like a bind that does not work.)
setup "$ff_other_ws" "$ff_other_ws2"
touch "$STUB_DIR/spawn-opens"
run
rc=$?
check "nothing to reopen: exit 0" [ "$rc" = 0 ]
check "nothing to reopen: closes the blank window and gives the focus back" \
  [ "$(calls)" = "$(printf 'spawn -- firefox --new-window about:blank\nfocus-window 100\nclose-window 100\nfocus-window 16')" ]
check "nothing to reopen: says so" notified
check "nothing to reopen: only the blank window is gone" [ "$(window_ids)" = "16,30,31" ]

# 7. Firefox is not running at all: it is started, and the keys are pressed in its window.
setup
touch "$STUB_DIR/spawn-opens"
echo tab >"$STUB_DIR/restore"
run
rc=$?
check "not running: exit 0" [ "$rc" = 0 ]
check "not running: started and pressed" started_and_pressed

# 8. A floating Firefox window (Picture-in-Picture) is neither used nor counted as the
#    restored window.
setup "$(win 40 firefox 3 true 800)" "$ff_other_ws"
touch "$STUB_DIR/spawn-opens"
echo tab >"$STUB_DIR/restore"
run
check "Picture-in-Picture here is not used: a window is opened" \
  [ "$(calls)" = "$(printf 'spawn -- firefox --new-window about:blank\nfocus-window 100')" ]
check "Picture-in-Picture here is not closed or counted" [ "$(window_ids)" = "16,30,40,100" ]

# 9. No window ever appears: nothing pressed, a notification, a failure.
setup "$ff_other_ws"
run
rc=$?
check "no window appears: fails" [ "$rc" != 0 ]
check "no window appears: presses nothing" [ -z "$(keys)" ]
check "no window appears: says so" notified

# 10. The focus is taken elsewhere (focus-follows-mouse): nothing is pressed into the
#     wrong window, and nothing is closed.
setup "$ff_other_ws"
touch "$STUB_DIR/spawn-opens" "$STUB_DIR/focus-blocked"
run
rc=$?
check "focus lost: fails" [ "$rc" != 0 ]
check "focus lost: presses nothing" [ -z "$(keys)" ]
check "focus lost: says so" notified
check "focus lost: closes nothing" bash -c '! grep -q close-window "$STUB_DIR/calls.log"'

# 11. dotool cannot press the keys (no /dev/uinput): a notification, a failure, and the
#     window that was opened stays for the user to use or close.
setup "$ff_other_ws"
touch "$STUB_DIR/spawn-opens" "$STUB_DIR/fail-dotool"
echo window >"$STUB_DIR/restore"
run
rc=$?
check "dotool fails: fails" [ "$rc" != 0 ]
check "dotool fails: says so" notified
check "dotool fails: closes nothing" bash -c '! grep -q close-window "$STUB_DIR/calls.log"'

# 12. No focused workspace: nothing is done.
setup "$ff_other_ws"
echo '[{"id": 3, "idx": 2, "output": "DP-1", "is_active": false, "is_focused": false}]' >"$STUB_DIR/workspaces.json"
run
rc=$?
check "no focused workspace: fails, does nothing" failed_and_idle

# 13. Timing. The wait before the keys is a minimum since the bind, not an addition to the
#     time a window takes to open (adding it made the bind slow).
ms_now() { echo $((${EPOCHREALTIME/./} / 1000)); }
timed_run() { # timed_run VAR=value...: runs the script with those, leaves elapsed_ms and rc
  local t0
  t0=$(ms_now)
  env "$@" niri-firefox-reopen >"$root/out" 2>&1
  rc=$?
  elapsed_ms=$(($(ms_now) - t0))
}
between() { [ "$elapsed_ms" -ge "$1" ] && [ "$elapsed_ms" -le "$2" ]; }

setup "$(win 20 firefox 3 false 100)"
timed_run NIRI_FIREFOX_REOPEN_SETTLE_MS=500
check "a window here: the keys wait until 500 ms after the bind" [ "$elapsed_ms" -ge 450 ]
check "a window here: and are pressed" [ "$(keys)" = "key ctrl+shift+t" ]

setup "$ff_other_ws"
touch "$STUB_DIR/spawn-opens"
echo 0.3 >"$STUB_DIR/spawn-delay"
timed_run NIRI_FIREFOX_REOPEN_SETTLE_MS=600 NIRI_FIREFOX_REOPEN_RESTORE_TIMEOUT_MS=0 NIRI_FIREFOX_REOPEN_OPEN_TIMEOUT_MS=3000
check "a window that opens after 300 ms, a 600 ms minimum: keys at about 600 ms, not at 900" between 550 850
check "the delayed window was used" [ "$(keys)" = "key ctrl+shift+t" ]

setup
touch "$STUB_DIR/spawn-opens"
echo 0.1 >"$STUB_DIR/spawn-delay"
timed_run NIRI_FIREFOX_REOPEN_SETTLE_MS=0 NIRI_FIREFOX_REOPEN_COLD_SETTLE_MS=300 NIRI_FIREFOX_REOPEN_RESTORE_TIMEOUT_MS=0 NIRI_FIREFOX_REOPEN_OPEN_TIMEOUT_MS=3000
check "Firefox not running: waits a further 300 ms after its window appears" [ "$elapsed_ms" -ge 380 ]

if [ "$fails" -ne 0 ]; then
  printf '%s check(s) failed\n' "$fails"
  exit 1
fi
printf 'all checks passed\n'
