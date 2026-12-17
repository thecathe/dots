# Drives the built dictation-ctl against the fake voxtype (fake-voxtype.sh), in the Nix
# sandbox. Everything the supervisor decides is checked here, including what the real daemon
# cannot be made to do (a start request that is lost). The real daemon's behaviour that the
# fake models was measured separately; see the comment in fake-voxtype.sh.
#
# CTL = the built dictation-ctl (made with the fake as its voxtype), VOXTYPE = the fake.
: "${CTL:?}" "${VOXTYPE:?}"
set -u
export FAKE=$PWD/fake XDG_RUNTIME_DIR=$PWD/run
mkdir -p "$FAKE" "$XDG_RUNTIME_DIR"
SUP_LOG=$PWD/sup.log
fails=0 passes=0

# `systemctl --user start voxtype-session.service`, as the user manager would run the unit.
cat >"$PWD/fake-systemctl" <<EOF
#!$BASH
[ "\$*" = "--user start voxtype-session.service" ] || { echo "fake-systemctl: unexpected: \$*" >&2; exit 1; }
"$CTL" supervise >>"$SUP_LOG" 2>&1 &
echo \$! >"$PWD/sup.pid"
EOF
chmod +x "$PWD/fake-systemctl"
export DICTATION_SYSTEMCTL=$PWD/fake-systemctl

ctl() { "$CTL" "$@"; }
state() { "$VOXTYPE" status; }
is_state() { [[ $(state) == "$1" ]]; }
waitfor() { local secs=$1 i; shift; for i in $(seq 1 $((secs * 20))); do "$@" && return 0; sleep 0.05; done; return 1; }
sup_alive() { [[ -s $PWD/sup.pid ]] && kill -0 "$(cat "$PWD/sup.pid")" 2>/dev/null; }
no_sup() { ! sup_alive; }
marker() { [[ -e $XDG_RUNTIME_DIR/dictation/session ]]; }
count_log() { grep -c "^$1\$" "$FAKE/log" 2>/dev/null || true; }
sup_said() { grep -q "$1" "$SUP_LOG"; }
speech() { echo 1 >"$FAKE/speech"; }
ok() { if "${@:2}"; then passes=$((passes + 1)); else fails=$((fails + 1)); echo "FAIL: $1" >&2; fi; }
not() { ! "$@"; }

# Followers (`voxtype status --follow`) still running. The test starts none of its own, so
# any left after the supervisor has gone were leaked by it.
followers() {
  local n=0 p
  for p in /proc/[0-9]*; do
    { tr '\0' ' ' <"$p/cmdline" | grep -q 'voxtype status --follow'; } 2>/dev/null && n=$((n + 1))
  done
  echo "$n"
}

# A commit (or any stop) returns before the daemon has acted on it, and the daemon is still
# `recording` for a few milliseconds. To see the NEXT chunk, wait for the transcribing first.
commit_and_wait_for_next_chunk() {
  ctl commit
  waitfor 3 is_state transcribing
  waitfor 5 is_state recording
}

reset() {
  rm -f "$XDG_RUNTIME_DIR/dictation/session" "$XDG_RUNTIME_DIR/dictation/typed" "$FAKE/down" \
    "$FAKE/dup_lines" "$FAKE/empty_lines" "$FAKE/drop_starts" "$FAKE/log"
  : >"$SUP_LOG"
  waitfor 5 no_sup
  echo 0 >"$FAKE/speech"
  # A test may leave the daemon recording (for instance after the daemon was "down").
  if is_state recording; then "$VOXTYPE" record cancel; fi
  waitfor 5 is_state idle
  rm -f "$FAKE/log"
}

"$VOXTYPE" daemon &
daemon=$!
trap 'touch "$FAKE/quit"; kill "$daemon" 2>/dev/null; [[ -s $PWD/sup.pid ]] && kill "$(cat "$PWD/sup.pid")" 2>/dev/null; true' EXIT
waitfor 5 is_state idle || { echo "fake daemon did not come up" >&2; exit 1; }

# --- 1. a session: chunks follow each other, a chunk without speech ends it ---------------
reset
ctl session
ok "1: the supervisor starts a recording by itself" waitfor 3 is_state recording
ok "1: it runs" sup_alive
ok "1: the marker exists" marker
speech; sleep 0.5
ok "1: after the text was typed the next chunk starts" commit_and_wait_for_next_chunk
ok "1: exactly two start requests so far" test "$(count_log start)" = 2
sleep 0.5; ctl commit   # no speech this time
ok "1: a chunk without text ends the session" waitfor 5 no_sup
ok "1: it says why" sup_said 'session ended: nothing was heard'
ok "1: the marker is gone" not marker
sleep 0.3
ok "1: the daemon is idle and no request followed the last chunk" test "$(count_log start)" = 2
no_followers() { [[ $(followers) == 0 ]]; }
ok "1: the follower did not outlive the supervisor" waitfor 3 no_followers

