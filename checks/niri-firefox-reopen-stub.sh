# Stand-ins for checks/niri-firefox-reopen.nix: this one file is installed three times,
# as `niri`, `dotool` and `notify-send` (the check links it under each name and it
# tells them apart by $0). State lives in the directory $STUB_DIR:
#   windows.json     what `niri msg --json windows` prints (a JSON array)
#   workspaces.json  what `niri msg --json workspaces` prints
#   focused          the id of the focused window (absent: none)
#   spawn-opens      if present, `niri msg action spawn` opens a Firefox window (id 100)
#   spawn-delay      with spawn-opens: seconds before that window appears (it appears in the
#                    background, as a real one does; absent: at once)
#   focus-blocked    if present, `focus-window` is accepted but changes nothing
#                    (the pointer took the focus elsewhere)
#   restore          what pressing ctrl+shift+t does. "window": a closed window comes back as
#                    a new Firefox window (id 101). "tab": a closed tab goes into the focused
#                    window, whose title changes. Anything else (absent): there was nothing
#                    to reopen, and nothing happens
#   fail-dotool      if present, dotool fails (no access to /dev/uinput)
#   calls.log        one line per `niri msg action ...` that was run
#   keys.log         the lines dotool was given
#   notify.log       one line per notification
dir=${STUB_DIR:?STUB_DIR is not set}

focused_ws() { jq -r '.[] | select(.is_focused) | .id' "$dir/workspaces.json"; }

add_window() { # add_window ID
  jq --argjson id "$1" --argjson ws "$(focused_ws)" '. + [{
    id: $id, app_id: "firefox", title: "Mozilla Firefox", workspace_id: $ws,
    is_focused: false, is_floating: false, focus_timestamp: null, pid: 1}]' \
    "$dir/windows.json" >"$dir/windows.tmp"
  mv "$dir/windows.tmp" "$dir/windows.json"
}

case "$(basename "$0")" in
dotool)
  while IFS= read -r line; do
    echo "$line" >>"$dir/keys.log"
    if [ "$line" = "key ctrl+shift+t" ]; then
      case "$(cat "$dir/restore" 2>/dev/null)" in
      window) add_window 101 ;;
      tab)
        # the tab goes into the focused window, whose title becomes the tab's
        jq --argjson f "$(cat "$dir/focused" 2>/dev/null || echo null)" \
          'map(if .id == $f then .title = "A restored page — Mozilla Firefox" else . end)' \
          "$dir/windows.json" >"$dir/windows.tmp"
        mv "$dir/windows.tmp" "$dir/windows.json"
        ;;
      esac
    fi
  done
  [ ! -e "$dir/fail-dotool" ] || exit 1
  ;;
notify-send)
  echo "$*" >>"$dir/notify.log"
  ;;
niri)
  case "$1 $2 $3" in
  "msg --json windows") cat "$dir/windows.json" ;;
  "msg --json workspaces") cat "$dir/workspaces.json" ;;
  "msg --json focused-window")
    jq -c --argjson f "$(cat "$dir/focused" 2>/dev/null || echo null)" \
      'first(.[] | select(.id == $f)) // null' "$dir/windows.json"
    ;;
  "msg action focus-window")
    echo "focus-window $5" >>"$dir/calls.log"
    if [ ! -e "$dir/focus-blocked" ]; then
      echo "$5" >"$dir/focused"
    fi
    ;;
  "msg action close-window")
    echo "close-window $5" >>"$dir/calls.log"
    jq --argjson id "$5" 'map(select(.id != $id))' "$dir/windows.json" >"$dir/windows.tmp"
    mv "$dir/windows.tmp" "$dir/windows.json"
    ;;
  "msg action spawn")
    shift 3
    echo "spawn $*" >>"$dir/calls.log"
    if [ -e "$dir/spawn-opens" ]; then
      if [ -e "$dir/spawn-delay" ]; then
        # the window opens a while after the spawn returns, as a real one does
        (sleep "$(cat "$dir/spawn-delay")"; add_window 100) >/dev/null 2>&1 &
      else
        add_window 100
      fi
    fi
    ;;
  *)
    echo "niri stub: unexpected call: $*" >&2
    exit 3
    ;;
  esac
  ;;
*)
  echo "stub: installed under an unexpected name: $0" >&2
  exit 3
  ;;
esac
