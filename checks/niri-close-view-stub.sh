# Stand-ins for checks/niri-close-view.nix: this one file is installed twice, as `niri` and
# `socat` (told apart by $0). State lives in the directory $STUB_DIR:
#   events         what `niri msg --json event-stream` prints, one line each; a line
#                  `#sleep SECONDS` waits instead; the stream then ends
#   focused-start  the focused window's id when the script starts (its first query)
#   focused        the focused window's id for the later queries, one line per query while there
#                  are several (absent: none)
#   windows.json, workspaces.json, outputs.json   what the queries print
#   burst.log      what was sent to niri's socket: the lines the script wrote, one block
#                  per connection (its arguments and whether the lock was held come first),
#                  blocks separated by a line `--`
#   closes.log     one line (the time, then "close-window") per close niri-close-window asked for
#   calls.log      anything else the script asked of niri (it should ask for nothing but
#                  queries: the moves go to the socket)
dir=${STUB_DIR:?STUB_DIR is not set}

case "$(basename "$0")" in
socat)
  {
    echo "args: $*"
    # whether the lock niri-close-window waits on is held right now, by the script that is
    # sending this burst
    if flock -n "${XDG_RUNTIME_DIR:-/tmp}/niri-close-view.lock" true 2>/dev/null; then echo "lock: free"; else echo "lock: held"; fi
    cat
    echo "--"
  } >>"$dir/burst.log"
  ;;
niri)
  case "$1 $2 $3" in
  "msg --json event-stream")
    while IFS= read -r line; do
      case $line in
      "#sleep "*) sleep "${line#\#sleep }" ;;
      *) printf '%s\n' "$line" ;;
      esac
    done <"$dir/events"
    ;;
  "msg --json windows") cat "$dir/windows.json" ;;
  "msg --json workspaces") cat "$dir/workspaces.json" ;;
  "msg --json outputs") cat "$dir/outputs.json" ;;
  "msg action close-window") echo "$EPOCHREALTIME close-window" >>"$dir/closes.log" ;;
  "msg --json focused-window")
    if [ ! -e "$dir/asked" ]; then
      touch "$dir/asked"
      f=$(cat "$dir/focused-start" 2>/dev/null || true)
    else
      # one line per query while there are several (the last one stays), so that a stream
      # long enough to be acted on twice can have a focus that changes
      f=$(head -n 1 "$dir/focused" 2>/dev/null || true)
      if [ "$(wc -l <"$dir/focused" 2>/dev/null || echo 0)" -gt 1 ]; then
        tail -n +2 "$dir/focused" >"$dir/focused.tmp"
        mv "$dir/focused.tmp" "$dir/focused"
      fi
    fi
    jq -c --argjson f "${f:-null}" 'first(.[] | select(.id == $f)) // null' "$dir/windows.json"
    ;;
  *)
    echo "$*" >>"$dir/calls.log"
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
