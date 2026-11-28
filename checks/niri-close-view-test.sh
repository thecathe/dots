#!/usr/bin/env bash
# Behaviour of niri-close-view against stand-ins for niri and socat
# (checks/niri-close-view-stub.sh): after which closes it sends focus moves to niri's socket,
# which moves, and the many cases where it must send nothing. The stub plays a canned event
# stream and answers canned queries; the moves are what reaches `socat`. Run by
# checks/niri-close-view.nix (niri-close-view and jq on PATH); run by hand the same way.
set -u

root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
export STUB_DIR=$root/stub NIRI_SOCKET=/stub.sock XDG_RUNTIME_DIR=$root
export NIRI_CLOSE_VIEW_DEBOUNCE=0.15 NIRI_CLOSE_VIEW_WINDOW_US=200000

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

# the moves niri-close-view sends: focus a column (1-based), and the window to come back to
fc() { printf '{"Action":{"FocusColumn":{"index":%s}}}' "$1"; }
back() { printf '{"Action":{"FocusWindow":{"id":%s}}}' "$1"; }

# win ID COLUMN WIDTH [FLOATING] [TILE]: a window of workspace 3 in a column of that width
win() {
  jq -n --argjson id "$1" --argjson col "$2" --argjson w "$3" --argjson fl "${4:-false}" --argjson tile "${5:-1}" '{
    id: $id, app_id: "x", title: "t", workspace_id: 3, is_focused: false, is_floating: $fl, pid: 1,
    layout: {pos_in_scrolling_layout: (if $fl then null else [$col, $tile] end),
             tile_size: [$w, 500], window_size: [$w, 500], tile_pos_in_workspace_view: null,
             window_offset_in_tile: [0, 0]}}'
}

# setup WIDTH...: a fresh stub directory with one window per width (ids 11, 12, ... one per
# column), on an output 1920 wide with gaps of 12 (the script is built with 12)
setup() {
  local i=0 w
  rm -rf "$STUB_DIR"
  mkdir -p "$STUB_DIR"
  for w in "$@"; do
    i=$((i + 1))
    win $((10 + i)) "$i" "$w"
  done | jq -s '.' >"$STUB_DIR/windows.json"
  echo '[{"id": 3, "idx": 1, "output": "DP-1", "is_active": true, "is_focused": true}]' >"$STUB_DIR/workspaces.json"
  echo '{"DP-1": {"name": "DP-1", "logical": {"x": 0, "y": 0, "width": 1920, "height": 1080, "scale": 1.0}}}' >"$STUB_DIR/outputs.json"
  : >"$STUB_DIR/events"
}
events() { printf '%s\n' "$@" >>"$STUB_DIR/events"; }
focus() { printf '{"WindowFocusChanged":{"id":%s}}' "$1"; }
closed() { printf '{"WindowClosed":{"id":%s}}' "$1"; }

# run FOCUSED...: plays the events; the window the stub reports as focused at each later query
run() {
  printf '%s\n' "$@" >"$STUB_DIR/focused"
  timeout 20 niri-close-view >"$root/out" 2>&1
  rc=$?
}
burst() { [ -f "$STUB_DIR/burst.log" ] && grep -v -e '^args:' -e '^lock:' -e '^--$' "$STUB_DIR/burst.log" | tr '\n' ' ' | sed 's/ $//'; }
bursts() { grep -c '^--$' "$STUB_DIR/burst.log" 2>/dev/null || true; }
sent_nothing() { [ ! -s "$STUB_DIR/burst.log" ]; }
one_burst_to_socket() { [ "$(bursts)" = 1 ] && grep -q '^args: .*UNIX-CONNECT:/stub.sock' "$STUB_DIR/burst.log"; }
one_burst_for_13() { [ "$(bursts)" = 1 ] && [ "$(burst)" = "$(want "$(fc 4)" "$(fc 2)" "$(back 13)")" ]; }
output_width() { jq --argjson w "$1" '.["DP-1"].logical.width = $w' "$STUB_DIR/outputs.json" >"$root/o" && mv "$root/o" "$STUB_DIR/outputs.json"; }
want() { local s="" l; for l in "$@"; do s+="$l "; done; printf '%s' "${s% }"; }

# 1. Five columns, three fit together. The focused window (99) closed, niri focused the one in
#    column 3 (13), in the order niri sends them. The run around it that fits is columns 2 to 4,
#    neither end of the strip, so the right end and then the left end are brought into view.
setup 620 620 620 620 620
events "$(focus 99)" "$(focus 13)" "$(closed 99)"
run 13
check "middle: exit 0" [ "$rc" = 0 ]
check "middle, the run 2..4 fits: focus its right end, its left end, back to the window" \
  [ "$(burst)" = "$(want "$(fc 4)" "$(fc 2)" "$(back 13)")" ]
