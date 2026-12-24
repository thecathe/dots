#!/usr/bin/env bash
# appvol: the level of each application's sound, set by the application's name
# and remembered. PipeWire has no volume per program of its own; what there is
# is WirePlumber's habit of remembering the level of every playback stream under
# a key made from the application (state-stream.lua: `application.id`, else
# `application.name`, ...; every `media.role = Notification` stream shares one)
# and giving it to each new stream with that key. DMS's audio panel and
# pavucontrol set a level on a stream that is playing, which is no help for a
# sound that lasts a second (a chat's notification). `appvol set` does not need
# the sound to play: with no stream of that name running it starts a silent one
# under the name, sets the level on it, waits for WirePlumber to write it down
# and stops it.
#
#   appvol [list] [--all] [--json]   the remembered levels and what is playing
#   appvol get NAME                  one application's level
#   appvol set NAME PERCENT          remember PERCENT (0 to 100) for NAME
#   appvol reset NAME                back to 100
#
# NAME is what `list` prints: an application's name (`discord`, `Firefox`); `id:`
# and the application's id for one that has an id (`id:mpv`); `role:Notification`
# for sounds that say they are notifications. Names with spaces are quoted.
#
# PERCENT is the stream's own volume, linearly: the scale of DMS's sliders. Both
# pavucontrol and wpctl show the cube root of it (40% here, 74% there), so the
# same number means something else in each; `get` shows both.
#
#   --all    for `list`: also what is remembered for capture streams and devices.
#   --json   for `list`: JSON, one object per name.
#
# Only playback streams are set. A stream that is already playing under the name
# is set directly (and WirePlumber remembers that); otherwise the silent one
# opens the default output device for a second or two.
#
# Exit codes: 0 done; 1 `get` knows nothing of the name; 3 the level could not
# be set (no PipeWire, or WirePlumber did not write it down in time); 64 bad usage.
#
# Environment: APPVOL_STATE is WirePlumber's file of remembered streams
# (default ~/.local/state/wireplumber/stream-properties); APPVOL_WAIT how many
# seconds `set` waits for it to be written (default 10).

# writeShellApplication turns errexit and pipefail on; this script looks at the
# status of what it runs itself.
set +o errexit +o pipefail
set -u

prog=appvol
state_file=${APPVOL_STATE:-${XDG_STATE_HOME:-$HOME/.local/state}/wireplumber/stream-properties}
wait_secs=${APPVOL_WAIT:-10}

usage_text() {
  cat <<EOF
usage: $prog [list] [--all] [--json]   the remembered levels, and what is playing now
       $prog get NAME                  one application's level
       $prog set NAME PERCENT          remember PERCENT (0 to 100) for NAME
       $prog reset NAME                back to 100

NAME is the application's name as list prints it (discord, Firefox), id:ID for
one with an application id, role:Notification for sounds that say they are
notifications. PERCENT is the scale of DMS's sliders (the stream's volume,
linearly); pavucontrol and wpctl show its cube root.
EOF
}
usage() {
  usage_text >&2
  exit 64
}
die() {
  printf '%s: %s\n' "$prog" "$2" >&2
  exit "$1"
}

