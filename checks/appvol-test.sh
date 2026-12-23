#!/usr/bin/env bash
# Behaviour of appvol against stand-ins for PipeWire and for WirePlumber's
# stream restore (appvol-stub.sh), over a state file written the way
# WirePlumber writes its own: names with spaces and brackets, an application id,
# the notification role, a mono stream, a muted one, a capture stream and a
# device. What is covered: the listing (table, JSON, --all), `get`, `set` through
# a silent stand-in stream (its properties, its channel count, that it is stopped
# afterwards), `set` on a stream that is already playing (no stand-in), the
# three kinds of name, `reset`, the refusals, WirePlumber not writing the level
# down, and PipeWire not running. Run by checks/appvol.nix (appvol and jq on
# PATH, the stand-ins in front of PipeWire's own tools); run by hand the same way.
set -u

root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
export STUB_DIR=$root/stub APPVOL_STATE=$root/stream-properties
mkdir -p "$STUB_DIR"

fails=0
ok() { printf 'ok    %s\n' "$1"; }
bad() {
  printf 'FAIL  %s\n' "$1"
  fails=$((fails + 1))
}
# check NAME CONDITION...: several conditions are joined by an argument '&&'
# (quoted: an unquoted && ends the check's own command), and every one must hold.
check() {
  local name=$1 held=1 a
  local cond=()
  shift
  for a in "$@" '&&'; do
    if [ "$a" = '&&' ]; then
      if [ "${#cond[@]}" -gt 0 ] && ! "${cond[@]}"; then held=0; fi
      cond=()
    else
      cond+=("$a")
    fi
  done
  if [ "$held" -eq 1 ]; then ok "$name"; else bad "$name"; fi
}
is() { [ "$out" = "$1" ]; }                  # the last output, exactly
has() { grep -qxF -- "$1" <<<"$out"; }       # a whole line of it
hasre() { grep -qE -- "$1" <<<"$out"; }      # a line of it matches
hasnt() { ! grep -qE -- "$1" <<<"$out"; }
logged() { grep -qE -- "$1" "$STUB_DIR/log"; }
notlogged() { ! grep -qE -- "$1" "$STUB_DIR/log"; }
# written KEY PATTERN: the state file's line for KEY matches PATTERN
written() { grep -F -- "$1=" "$APPVOL_STATE" | grep -qE -- "$2"; }

# --- the world ---------------------------------------------------------------

fresh() {
  cat >"$APPVOL_STATE" <<'EOF'
[stream-properties]
Output/Audio:application.name:discord={"channelMap":["FL", "FR"], "channelVolumes":[0.400000, 0.400000], "volume":1.000000, "mute":false}
Output/Audio:application.name:Firefox={"channelVolumes":[0.300001, 0.300001], "mute":false, "channelMap":["FL", "FR"], "target":"gone", "volume":1.000000}
Output/Audio:application.name:WEBRTC\sVoiceEngine={"mute":false, "volume":1.000000, "channelVolumes":[1.000000, 1.000000], "channelMap":[]}
Output/Audio:application.name:Hades\sII={"channelVolumes":[1.000000, 1.000000], "mute":false, "volume":1.000000, "channelMap":["FL", "FR"]}
Output/Audio:application.name:libao\osd_dummy\c={"channelVolumes":[1.000000], "mute":false, "channelMap":["MONO"], "volume":1.000000}
Output/Audio:application.id:mpv={"volume":1.000000, "mute":false, "channelVolumes":[0.800000, 0.800000], "channelMap":["FL", "FR"]}
Output/Audio:media.role:Notification={"channelVolumes":[0.500000, 0.500000], "mute":false, "channelMap":["FL", "FR"], "volume":1.000000}
Output/Audio:application.name:Muted\sApp={"channelVolumes":[0.200000, 0.200000], "mute":true, "channelMap":["FL", "FR"], "volume":1.000000}
Input/Audio:application.name:discord_capture={"mute":false, "volume":1.000000, "channelVolumes":[1.000000, 1.000000], "channelMap":[]}
Audio/Sink:node.name:auto_null={"channelMap":["FL", "FR"], "channelVolumes":[1.000000, 1.000000], "volume":1.000000, "mute":false}
EOF
  jq -n '[
    {id: 40, type: "PipeWire:Interface:Node", info: {props: {"media.class": "Audio/Sink", "node.name": "alsa_output.x"}, params: {}}},
    {id: 50, type: "PipeWire:Interface:Node", info: {props: {"media.class": "Stream/Output/Audio", "application.name": "Firefox", "media.name": "a video"}, params: {Props: [{volume: 1.0}, {channelVolumes: [0.3, 0.3]}]}}},
    {id: 51, type: "PipeWire:Interface:Node", info: {props: {"media.class": "Stream/Output/Audio", "application.name": "Newapp", "media.name": "x"}, params: {Props: [{channelVolumes: [1.0, 1.0]}]}}},
    {id: 52, type: "PipeWire:Interface:Client", info: {props: {"application.name": "discord"}}}
  ]' >"$STUB_DIR/graph.json"
  : >"$STUB_DIR/log"
  rm -f "$STUB_DIR/standin.json"
}

