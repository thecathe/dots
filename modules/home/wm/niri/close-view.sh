# niri-close-view
#
# When the focused window closes, bring the neighbours of the window niri focuses next into
# view, and keep the focus on that window. Started once, by niri, for the whole session.
#
# Why: niri keeps the scroll position of a workspace when a column goes. The columns after
# the closed one slide into its place, and if the strip then ends before the screen does, the
# right-hand edge of the screen is a void, with the columns that used to fill it scrolled off
# on the left. niri does restore the view when you close the window you have just opened, but
# it forgets that as soon as the focus has been anywhere else in between (and with
# focus-follows-mouse it has, since opening a window scrolls the others under a pointer that
# stays where it was). By hand the fix is Mod+H, then Mod+L: the left neighbour is scrolled
# into view and the focus comes back. That is all this does, once after a close.
#
# What: the events of niri's event stream say when the focused window was closed (niri emits
# the new focus *before* the close, in the same refresh, so the previous focus is remembered
# too). After a quiet moment (DEBOUNCE, so that closing several windows in a row acts once, on
# the last) the window now focused, N, is looked at:
#   - it must be a tiled window, and the overview must be closed;
#   - the neighbour on its left is brought into view if both fit on the output together (the
#     widths of their columns and the gaps, NIRI_GAPS from config.kdl); the one on its right is,
#     if both fit, and if all three fit when the left one is wanted too (the left one wins:
#     that is the void). A monitor where a column fills the width (the portrait one) fits none,
#     so nothing happens there.
#   - a neighbour is brought into view by focusing it and coming back: niri scrolls the view the
#     least that shows a focused column and does not scroll for a visible one, so a neighbour
#     already in view changes nothing, and N stays in view because it is focused last.
# The focus moves are sent to niri's socket in one burst (socat), a millisecond apart, not as
# separate `niri msg` calls: a Mod+Q pressed in the middle would otherwise close the neighbour.
#
# Not handled: a window closed without being focused (the void stays until the next focus
# change); closing a floating window (Picture-in-Picture) also refocuses, which brings the
# neighbours of the window niri focuses next into view all the same.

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
        | from_entries) as $width
    | $width[($c | tostring)] as $wn
    | $width[(($c - 1) | tostring)] as $wl
    | $width[(($c + 1) | tostring)] as $wr
    | def fit($xs): (($xs | add) + (($xs | length) + 1) * $gap) <= $W;
      (if $wl != null and fit([$wl, $wn]) then "L" else "" end) as $L
    | (if $wr != null and fit([$wn, $wr]) and ($L == "" or fit([$wl, $wn, $wr])) then "R" else "" end) as $R
    | ($L + $R) as $want
    | if $want == "" then empty
      else
        ( {Action: {FocusColumnRight: {}}} as $right
        | {Action: {FocusColumnLeft: {}}} as $left
        | {Action: {FocusWindow: {id: $n}}} as $back
        | if $want == "L" then [$left, $back]
          elif $want == "R" then [$right, $back]
          else [$right, $left, $left, $back] end
        | .[] | tojson )
      end' < <(niri msg --json windows)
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