check "middle: one burst, to niri's own socket" one_burst_to_socket
check "middle: nothing but queries asked of niri" [ ! -e "$STUB_DIR/calls.log" ]
check "middle: the burst is sent while the lock niri-close-window waits on is held" grep -q '^lock: held' "$STUB_DIR/burst.log"

# 1b. The void itself, as seen in a nested niri: four columns of 264 on an output 934 wide (three
#     fit, four do not), the last one closed and the one before it focused. The run is columns 2
#     to 4, which ends the strip: the column before the run is focused (so it is at the left
#     edge), then the last one, which scrolls the strip's end to the right edge.
setup 264 264 264 264
output_width 934
events "$(focus 99)" "$(focus 14)" "$(closed 99)"
run 14
check "void (the nested niri case): the column before the run, the run's end, back to the window" \
  [ "$(burst)" = "$(want "$(fc 1)" "$(fc 4)" "$(back 14)")" ]

# 1c. The same strip with only three columns: the whole strip fits, so its ends are brought in
#     and the view cannot have a void.
setup 264 264 264
output_width 934
events "$(focus 99)" "$(focus 13)" "$(closed 99)"
run 13
check "a strip that fits whole: its right end, its left end, back" \
  [ "$(burst)" = "$(want "$(fc 3)" "$(fc 1)" "$(back 13)")" ]

check "void: one burst, to niri's own socket" one_burst_to_socket
check "void: nothing but queries asked of niri" [ ! -e "$STUB_DIR/calls.log" ]

# 2. The other order (the close, then the new focus), as the same thing.
setup 620 620 620 620 620
events "$(focus 99)" "$(closed 99)" "$(focus 13)"
run 13
check "close before the focus change: the same burst" one_burst_for_13

# 3. The first column with the strip going on to its right: the column after its run is focused
#    (so that column is in view at the right), then the first one, which puts the strip's start
#    at the left edge. The last column: the mirror image, the case of a temporary window at the end.
setup 620 620 620 620 620
events "$(focus 99)" "$(focus 11)" "$(closed 99)"
run 11
check "first column: the column after the run, the first one, back" \
  [ "$(burst)" = "$(want "$(fc 4)" "$(fc 1)" "$(back 11)")" ]
setup 620 620 620 620 620
events "$(focus 99)" "$(focus 15)" "$(closed 99)"
run 15
check "last column (the temporary window that was at the end): the column before the run, the last one, back" \
  [ "$(burst)" = "$(want "$(fc 2)" "$(fc 5)" "$(back 15)")" ]

# 4. Two fit together but not three: the run around the second column is 1..2, which starts the
#    strip, so the column after it is focused and then the first.
setup 900 900 900 900
events "$(focus 99)" "$(focus 12)" "$(closed 99)"
run 12
check "two fit, three do not: the run 1..2 starts the strip" \
  [ "$(burst)" = "$(want "$(fc 3)" "$(fc 1)" "$(back 12)")" ]

# 5. A neighbour that cannot be in view with the window is left alone: a column as wide as the
#    output (the portrait monitor's), a neighbour too wide, a lone column.
setup 1896 1896 1896
events "$(focus 99)" "$(focus 12)" "$(closed 99)"
run 12
check "full-width columns: nothing sent" sent_nothing
setup 1500 1500 1500
events "$(focus 99)" "$(focus 12)" "$(closed 99)"
run 12
check "neighbours too wide to share the screen: nothing sent" sent_nothing
setup 620
events "$(focus 99)" "$(focus 11)" "$(closed 99)"
run 11
check "one column: nothing sent" sent_nothing

# 6. A tall column of two tiles counts once, by its width.
setup 620 620 620
jq '. + [{"id": 21, "app_id": "x", "title": "t", "workspace_id": 3, "is_focused": false, "is_floating": false, "pid": 1,
  "layout": {"pos_in_scrolling_layout": [2, 2], "tile_size": [620, 500], "window_size": [620, 500], "tile_pos_in_workspace_view": null, "window_offset_in_tile": [0, 0]}}]' \
  "$STUB_DIR/windows.json" >"$root/w" && mv "$root/w" "$STUB_DIR/windows.json"
events "$(focus 99)" "$(focus 21)" "$(closed 99)"
run 21
check "a window in the second tile of a column: the strip fits whole, so its ends are brought in" \
  [ "$(burst)" = "$(want "$(fc 3)" "$(fc 1)" "$(back 21)")" ]