# run ARGS...: appvol, with its output (both streams) in $out and its status in $rc.
run() {
  out=$(appvol "$@" 2>&1)
  rc=$?
}

# --- the listing -------------------------------------------------------------

fresh
run
check "list: succeeds" test "$rc" -eq 0
check "list: the header" hasre '^NAME +LEVEL +MUTED +NOW$'
check "list: a remembered level" hasre '^discord +40% +- +-$'
check "list: a name with a space" hasre '^WEBRTC VoiceEngine +100% '
check "list: brackets in a name" hasre '^libao\[sd_dummy\] +100% '
check "list: an application id" hasre '^id:mpv +80% '
check "list: the notification role" hasre '^role:Notification +50% '
check "list: muted" hasre '^Muted App +20% +muted +-$'
check "list: a playing stream" hasre '^Firefox +30% +- +playing$'
check "list: a playing stream nothing is remembered for" hasre '^Newapp +100% +- +playing$'
check "list: no capture stream without --all" hasnt 'discord_capture'
check "list: no device without --all" hasnt 'auto_null'
check "list: sorted without regard to case" test "$(grep -oE '^(discord|Firefox|Hades) ' <<<"$out" | tr '\n' ,)" = 'discord ,Firefox ,Hades ,'

run list --all
check "list --all: the kind column" hasre '^NAME +KIND +LEVEL +MUTED +NOW$'
check "list --all: a capture stream" hasre '^discord_capture +input +100% '
check "list --all: a device" hasre '^node:auto_null +device +100% '

run list --json
check "list --json: is JSON" jq -e . <<<"$out"
check "list --json: levels are percentages" test "$(jq -r '.[] | select(.name == "discord") | .level' <<<"$out")" = 40
check "list --json: what is playing" test "$(jq -c '.[] | select(.name == "Firefox") | .playing' <<<"$out")" = '[{"node":50,"level":30}]'
check "list --json: only playback without --all" test "$(jq -r 'map(.direction) | unique | join(",")' <<<"$out")" = output
check "list --json: not remembered yet" test "$(jq -r '.[] | select(.name == "Newapp") | .remembered' <<<"$out")" = false

# With no state file there is nothing remembered, but what is playing is still listed.
APPVOL_STATE=$root/none run list
check "list: no state file lists only what is playing" test "$rc" -eq 0 '&&' hasnt '^discord ' '&&' hasre '^Firefox +30% +- +playing$' '&&' test "$(wc -l <<<"$out")" -eq 3

# --- get ---------------------------------------------------------------------

run get discord
check "get: a level, and the other scale" has 'discord: 40%  [pavucontrol and wpctl show 74%]'
run get Firefox
check "get: playing now" hasre 'playing now$'
run get Newapp
check "get: playing, nothing remembered" hasre '^Newapp: 100% \(playing; nothing remembered yet\)'
run get "Muted App"
check "get: muted" hasre '^Muted App: 20% \(muted\)'
run get nosuch
check "get: an unknown name is exit 1, and says so" test "$rc" -eq 1 '&&' hasre "nothing is remembered for 'nosuch'"

# --- set: through a stand-in stream -------------------------------------------

fresh
run set discord 25
check "set: succeeds and says before and after" test "$rc" -eq 0 '&&' is 'discord: 40% -> 25%'
check "set: starts a silent stream with the name" logged 'pw-cat channels=2 props=\{"application.name":"discord","media.name":"appvol-[0-9]+"\}'
check "set: sets every channel of it" logged 'pw-cli set-param 900 \{ channelVolumes: \[0.25,0.25\] \}'
check "set: the level is written down" written Output/Audio:application.name:discord '0.25,0.25'
check "set: nothing else changed" written Output/Audio:application.name:Firefox '0.300001'
check "set: the stream is stopped afterwards" logged '^pw-cat stopped$' '&&' test ! -e "$STUB_DIR/standin.json"

