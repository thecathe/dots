# A stand-in for voxtype, only as far as dictation-ctl uses it. It models the daemon as it
# was measured with the real binary (devlog dots/voice-dictation.md, "Continuous
# dictation"):
#   - states: idle, recording, transcribing (which covers the typing as well)
#   - start: honoured when idle; dropped while transcribing; QUEUED while typing and
#     fired when the daemon is idle; ignored while recording
#   - stop: ends a recording (a recording under 0.3 s goes straight to idle); no-op otherwise
#   - cancel: recording -> idle
#   - a chunk goes recording -> transcribing -> idle; if it contains speech the daemon runs
#     its pre_output_command just before typing, which here touches $XDG_RUNTIME_DIR/dictation/typed
#   - `status --follow` prints one JSON line for each change, with the `alt` field
# Knobs, as files in $FAKE: speech (1 = the next chunk has speech), drop_starts (N = lose the
# next N start requests while idle), down (the daemon is not running), dup_lines (the follower
# repeats every line), empty_lines (it prints an empty-state line before every change, like the
# real one does now and then), log (every command received).
: "${FAKE:?}" "${XDG_RUNTIME_DIR:?}"

now_ms() { echo $((${EPOCHREALTIME/./} / 1000)); }

reported() {
  if [[ -e $FAKE/down ]]; then
    echo stopped
  else
    cat "$FAKE/state" 2>/dev/null || echo stopped
  fi
}

daemon() {
  local phase=idle since queued=0 cmd speech now
  since=$(now_ms)
  set_state() { printf '%s' "$1" >"$FAKE/state.tmp" && mv "$FAKE/state.tmp" "$FAKE/state"; }
  set_state idle
  while [[ ! -e $FAKE/quit ]]; do
    now=$(now_ms)
    if [[ -s $FAKE/cmds ]]; then
      mv "$FAKE/cmds" "$FAKE/cmds.proc"
      while IFS= read -r cmd; do
        case $cmd in
          start)
            if [[ $phase == idle ]]; then
              if [[ -s $FAKE/drop_starts ]] && (($(<"$FAKE/drop_starts") > 0)); then
                echo $(($(<"$FAKE/drop_starts") - 1)) >"$FAKE/drop_starts"
              else
                phase=recording since=$now
                set_state recording
              fi
            elif [[ $phase == typing ]]; then
              queued=1
            fi
            ;;
          stop)
            if [[ $phase == recording ]]; then
              if ((now - since < 300)); then
                phase=idle
                set_state idle
              else
                phase=transcribing since=$now
                set_state transcribing
              fi
            fi
            ;;
          cancel)
            if [[ $phase == recording ]]; then
              phase=idle
              set_state idle
            fi
            ;;
        esac
      done <"$FAKE/cmds.proc"
    fi
    case $phase in
      transcribing)
        if ((now - since >= 200)); then
          speech=0
          [[ -e $FAKE/speech ]] && speech=$(<"$FAKE/speech")
          echo 0 >"$FAKE/speech"
          if [[ $speech == 1 ]]; then
            mkdir -p "$XDG_RUNTIME_DIR/dictation"
            : >"$XDG_RUNTIME_DIR/dictation/typed"
            phase=typing since=$now
          else
            phase=idle
            set_state idle
          fi
        fi
        ;;
      typing)
        if ((now - since >= 300)); then
          phase=idle
          set_state idle
          if ((queued)); then
            queued=0
            echo start >>"$FAKE/cmds"
          fi
        fi
        ;;
    esac
    sleep 0.02
  done
}

follow() {
  local last="" cur
  while true; do
    cur=$(reported)
    if [[ $cur != "$last" ]]; then
      if [[ -e $FAKE/empty_lines && -n $last ]]; then
        printf '{"text": "", "alt": "", "class": "", "tooltip": ""}\n'
      fi
      printf '{"text": "", "alt": "%s", "class": "%s", "tooltip": ""}\n' "$cur" "$cur"
      if [[ -e $FAKE/dup_lines ]]; then
        printf '{"text": "", "alt": "%s", "class": "%s", "tooltip": ""}\n' "$cur" "$cur"
      fi
      last=$cur
    fi
    sleep 0.03
  done
}

case ${1:-} in
  daemon) daemon ;;
  status)
    if [[ ${2:-} == --follow ]]; then follow; else reported; fi
    ;;
  record)
    if [[ -e $FAKE/down ]]; then
      echo "Error: voxtype daemon is not running" >&2
      exit 1
    fi
    echo "$2" >>"$FAKE/log"
    case $2 in
      toggle)
        if [[ $(reported) == recording ]]; then echo stop >>"$FAKE/cmds"; else echo start >>"$FAKE/cmds"; fi
        ;;
      start | stop | cancel) echo "$2" >>"$FAKE/cmds" ;;
    esac
    ;;
  *)
    echo "fake voxtype: unexpected: $*" >&2
    exit 2
    ;;
esac
