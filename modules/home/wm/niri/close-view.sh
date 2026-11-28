# niri-close-view
#
# When the focused window closes, fill the view around the window niri focuses next with its
# neighbours, and keep the focus on that window. Runs for the whole session, as a systemd user
# service (see default.nix for why that and not `spawn-at-startup`).
#
# Why: niri keeps the scroll position of a workspace when a column goes. The columns after
# the closed one slide into its place, and if the strip then ends before the screen does, the
# right-hand edge of the screen is a void, with the columns that used to fill it scrolled off
# on the left. niri does restore the view when you close the window you have just opened, but
# it forgets that as soon as the focus has been anywhere else in between (and with
# focus-follows-mouse it has, since opening a window scrolls the others under a pointer that
# stays where it was). By hand the fix is to focus columns further left until the void is
# filled, then come back. That is what this does, once after a close.
#
# What: the events of niri's event stream say when the focused window was closed (niri emits
# the new focus *before* the close, in the same refresh, so the previous focus is remembered
# too). After a quiet moment (DEBOUNCE, so that closing several windows in a row acts once, on
# the last) the window now focused, N, is looked at. It must be a tiled window, and the
# overview must be closed. The columns of its workspace are then taken as a strip of widths
# (NIRI_GAPS from config.kdl is the gap), and a run of columns K..R around N is grown, one
# column to its left and then one to its right in turn, for as long as the whole run fits on the
# output with the gaps. A monitor where a column fills the width (the portrait one) fits no
# neighbour, so K = R = N and nothing is done. Otherwise the run is made visible:
#   - R is the last column, and there are more on the left: the column before K is focused
#     (so it is at the left edge), then R: niri scrolls the least that shows R, so the end of
#     the strip is at the right edge and the void is gone. This is the void's own case;
#   - K is the first column, and there are more on the right: the mirror image;
#   - otherwise R, then K, are focused: whichever is out of view is scrolled in.
# Then the focus goes back to N, which is inside the run and so in view. niri scrolls the view
# the least that shows a focused column and does not scroll for a visible one, which is why
# focusing the ends of a run is enough, and why a view that is already right is left as it is
# (the moves are only an animation wobble then).
#
# The focus moves are sent to niri's socket in one burst (socat), a millisecond apart, not as
# separate `niri msg` calls: a Mod+Q pressed in the middle would otherwise close a neighbour.
#
# Not handled: a window closed without being focused (the void stays until the next focus
# change); closing a floating window (Picture-in-Picture) also refocuses, which arranges the
# view around the window niri focuses next all the same.

debounce="${NIRI_CLOSE_VIEW_DEBOUNCE:-0.2}"
# Closes this long after the focus changed (microseconds) still count as that window's.
window_us="${NIRI_CLOSE_VIEW_WINDOW_US:-200000}"

focused="$(niri msg --json focused-window | jq -r '.id // empty')"
prev_focused=""
focus_at=0
closed=""
pending=0
overview=0

now_us() { echo "${EPOCHREALTIME/./}"; }

say() { echo "niri-close-view: $*" >&2; }