fresh
run set "libao[sd_dummy]" 10
check "set: a mono stream gets a mono stand-in" logged 'pw-cat channels=1 ' '&&' logged 'channelVolumes: \[0.1\] '
check "set: the mono level is written down" written 'Output/Audio:application.name:libao\osd_dummy\c' '"channelVolumes":\[0.1\]'

fresh
run set "WEBRTC VoiceEngine" 50%
check "set: a name with a space, and a percent sign" test "$rc" -eq 0 '&&' is 'WEBRTC VoiceEngine: 100% -> 50%'
check "set: the name reaches the stand-in whole" logged 'props=\{"application.name":"WEBRTC VoiceEngine",'
check "set: and the key is the escaped one" written 'Output/Audio:application.name:WEBRTC\sVoiceEngine' '0.5,0.5'

fresh
run set id:mpv 30
check "set: id: is the application id" logged 'props=\{"application.id":"mpv",' '&&' written Output/Audio:application.id:mpv '0.3,0.3'
run set role:Notification 20
check "set: role:Notification is the media role" logged 'props=\{"media.role":"Notification",' '&&' written Output/Audio:media.role:Notification '0.2,0.2'

fresh
run set Brandnew 15%
check "set: a name nothing is remembered for" test "$rc" -eq 0 '&&' is 'Brandnew: - -> 15%' '&&' logged 'pw-cat channels=2 '
check "set: it is written down" written Output/Audio:application.name:Brandnew '0.15,0.15'

fresh
run reset discord
check "reset: sets 100" test "$rc" -eq 0 '&&' is 'discord: 40% -> 100%'
run set discord 0
check "set: 0 is allowed" test "$rc" -eq 0 '&&' is 'discord: 100% -> 0%'
run set discord 33.5
check "set: a decimal is allowed" test "$rc" -eq 0 '&&' is 'discord: 0% -> 33.5%' '&&' written Output/Audio:application.name:discord '0.335,0.335'

# --- set: a stream that is already playing -------------------------------------

fresh
run set Firefox 20
check "set: a playing stream is set directly" test "$rc" -eq 0 '&&' is 'Firefox: 30% -> 20%' '&&' logged 'pw-cli set-param 50 \{ channelVolumes: \[0.2,0.2\] \}'
check "set: and no stand-in is started" notlogged '^pw-cat'
check "set: and the level is written down" written Output/Audio:application.name:Firefox '0.2,0.2'

# --- refusals ----------------------------------------------------------------

fresh
for args in "set discord 101" "set discord abc" "set discord -5" "set discord" "set media:foo 10" "set node:foo 10" "set role:Other 10" "set id: 10" "set 10" "get" "reset" "frob" "list extra" "--nonsense"; do
  # Split on purpose: each string is one command line.
  # shellcheck disable=SC2086
  run $args
  check "refused (64): $args" test "$rc" -eq 64
done
run set "" 10
check "refused (64): an empty name" test "$rc" -eq 64
check "refused: and nothing was run" notlogged 'pw-cat|pw-cli'

# --- what can go wrong -------------------------------------------------------

fresh
STUB_NO_SAVE=1 APPVOL_WAIT=1 run set discord 33
check "set: WirePlumber not writing it down is exit 3" test "$rc" -eq 3 '&&' hasre 'WirePlumber did not write the level down within 1 s'
check "set: and the stand-in is stopped all the same" logged '^pw-cat stopped$'

fresh
STUB_DOWN=1 run set discord 33
check "set: no PipeWire is exit 3" test "$rc" -eq 3 '&&' hasre 'cannot reach PipeWire'
check "set: and nothing was started" notlogged 'pw-cat|pw-cli'
STUB_DOWN=1 run list
check "list: no PipeWire still lists what is remembered" test "$rc" -eq 0 '&&' hasre '^discord +40% '

run --help
check "--help: exit 0" test "$rc" -eq 0 '&&' hasre '^usage: appvol'

printf '\n'
if [ "$fails" -eq 0 ]; then
  echo "appvol: all checks passed"
else
  echo "appvol: $fails checks FAILED"
  exit 1
fi