# --- 2. ending a session on purpose commits the chunk and says nothing --------------------
reset
ctl session
waitfor 3 is_state recording
speech; sleep 0.5
ctl session   # the same key again ends it
ok "2: the supervisor exits" waitfor 3 no_sup
ok "2: the marker is gone" not marker
ok "2: ending it was not reported as a failure" not sup_said 'session ended: '
ok "2: the chunk was stopped, not discarded (a stop was sent)" test "$(count_log stop)" -ge 1
ok "2: the chunk's text was typed" waitfor 2 test -e "$XDG_RUNTIME_DIR/dictation/typed"
ok "2: nothing restarts" waitfor 3 is_state idle
sleep 0.5
ok "2: still idle" is_state idle
ok "2: one start request" test "$(count_log start)" = 1

# --- 3. Mod+D: a plain toggle outside a session, ends a session inside one ----------------
reset
ctl dictate
ok "3: Mod+D outside a session starts recording" waitfor 3 is_state recording
ok "3: no session was made" not marker
ctl dictate
ok "3: Mod+D again stops it" waitfor 3 is_state idle
ctl session
waitfor 3 is_state recording
ctl dictate
ok "3: Mod+D during a session ends the session" waitfor 3 no_sup
ok "3: and the marker is gone" not marker

# --- 4. cancel ends a session (recording -> idle without transcribing) --------------------
reset
ctl session
waitfor 3 is_state recording
sleep 0.4
"$VOXTYPE" record cancel
ok "4: a cancelled chunk ends the session" waitfor 3 no_sup
ok "4: it says why" sup_said 'session ended: nothing was heard'

# --- 5. a start request that is lost is repeated, then given up -------------------------
reset
echo 1 >"$FAKE/drop_starts"
ctl session
ok "5: a lost first start is asked for again (3 s later)" waitfor 6 is_state recording
ok "5: that took two requests" test "$(count_log start)" = 2
ctl session
waitfor 3 no_sup
reset
echo 99 >"$FAKE/drop_starts"
ctl session
ok "5: three lost requests end the session" waitfor 15 no_sup
ok "5: it says why" sup_said 'session ended: voxtype would not start recording'
ok "5: it asked three times, no more" test "$(count_log start)" = 3

# --- 6. the daemon goes away ---------------------------------------------------------------
reset
ctl session
waitfor 3 is_state recording
touch "$FAKE/down"
ok "6: the session ends" waitfor 3 no_sup
ok "6: it says why" sup_said 'session ended: voxtype is not running'
ok "6: the marker is gone" not marker
if ctl session; then rc=0; else rc=$?; fi
ok "6: asking for a session while the daemon is down fails" test "$rc" != 0
ok "6: and leaves no marker behind" not marker
rm -f "$FAKE/down"
waitfor 3 is_state idle

# --- 7. the follower's quirks: repeated lines, empty-state lines -------------------------
reset
touch "$FAKE/dup_lines" "$FAKE/empty_lines"
ctl session
waitfor 3 is_state recording
speech; sleep 0.5
ok "7: with repeated and empty lines the next chunk still starts once" commit_and_wait_for_next_chunk
sleep 0.5
ok "7: exactly two start requests" test "$(count_log start)" = 2
ctl session
waitfor 3 no_sup

# --- 8. a session asked for while a plain dictation is recording adopts that recording -----
reset
"$VOXTYPE" record start
waitfor 3 is_state recording
rm -f "$XDG_RUNTIME_DIR/dictation/typed"
ctl session
speech; sleep 0.5
ok "8: the adopted chunk is followed by another" commit_and_wait_for_next_chunk
ok "8: the supervisor did not add a start of its own for the adopted chunk" test "$(count_log start)" = 2
ctl session
waitfor 3 no_sup

# --- 9. asked for while the daemon is busy transcribing: recording starts at idle ----------
reset
"$VOXTYPE" record start
waitfor 3 is_state recording
speech; sleep 0.4; "$VOXTYPE" record stop
waitfor 2 is_state transcribing
ctl session
ok "9: the supervisor waits and then starts recording" waitfor 3 is_state recording
ctl session
waitfor 3 no_sup

# --- 10. the controller's own interface ---------------------------------------------------
if ctl nonsense 2>/dev/null; then rc=0; else rc=$?; fi
ok "10: an unknown command is a usage error" test "$rc" = 2

echo "$passes passed, $fails failed"
[[ $fails -eq 0 ]]