# 7. Nothing to do: a floating window that is focused; a close of a window that was not the
#    focused one; a focus that went nowhere; the overview open; a close long after the
#    focus changed.
setup 620 620 620 620
jq 'map(if .id == 12 then .is_floating = true | .layout.pos_in_scrolling_layout = null else . end)' "$STUB_DIR/windows.json" >"$root/w" && mv "$root/w" "$STUB_DIR/windows.json"
events "$(focus 99)" "$(focus 12)" "$(closed 99)"
run 12
check "the window niri focuses next is floating: nothing sent" sent_nothing

setup 620 620 620 620
events "$(focus 12)" "$(closed 77)"
run 12
check "a window that was not focused closed: nothing sent" sent_nothing

setup 620 620 620 620
events "$(focus 99)" "$(closed 99)" '{"WindowFocusChanged":{"id":null}}'
run ""
check "the focus went nowhere: nothing sent" sent_nothing

setup 620 620 620 620
events '{"OverviewOpenedOrClosed":{"is_open":true}}' "$(focus 99)" "$(focus 12)" "$(closed 99)"
run 12
check "the overview is open: nothing sent" sent_nothing
setup 620 620 620 620 620
events '{"OverviewOpenedOrClosed":{"is_open":true}}' '{"OverviewOpenedOrClosed":{"is_open":false}}' "$(focus 99)" "$(focus 13)" "$(closed 99)"
run 13
check "the overview opened and closed again: acts" [ "$(bursts)" = 1 ]

setup 620 620 620 620 620
events "$(focus 99)" "$(focus 13)" "#sleep 0.4" "$(closed 99)"
run 13
check "a close long after the focus changed is not that window's: nothing sent" sent_nothing

# 8. The user moved the focus on while it waited: nothing is sent into a window that is not the
#    one it worked out the moves for.
setup 620 620 620 620 620
events "$(focus 99)" "$(focus 13)" "$(closed 99)"
run 14
check "the focus is no longer on that window: nothing sent" sent_nothing

# 9. Several closes in a row act once, for the last; one after a pause acts again.
setup 620 620 620 620 620
events "$(focus 99)" "$(focus 14)" "$(closed 99)" "#sleep 0.05" "$(focus 13)" "$(closed 14)"
run 13
check "two closes inside the quiet time: one burst, for the window focused last" one_burst_for_13
setup 620 620 620 620 620
events "$(focus 99)" "$(focus 14)" "$(closed 99)" "#sleep 0.5" "$(focus 13)" "$(closed 14)"
run 14 13
check "two closes with a pause between: a burst each" [ "$(bursts)" = 2 ]

# 10. Nothing else is ever asked of niri than the queries, and the script stays quiet.
check "no stray output" [ ! -s "$root/out" ]

# 11. niri-close-window (what Mod+Q runs): a plain close when nothing holds the lock; a close
#     that waits for the lock while niri-close-view is moving the focus; and one that does not
#     wait for ever (a stuck listener).
lock="$root/niri-close-view.lock"
rm -rf "$STUB_DIR"; mkdir -p "$STUB_DIR"
ms_now() { echo $((${EPOCHREALTIME/./} / 1000)); }
close_at_ms() { local t; t=$(cut -d" " -f1 "$STUB_DIR/closes.log" | tail -n 1); echo $((${t/./} / 1000)); }

# (each condition is one function: `check NAME [ a ] && [ b ]` would only hand check the first test)
closed_once() { [ "$rc" = 0 ] && [ "$(wc -l <"$STUB_DIR/closes.log")" = 1 ]; }
closed_after_ms() { closed_once && [ $(($(close_at_ms) - t0)) -ge "$1" ]; }
t0=$(ms_now); niri-close-window; rc=$?; t1=$(ms_now)
closed_at_once() { closed_once && [ $((t1 - t0)) -lt 300 ]; }
check "close, lock free: closes once, at once" closed_at_once

rm -f "$STUB_DIR/closes.log"
(flock "$lock" sleep 0.6) &
sleep 0.1
t0=$(ms_now); niri-close-window; rc=$?
waited() { closed_after_ms 400; }
check "close, lock held 0.5 s more: waits for it, then closes once" waited
wait

rm -f "$STUB_DIR/closes.log"
(flock "$lock" sleep 2) &
holder=$!
sleep 0.1
t0=$(ms_now); niri-close-window; rc=$?
gave_up() { closed_after_ms 400 && [ $(($(close_at_ms) - t0)) -lt 1500 ]; }
check "close, lock held for ever: gives up after half a second and closes, once" gave_up
kill "$holder" 2>/dev/null; wait 2>/dev/null

if [ "$fails" -ne 0 ]; then
  printf '%s check(s) failed\n' "$fails"
  exit 1
fi
printf 'all checks passed\n'
