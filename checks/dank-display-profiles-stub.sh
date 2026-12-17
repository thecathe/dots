# A stand-in `dms` for checks/dank-display-profiles.nix. State lives in the directory $STUB_DIR:
#   profiles.txt  what `dms ipc call outputs listProfiles` prints (default: "No profiles configured")
#   auto          the automatic-selection word `outputs status` reports (default: off)
#   calls.log     one line per call that changes something: setProfile NAME, cycleProfile,
#                 toggleAuto, toast LEVEL TEXT
dir=${STUB_DIR:?STUB_DIR is not set}

case "$1 $2 $3" in
"ipc call outputs")
  case "$4" in
  listProfiles) cat "$dir/profiles.txt" 2>/dev/null || echo "No profiles configured" ;;
  status) printf 'auto: %s\nactive: none\n' "$(cat "$dir/auto" 2>/dev/null || echo off)" ;;
  setProfile)
    echo "setProfile $5" >>"$dir/calls.log"
    echo "PROFILE_SET_SUCCESS:$5"
    ;;
  cycleProfile)
    echo "cycleProfile" >>"$dir/calls.log"
    echo "PROFILE_SET_SUCCESS:Next"
    ;;
  toggleAuto)
    echo "toggleAuto" >>"$dir/calls.log"
    echo "auto: on"
    ;;
  *) exit 3 ;;
  esac
  ;;
"ipc call toast")
  echo "toast $4 $5" >>"$dir/calls.log"
  ;;
*)
  echo "dms stub: unexpected call: $*" >&2
  exit 3
  ;;
esac