# The focus moves to send for the window $1 after a close: nothing, or a burst for socat.
plan() {
  local n=$1
  jq -r --argjson n "$n" --argjson gap "$NIRI_GAPS" \
    --slurpfile ws <(niri msg --json workspaces) --slurpfile out <(niri msg --json outputs) '
    . as $all
    | ([ .[] | select(.id == $n) ] | first) as $me
    | select($me != null and ($me.is_floating | not) and $me.layout.pos_in_scrolling_layout != null)
    | $me.workspace_id as $wsid
    | ([ $ws[0][] | select(.id == $wsid) | .output ] | first) as $outname
    | ($out[0][$outname].logical.width // null) as $W
    | select($W != null)
    | [ $all[] | select(.workspace_id == $wsid and (.is_floating | not) and .layout.pos_in_scrolling_layout != null) ] as $tiles
    | ($me.layout.pos_in_scrolling_layout[0]) as $c
    | ($tiles | group_by(.layout.pos_in_scrolling_layout[0])
        | map({key: (.[0].layout.pos_in_scrolling_layout[0] | tostring), value: (map(.layout.tile_size[0]) | max)})
        | from_entries) as $w
    | ($w | length) as $m
    | def fitw($k; $r): ([range($k; $r + 1) | $w[tostring]] | add) + (($r - $k + 2) * $gap) <= $W;
      def step:
        if .turn == "L" then
          if .k > 1 and fitw(.k - 1; .r) then .k -= 1 | .turn = "R" | .stuck = 0
          else .turn = "R" | .stuck += 1 end
        else
          if .r < $m and fitw(.k; .r + 1) then .r += 1 | .turn = "L" | .stuck = 0
          else .turn = "L" | .stuck += 1 end
        end;
      def grow: if .stuck >= 2 then . else step | grow end;
      ({k: $c, r: $c, turn: "L", stuck: 0} | grow) as $g
    | select($g.k < $g.r)
    | (if $g.r == $m and $g.k > 1 then [$g.k - 1, $g.r]
       elif $g.k == 1 and $g.r < $m then [$g.r + 1, $g.k]
       else [$g.r, $g.k] end) as $order
    | (($order | map({Action: {FocusColumn: {index: .}}})) + [{Action: {FocusWindow: {id: $n}}}])
    | .[] | tojson' < <(niri msg --json windows)
}

act() {
  local n=$focused burst now_focus
  [ "$overview" = 0 ] || return 0
  [ -n "$n" ] && [ "$n" != "$closed" ] || return 0
  burst="$(plan "$n")" || {
    say "could not work out what to do for window $n"
    return 0
  }
  [ -n "$burst" ] || return 0
  # still the focused window? (the debounce is short, but the user may have moved on)
  now_focus="$(niri msg --json focused-window | jq -r '.id // empty')"
  [ "$now_focus" = "$n" ] || return 0
  printf '%s\n' "$burst" | socat -t 1 - "UNIX-CONNECT:${NIRI_SOCKET:?NIRI_SOCKET is not set}" >/dev/null ||
    say "could not reach niri's socket"
}

handle() {
  local line=$1 id t
  case $line in
  '{"WindowFocusChanged":'*)
    if [[ $line =~ ^\{\"WindowFocusChanged\":\{\"id\":([0-9]+|null)\}\}$ ]]; then
      id=${BASH_REMATCH[1]}
      if [ "$id" = null ]; then id=""; fi
      prev_focused=$focused
      focused=$id
      focus_at=$(now_us)
    fi
    ;;
  '{"WindowClosed":'*)
    if [[ $line =~ ^\{\"WindowClosed\":\{\"id\":([0-9]+)\}\}$ ]]; then
      id=${BASH_REMATCH[1]}
      t=$(now_us)
      # the closed window had the focus: it still does (the focus went nowhere), or niri has
      # just given the focus to another one
      if [ "$id" = "$focused" ] || { [ "$id" = "$prev_focused" ] && [ $((t - focus_at)) -lt "$window_us" ]; }; then
        closed=$id
        pending=1
      fi
    fi
    ;;
  '{"OverviewOpenedOrClosed":'*)
    if [[ $line =~ ^\{\"OverviewOpenedOrClosed\":\{\"is_open\":(true|false)\}\}$ ]]; then
      if [ "${BASH_REMATCH[1]}" = true ]; then overview=1; else overview=0; fi
    fi
    ;;
  esac
  return 0
}

while true; do
  if [ "$pending" = 1 ]; then
    status=0
    IFS= read -r -t "$debounce" line || status=$?
    if [ "$status" = 0 ]; then
      handle "$line"
    elif [ "$status" -gt 128 ]; then
      # a timeout: the quiet moment
      pending=0
      act
    else
      # the end of the stream
      act
      break
    fi
  else
    IFS= read -r line || break
    handle "$line"
  fi
done < <(niri msg --json event-stream)