standin_pid=
cleanup() {
  if [ -n "$standin_pid" ]; then
    kill "$standin_pid" 2>/dev/null
    wait "$standin_pid" 2>/dev/null
  fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

# --- what is remembered, and what is playing --------------------------------

# WirePlumber's state file as a JSON array, one object per remembered key:
# {name, direction, volumes, level, mute}. A line is `KEY={json}`; the key is
# `<class>:<property>:<value>` with a space written \s and a bracket \o and \c.
stored() {
  if [ ! -r "$state_file" ]; then
    echo '[]'
    return
  fi
  jq -Rsc '
    def unescape: gsub("\\\\(?<c>[soce\\\\])"; {"s": " ", "o": "[", "c": "]", "e": "=", "\\": "\\"}[.c]);
    def avg: if length == 0 then null else add / length end;
    [ split("\n")[]
      | select(contains("=") and (startswith("[") | not))
      | index("=") as $i
      | { raw: .[:$i], v: (.[$i + 1:] | try fromjson catch null) }
      | select(.v != null)
      | (.raw | capture("^(?<class>[^:]+):(?<kind>[^:]+):(?<value>.*)$")) as $k
      | ($k.value | unescape) as $val
      | { name: (if $k.kind == "application.name" then $val
                 elif $k.kind == "application.id" then "id:" + $val
                 elif $k.kind == "media.role" then "role:" + $val
                 elif $k.kind == "media.name" then "media:" + $val
                 else "node:" + $val end),
          direction: (if ($k.class | startswith("Output/")) then "output"
                      elif ($k.class | startswith("Input/")) then "input"
                      else "device" end),
          volumes: (.v.channelVolumes // []),
          level: (((.v.channelVolumes // []) | avg) // .v.volume // 1),
          mute: (.v.mute // false) } ]
  ' "$state_file"
}

# The playback streams PipeWire has now, named the way WirePlumber keys them:
# [{node, name, volumes}]. Our own stand-in stream is left out.
live() {
  local out
  out=$(pw-dump 2>/dev/null | jq -c '
    [ .[]?
      | select(.type == "PipeWire:Interface:Node" and .info.props["media.class"] == "Stream/Output/Audio")
      | .info.props as $p
      | select((($p["media.name"] // "") | startswith("appvol-")) | not)
      | { node: .id,
          name: (if $p["media.role"] == "Notification" then "role:Notification"
                 elif $p["application.id"] != null then "id:" + $p["application.id"]
                 elif $p["application.name"] != null then $p["application.name"]
                 elif $p["media.name"] != null then "media:" + $p["media.name"]
                 elif $p["node.name"] != null then "node:" + $p["node.name"]
                 else null end),
          volumes: ([.info.params.Props[]? | select(has("channelVolumes")) | .channelVolumes] | first // []) } ]
    | map(select(.name != null))')
  echo "${out:-[]}"
}

# Both together, sorted by name: the remembered entries, plus a playing stream
# nothing is remembered for yet. `level` is linear (1 is 100%), null if unknown.
merged() {
  jq -n --argjson s "$(stored)" --argjson l "$(live)" '
    def avg: if length == 0 then null else add / length end;
    ($s | map(. + {remembered: true})) as $known
    | ([$l[].name] | unique
       | map(select(. as $n | any($s[]; .direction == "output" and .name == $n) | not))) as $fresh
    | ($known + [ $fresh[] as $n
                  | ([$l[] | select(.name == $n) | .volumes] | first) as $v
                  | { name: $n, direction: "output", remembered: false, mute: null,
                      volumes: $v, level: ($v | avg) } ])
    | map(. as $e | . + { playing: (if .direction == "output"
                                    then [$l[] | select(.name == $e.name) | {node, level: (.volumes | avg)}]
                                    else [] end) })
    | sort_by(.name | ascii_downcase)'
}

# --- list, get --------------------------------------------------------------

cmd_list() {
  local all
  all=$(merged)
  if [ "$want_json" = 1 ]; then
    jq --argjson all "$want_all" '
      map(select($all == 1 or .direction == "output"))
      | map({name, direction, level: (if .level == null then null else (.level * 100 | round) end),
             volumes, mute, remembered,
             playing: (.playing | map({node, level: (if .level == null then null else (.level * 100 | round) end)}))})' <<<"$all"
  else
    jq -r --argjson all "$want_all" '
      map(select($all == 1 or .direction == "output")) as $rows
      | (["NAME"] + (if $all == 1 then ["KIND"] else [] end) + ["LEVEL", "MUTED", "NOW"]),
        ($rows[] | [.name] + (if $all == 1 then [.direction] else [] end)
          + [(if .level == null then "?" else "\(.level * 100 | round)%" end),
             (if .mute == true then "muted" else "-" end),
             (if (.playing | length) > 0 then "playing" else "-" end)])
      | @tsv' <<<"$all" | column -t -s $'\t'
  fi
}

cmd_get() {
  local line
  line=$(merged | jq -r --arg n "$1" '
    map(select(.direction == "output" and .name == $n))[0] as $e
    | if $e == null then empty else
        ($e.level // 1) as $l
        | "\($e.name): \($l * 100 | round)%"
          + (if $e.mute == true then " (muted)" else "" end)
          + (if $e.remembered then "" else " (playing; nothing remembered yet)" end)
          + (if ($l * 100 | round) > 0 and ($l * 100 | round) < 100
             then "  [pavucontrol and wpctl show \(pow($l; 1 / 3) * 100 | round)%]" else "" end)
          + (if ($e.playing | length) > 0 then "  playing now" else "" end)
      end')
  [ -n "$line" ] || die 1 "nothing is remembered for '$1' and it is not playing (new streams start at 100%; see: $prog list)"
  echo "$line"
}

# --- set --------------------------------------------------------------------

# kind and value of the stand-in's property from a NAME.
parse_name() {
  case $1 in
    id:?*)
      kind=application.id
      value=${1#id:}
      ;;
    role:Notification)
      kind=media.role
      value=Notification
      ;;
    "" | id: | role:* | media:* | node:*)
      die 64 "'$1' cannot be set by name (only an application's name, id:ID and role:Notification can)"
      ;;
    *)
      kind=application.name
      value=$1
      ;;
  esac
}

# PERCENT (40 or 40%) as a number between 0 and 1, or nothing.
percent_to_linear() {
  jq -nr --arg p "${1%\%}" '($p | tonumber? // null) as $x | if $x == null or $x < 0 or $x > 100 then empty else $x / 100 end'
}

set_param() { # NODE CHANNELS: the same level on every channel
  local vols
  vols=$(jq -nc --argjson v "$linear" --argjson c "$2" '[range($c) | $v]')
  pw-cli set-param "$1" Props "{ channelVolumes: $vols }" >/dev/null 2>&1 ||
    die 3 "could not set the volume of PipeWire node $1"
}

# Has WirePlumber written the level down?
saved() {
  stored | jq -e --arg n "$name" --argjson v "$linear" '
    any(.[]; .direction == "output" and .name == $n and (.volumes | length) > 0
        and all(.volumes[]; (if . > $v then . - $v else $v - . end) < 0.0006))' >/dev/null
}

wait_saved() {
  for _ in $(seq 1 $((wait_secs * 5))); do
    if saved; then return 0; fi
    sleep 0.2
  done
  return 1
}

# A silent stream called NAME, as many channels as the remembered entry has (a
# restored level has to fit the real stream). Sets $standin_node.
start_standin() {
  local channels=$1 props media
  media="appvol-$$"
  props=$(jq -nc --arg k "$kind" --arg v "$value" --arg m "$media" '{($k): $v, "media.name": $m}')
  pw-cat --playback --raw --rate 48000 --channels "$channels" --format s16 --properties "$props" - </dev/zero >/dev/null 2>&1 &
  standin_pid=$!
  for _ in $(seq 1 50); do
    standin_node=$(pw-dump 2>/dev/null | jq -r --arg m "$media" '
      [.[]? | select(.type == "PipeWire:Interface:Node" and .info.props["media.name"] == $m) | .id][0] // empty')
    [ -n "$standin_node" ] && return 0
    kill -0 "$standin_pid" 2>/dev/null || return 1
    sleep 0.1
  done
  return 1
}

cmd_set() {
  local before count channels n c
  local -a nodes
  name=$1
  parse_name "$name"
  linear=$(percent_to_linear "$2")
  [ -n "$linear" ] || die 64 "'$2' is not a percentage from 0 to 100"
  pw-dump >/dev/null 2>&1 || die 3 "cannot reach PipeWire (is it running?)"

  before=$(merged | jq -r --arg n "$name" '
    map(select(.direction == "output" and .name == $n))[0] | if . == null or .level == null then "-" else "\(.level * 100 | round)%" end')

  mapfile -t nodes < <(live | jq -r --arg n "$name" '.[] | select(.name == $n) | "\(.node) \(.volumes | length)"')
  count=${#nodes[@]}
  if [ "$count" -gt 0 ]; then
    # Playing now: set those streams; WirePlumber stores what changes.
    for n in "${nodes[@]}"; do
      c=${n#* }
      [ "$c" -gt 0 ] || c=2
      set_param "${n% *}" "$c"
    done
  else
    channels=$(merged | jq -r --arg n "$name" '
      map(select(.direction == "output" and .name == $n))[0].volumes | if . == null or length == 0 then 2 else length end')
    start_standin "$channels" || die 3 "could not start a stream to hold the level (is PipeWire running?)"
    set_param "$standin_node" "$channels"
  fi
  wait_saved || die 3 "WirePlumber did not write the level down within $wait_secs s (is it running?)"
  printf '%s: %s -> %s%%\n' "$name" "$before" "${2%\%}"
}

# --- arguments --------------------------------------------------------------

want_json=0
want_all=0
pos=()
for a in "$@"; do
  case $a in
    -h | --help)
      usage_text
      exit 0
      ;;
    --json) want_json=1 ;;
    --all) want_all=1 ;;
    -*) usage ;;
    *) pos+=("$a") ;;
  esac
done

verb=${pos[0]:-list}
case $verb in
  list)
    [ "${#pos[@]}" -le 1 ] || usage
    cmd_list
    ;;
  get)
    [ "${#pos[@]}" -eq 2 ] || usage
    cmd_get "${pos[1]}"
    ;;
  set)
    [ "${#pos[@]}" -eq 3 ] || usage
    cmd_set "${pos[1]}" "${pos[2]}"
    ;;
  reset)
    [ "${#pos[@]}" -eq 2 ] || usage
    cmd_set "${pos[1]}" 100
    ;;
  *) usage ;;
esac
