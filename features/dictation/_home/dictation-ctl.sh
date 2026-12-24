# The body of `dictation-ctl` (session.nix prepends the variables it needs: `voxtype`,
# `systemctl`, `unit` and `subdir`, all store paths or fixed names).
#
#   dictate    one dictation (what plain voxtype `record toggle` does), or, while a
#              continuous session runs, end it
#   session    start a continuous session, or end the running one
#   commit     type what has been said so far and keep listening
#   supervise  what the session's unit runs: keep recording, chunk after chunk
#
# A session is voxtype recording again every time it finishes typing a chunk. voxtype
# itself stops a recording only on request, at its length limit (audio.max_duration_secs,
# 3 minutes here) or when cancelled, so the supervisor watches `voxtype status --follow` and, each
# time the daemon goes idle, starts the next chunk. It runs in a unit of its own so the
# journal shows what it decided and systemd stops it, follower included, with the daemon.
#
# What the real daemon does, as seen with the real binary, a virtual microphone and a fake
# typing tool (the devlog entry dots/voice-dictation.md, "Continuous dictation"):
#   - A chunk ends recording -> transcribing -> idle, with the text typed in between. A
#     silent or noisy chunk goes the same way and types nothing: the model returns empty
#     text, and voxtype's silence detection is off. So the state alone cannot say whether
#     anything was heard; the daemon's `pre_output_command` hook (set by the module) touches
#     $typed just before it types, and only then.
#   - A cancel, or a recording under 0.3 s, goes recording -> idle without transcribing.
#   - A start sent while the daemon is transcribing is dropped; one sent while it types is
#     queued and fires at idle. Either way nothing is recorded until it is idle, so a start
#     is sent at the idle line, when it is certain to be honoured.
#   - A start while recording, and a stop while idle, do nothing.
# Rules that follow: a chunk that typed text is followed by another; a chunk that did not
# (silence, a cancel, a tap) ends the session, so a forgotten session closes the
# microphone instead of listening to an empty room all day.

: "${XDG_RUNTIME_DIR:?dictation-ctl needs a user session (XDG_RUNTIME_DIR is not set)}"
dir=$XDG_RUNTIME_DIR/$subdir
marker=$dir/session   # exists while a session is wanted; removing it asks the supervisor to finish
typed=$dir/typed      # touched by the daemon's pre_output_command whenever it is about to type

log() { printf 'dictation-ctl: %s\n' "$*" >&2; }
say() { notify-send --app-name Dictation "$@" || true; }
wanted() { [[ -e $marker ]]; }

# Ask the session to finish and commit what has been said. `record stop` does nothing when
# the daemon is not recording, so this is also right between two chunks.
end_session() {
  rm -f "$marker"
  "$voxtype" record stop || true
}

dictate() {
  if wanted; then
    end_session
  else
    exec "$voxtype" record toggle
  fi
}

session() {
  if wanted; then
    end_session
    return
  fi
  case $("$voxtype" status 2>/dev/null || true) in
    idle | recording | transcribing | streaming) ;;
    *)
      say "Dictation is not running" "voxtype.service is down. See: systemctl --user status voxtype"
      exit 1
      ;;
  esac
  mkdir -p "$dir"
  : > "$marker"
  rm -f "$typed"
  if ! "$systemctl" --user start "$unit"; then
    rm -f "$marker"
    say "Could not start the dictation session" "See: journalctl --user -u $unit"
    exit 1
  fi
}

commit() {
  "$voxtype" record stop
}

# The supervisor's state, kept at script level so the helper below can change it.
prev=""        # the last distinct state seen
chunk=0        # 1 once a recording has been seen since the last idle
asked=0        # epoch seconds of an unanswered `record start`, else 0
tries=0
reason=""      # why the session ended, when it was not asked to
gap0=0         # microseconds at the moment the last chunk stopped

# Start the next chunk. It is only honoured when the daemon is idle, which it is when
# this is called from the idle line.
start_chunk() {
  "$voxtype" record start || return 1
  asked=$(date +%s)
  # The session may have been ended while the request was in flight. Do not leave a
  # recording behind with nobody to restart it: stop it at once.
  wanted || "$voxtype" record stop || true
}

supervise() {
  mkdir -p "$dir"
  : > "$marker"   # a session started by hand (systemctl --user start) is a session too
  # exec, so that FOLLOW_PID is the follower itself: killed through a subshell it would
  # be left running (reparented to the user manager) until the daemon's next state change.
  coproc FOLLOW { exec "$voxtype" status --follow --format json; }
  trap 'kill "$FOLLOW_PID" 2>/dev/null || true; rm -f "$marker"' EXIT
  log "session started"

  local line alt rc now ms
  while true; do
    alt=""
    if IFS= read -r -t 1 -u "${FOLLOW[0]}" line; then
      alt=$(jq -r '.alt // ""' <<<"$line" 2>/dev/null) || alt=""
    else
      rc=$?
      if ((rc <= 128)); then
        reason="the voxtype status stream ended"
        break
      fi
    fi
    # Asked to finish (the session key, Mod+D): leave without reading into what the
    # request did to the daemon. This is checked after the read on purpose: ending a
    # session stops the recording, and a chunk stopped within 0.3 s of starting goes
    # straight to idle, which would otherwise be read as "nothing was heard".
    wanted || break
    now=$(date +%s)

    # An empty alt happens when the daemon rewrites its state file (truncate, then write);
    # a repeated state is not a change. Neither is acted on.
    if [[ -n $alt && $alt != "$prev" ]]; then
      prev=$alt
      case $alt in
        recording | streaming)
          if ((!chunk)); then
            rm -f "$typed" # a file from an earlier dictation says nothing about this chunk
            if ((gap0)); then
              ms=$(((${EPOCHREALTIME//[^0-9]/} - gap0) / 1000))
              log "listening again; the daemon was deaf for $ms ms"
            else
              log "listening"
            fi
          fi
          chunk=1 asked=0 tries=0
          ;;
        transcribing)
          gap0=${EPOCHREALTIME//[^0-9]/}
          ;;
        stopped)
          reason="voxtype is not running"
          break
          ;;
        idle)
          if ((chunk)) && [[ ! -e $typed ]]; then
            reason="nothing was heard"
            break
          fi
          rm -f "$typed"
          chunk=0
          if ! start_chunk; then
            reason="voxtype would not start recording"
            break
          fi
          ;;
      esac
    elif ((asked)) && [[ $prev == idle ]] && ((now - asked >= 3)); then
      # Idle for 3 s after a start request: it was lost. Ask again, a few times.
      if ((++tries >= 3)); then
        reason="voxtype would not start recording"
        break
      fi
      log "no recording after a start request; asking again"
      start_chunk || {
        reason="voxtype would not start recording"
        break
      }
    fi
  done

  # Only a session that ended on its own is worth a notification. If the marker went
  # while the last event was being handled, the user ended it.
  if [[ -n $reason ]] && wanted; then
    log "session ended: $reason"
    say "Dictation session ended" "${reason^}."
  else
    log "session ended"
  fi
}

case ${1:-} in
  dictate) dictate ;;
  session) session ;;
  commit) commit ;;
  supervise) supervise ;;
  *)
    echo "usage: dictation-ctl dictate|session|commit|supervise" >&2
    exit 2
    ;;
esac
