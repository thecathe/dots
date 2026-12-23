#!/usr/bin/env bash
# Stand-ins for PipeWire's pw-dump, pw-cat and pw-cli, for appvol-test.sh: one
# script, installed three times, that does what is told by its own name. Together
# they play the part of PipeWire and of WirePlumber's stream restore:
#
#   pw-dump   prints $STUB_DIR/graph.json (the nodes the test says are playing)
#             and, while a stand-in stream is running, its node (id 900)
#   pw-cat    is the stand-in stream: it registers node 900 with the properties
#             and channels it was given, waits to be stopped, and says so
#   pw-cli    `set-param ID Props '{ channelVolumes: [..] }'`: writes the level
#             into $APPVOL_STATE under the key WirePlumber would use (unless
#             STUB_NO_SAVE is set), the way WirePlumber stores a changed stream
#
# STUB_DOWN=1 makes pw-dump fail, as when PipeWire is not running. Every call is
# appended to $STUB_DIR/log.
set -u
dir=$STUB_DIR
log=$dir/log
me=${0##*/}

case $me in
  pw-dump)
    echo "pw-dump" >>"$log"
    [ "${STUB_DOWN:-0}" = 1 ] && exit 1
    jq -c -s '.[0] + (if .[1] then [.[1]] else [] end)' "$dir/graph.json" <(cat "$dir/standin.json" 2>/dev/null || echo null)
    ;;

  pw-cat)
    channels= props=
    while [ $# -gt 0 ]; do
      case $1 in
        --channels) channels=$2; shift ;;
        --properties) props=$2; shift ;;
      esac
      shift
    done
    echo "pw-cat channels=$channels props=$props" >>"$log"
    jq -c -n --argjson p "$props" --argjson c "$channels" '
      {id: 900, type: "PipeWire:Interface:Node",
       info: {props: ($p + {"media.class": "Stream/Output/Audio"}),
              params: {Props: [{channelVolumes: [range($c) | 1]}]}}}' >"$dir/standin.json"
    sleep 60 &
    sleeper=$!
    trap 'kill "$sleeper" 2>/dev/null; rm -f "$dir/standin.json"; echo "pw-cat stopped" >>"$log"; exit 0' TERM
    wait
    ;;

  pw-cli)
    [ "$1" = set-param ] || exit 2
    id=$2
    json=$4
    echo "pw-cli set-param $id $json" >>"$log"
    [ -n "${STUB_NO_SAVE:-}" ] && exit 0
    # The node's properties, from the stand-in or from the graph.
    node=$(jq -c -s --argjson id "$id" '(.[0] + (if .[1] then [.[1]] else [] end))[] | select(.id == $id)' "$dir/graph.json" <(cat "$dir/standin.json" 2>/dev/null || echo null))
    [ -n "$node" ] || exit 1
    # WirePlumber's key: the notification role, else the first of the id and the name.
    mapfile -t kv < <(jq -r '.info.props as $p
      | if $p["media.role"] == "Notification" then ["media.role", "Notification"]
        elif $p["application.id"] != null then ["application.id", $p["application.id"]]
        else ["application.name", $p["application.name"]] end | .[]' <<<"$node")
    value=$(sed -e 's/\\/\\\\/g' -e 's/ /\\s/g' -e 's/=/\\e/g' -e 's/\[/\\o/g' -e 's/\]/\\c/g' <<<"${kv[1]}")
    key="Output/Audio:${kv[0]}:$value"
    vols=$(grep -o '\[.*\]' <<<"$json")
    entry=$(jq -c -n --argjson v "$vols" '{channelMap: ($v | map("FL")), channelVolumes: $v, volume: 1.0, mute: false}')
    touch "$APPVOL_STATE"
    { grep -vF -- "$key=" "$APPVOL_STATE" || true; echo "$key=$entry"; } >"$APPVOL_STATE.new"
    mv "$APPVOL_STATE.new" "$APPVOL_STATE"
    ;;
esac
