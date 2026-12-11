#!/usr/bin/env bash
# Behaviour of what `group move` and `group doctor --fix` do with Claude Code's
# own file, ~/.claude.json (here a throwaway one under a throwaway $HOME): the
# keys of `projects` at or below the old place and the elements of the
# `githubRepoPaths` lists follow, by prefix (a sibling whose name starts with the
# place's is not touched), nothing else in the file changes, the file keeps its
# mode and its key order, a copy is made first (mode 600, the newest three kept),
# and no value is ever printed (a secret planted in the file is in no output). A
# session open anywhere leaves the step, said, and `doctor --fix` finishes it
# once none is, also for a move that renamed the folder; a key at the new place
# is left and merged only with --merge-claude (what the new entry has stays, the
# lists are united, the servers merged by name); a file that is not JSON, that
# changes under the rewrite, or whose rewrite would change anything else, is left.
# `doctor --fix` finds a repository moved by hand through `githubRepoPaths` and
# the clone's name, and guesses nothing else. Run by checks/group.nix (group,
# repos, git and jq on PATH); run by hand the same way, in a PID namespace of
# its own (`unshare -Urpf --mount-proc`), since a `claude` running on the
# machine counts as an open session.
set -u

root=$(mktemp -d)
pids=()
cleanup() {
  local p c
  for p in "${pids[@]}"; do
    for c in $(cat "/proc/$p/task/$p/children" 2>/dev/null); do kill "$c" 2>/dev/null; done
    kill "$p" 2>/dev/null
  done
  rm -rf "$root"
}
trap cleanup EXIT
export HOME=$root/home GIT_CONFIG_NOSYSTEM=1
unset XDG_CACHE_HOME CLAUDE_CONFIG_DIR GROUP_CLAUDE_JSON NO_COLOR
mkdir -p "$HOME"
git config --global user.name tester
git config --global user.email tester@example.invalid
git config --global init.defaultBranch main
git config --global protocol.file.allow always # local submodule URLs
git config --global core.editor false

fails=0
ok() { printf 'ok    %s\n' "$1"; }
bad() {
  printf 'FAIL  %s\n' "$1"
  # What the command under test said last, to read the failure by.
  [ -z "${out:-}" ] || sed 's/^/        | /' <<<"$out" | cut -c1-220
  fails=$((fails + 1))
}
# check NAME CONDITION...: conditions joined by a quoted '&&', every one must hold.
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
not() { ! "$@"; }
has() { grep -qxF -- "$1" <<<"$out"; }  # has LINE: exactly that line in the last output
hasf() { grep -qF -- "$1" <<<"$out"; }  # hasf TEXT: the last output holds the text
hasre() { grep -qE -- "$1" <<<"$out"; } # hasre REGEX: a line of it matches
nblocks() { grep -c '^claude.json  ' <<<"$out"; }
# run COMMAND...: the last output (both streams) in $out, its status in $code, and
# a copy in all.out, which is searched for the secret at the end.
run() {
  out=$("$@" 2>&1)
  code=$?
  printf '%s\n' "$out" >>"$root/all.out"
}
commit() { # commit DIR FILE CONTENT MESSAGE
  printf '%s\n' "$3" >"$1/$2"
  git -C "$1" add "$2"
  git -C "$1" commit -q -m "$4"
}
R=$root/remotes
mkdir -p "$R"
remote() { # remote NAME: a bare repository with one commit
  git init -q --bare "$R/$1.git"
  git clone -q "$R/$1.git" "$root/seed-$1" 2>/dev/null
  commit "$root/seed-$1" f 1 one
  git -C "$root/seed-$1" push -q origin main
}

# The tree: git/o/<name> under the home, `repos` reading it; a store that is a
# scratch repository, so that nothing but scratch is ever written; Claude's
# directory is the home's own, and so is ~/.claude.json.
O=$HOME/git/o
mkdir -p "$O"
export REPOS_ROOT=$HOME/git REPOS_OWNERS='["o"]' REPOS_NESTED_OWNERS='["o"]'
store=$root/store
git init -q "$store"
git -C "$store" commit -q --allow-empty -m start
export GROUP_STORE=$store GROUP_STORE_FILE='{host}/groups.conf' GROUP_HOST=lap
export GROUP_REPOS_ROOT=$HOME/git GROUP_REPOS=repos GROUP_CLAUDE_DIR=$HOME/.claude
export GROUP_REGISTRY="" GROUP_MENTIONS="" GROUP_REWRITE="" GROUP_PROSE=""
CL=$GROUP_CLAUDE_DIR
CJ=$HOME/.claude.json
BK=$HOME/.cache/group/claude-backup
PEND=$HOME/.cache/group/claude-json-pending
mkdir -p "$CL"
names="alpha alphax beta gamma delta eps zeta theta iota kappa lambda mu nu xi pi rho tau upsilon phi sigma chi psi"
for n in $names; do remote "$n"; done
for n in alpha alphax beta gamma delta eps zeta theta iota kappa lambda mu nu xi chi psi; do git clone -q "$R/$n.git" "$O/$n"; done
mv "$O/alphax" "$O/alpha-x"
M=$O/moved # the group the clones move into: `repos` lists what a group records
group new "$M" >/dev/null
git -C "$O/alpha" worktree add -q -b wb "$O/alpha-wb"
mkdir -p "$O/alpha/lib"

# --- fixtures.
canary=CANARY-SECRET-7f3a91
base() { # base: a file as Claude Code writes one, with a secret in more than one place; a key and a list for each clone that is where it was
  local n present=()
  for n in gamma delta eps zeta theta iota kappa lambda mu nu xi chi psi; do
    [ -d "$O/$n/.git" ] && present+=("$n")
  done
  jq -n --arg O "$O" --arg c "$canary" --argjson present "$(printf '%s\n' "${present[@]}" | jq -R . | jq -s -c .)" '{
    numStartups: 42,
    userID: ("user-" + $c),
    oauthAccount: {emailAddress: ("me@" + $c + ".invalid"), billing: {tier: 2}},
    tengu_flag: 1.50,
    bigNumber: 12345678901234567890,
    cachedConfig: {"a b": [1, 2, {"c": null}]},
    projects: ({
      ($O + "/alpha"): {allowedTools: ["Bash(ls)", "Read"], enabledMcpjsonServers: ["x"], mcpServers: {srv: {command: "x", env: {TOKEN: $c}}}, hasTrustDialogAccepted: true, lastCost: 0.1234},
      ($O + "/alpha/lib"): {hasTrustDialogAccepted: true, lastSessionId: "s-lib"},
      ($O + "/alpha-wb"): {hasTrustDialogAccepted: true, lastSessionId: "s-wb"},
      ($O + "/alpha-x"): {hasTrustDialogAccepted: false, lastSessionId: "s-x"},
      ($O + "/alpha.bak"): {lastSessionId: "s-bak"},
      ($O + "/beta"): {hasTrustDialogAccepted: true, mcpServers: {b: {headers: {Authorization: ("Bearer " + $c)}}}}
    } + ($present | map({key: ($O + "/" + .), value: {lastSessionId: ("s-" + .)}}) | from_entries)),
    githubRepoPaths: ({
      "remotes/alpha": [($O + "/alpha"), ($O + "/alpha-wb")],
      "remotes/beta": [($O + "/beta"), ($O + "/beta"), 7, null],
      "remotes/odd": "not a list",
      "remotes/dup": [($O + "/elsewhere"), ($O + "/elsewhere")]
    } + ($present | map({key: ("remotes/" + .), value: [($O + "/" + .)]}) | from_entries))
  }' >"$CJ"
}
handbase() { # handbase: and the entries of the clones that are moved by hand, one that is gone for good, and a worktree long deleted
  jq --arg O "$O" --arg R "$root" '
    .projects += {($O + "/pi"): {lastSessionId: "s-pi", hasTrustDialogAccepted: true}, ($O + "/pi/src"): {lastSessionId: "s-pi-src"}, ($O + "/rho"): {lastSessionId: "s-rho"},
      ($O + "/tau"): {lastSessionId: "s-tau"}, ($O + "/upsilon"): {lastSessionId: "s-ups"}, ($R + "/far/old-worktree"): {lastSessionId: "s-gone"}, "/nowhere/anything": {lastSessionId: "s-nowhere"}}
    | .githubRepoPaths += {"remotes/pi": [$O + "/pi"], "remotes/rho": [$O + "/rho"], "remotes/tau": [$O + "/tau", $R + "/far/old-worktree"], "remotes/upsilon": [$O + "/upsilon"]}' "$CJ" >"$root/cj.tmp" && mv "$root/cj.tmp" "$CJ"
}
h() { md5sum <"$CJ" | cut -d' ' -f1; }                           # the file as it is
rest() { jq -S -c 'del(.projects, .githubRepoPaths)' "$CJ"; }    # everything but the two keys
pkeys() { jq -r '.projects | keys_unsorted[]' "$CJ"; }           # the keys of projects, in the file's order
has_key() { jq -e --arg k "$1" '.projects | has($k)' "$CJ" >/dev/null; }
paths() { jq -r --arg k "$1" '.githubRepoPaths[$k] | map(tostring) | join(",")' "$CJ"; }
nbk() { find "$BK" -mindepth 2 -maxdepth 2 -name claude.json 2>/dev/null | wc -l; }
newest() { find "$BK" -mindepth 2 -maxdepth 2 -name claude.json 2>/dev/null | LC_ALL=C sort | tail -n 1; } # the newest copy
leftover() { find "$HOME" -maxdepth 1 -name '.claude.json.group*' | wc -l; }
mkdir -p "$root/bin"
cp "$(command -v bash)" "$root/bin/claude"
sit() { # sit DIR: a process named claude in DIR until stopped; its pid in $pid
  local i
  (cd "$1" && exec "$root/bin/claude" -c 'sleep 100; :') >/dev/null 2>&1 &
  pid=$!
  pids+=("$pid")
  for i in $(seq 1 100); do
    if [ "$(cat "/proc/$pid/comm" 2>/dev/null)" = claude ]; then break; fi
    sleep 0.05
  done
}
stop() { # stop PID: end that process and wait for it
  local c
  for c in $(cat "/proc/$1/task/$1/children" 2>/dev/null); do kill "$c" 2>/dev/null; done
  kill "$1" 2>/dev/null
  wait "$1" 2>/dev/null
}

# --- a move: the keys and the lists follow, by prefix; nothing else changes.
base
chmod 640 "$CJ"
before=$(h)
rest0=$(rest)
order0=$(pkeys)
run group move -n "$O/alpha" "$M/alpha"
check "-n: says what it would rewrite, per place, with the keys, and changes nothing" [ "$code" -eq 0 ] '&&' [ "$(h)" = "$before" ] '&&' [ -d "$O/alpha/.git" ] '&&' [ "$(nblocks)" -eq 1 ] '&&' \
  hasre '^claude.json  ~/.claude.json$' '&&' hasre '^  ~/git/o/alpha → ~/git/o/moved/alpha: 2 project key\(s\), 1 repo path\(s\)$' '&&' \
  hasre '^  ~/git/o/alpha-wb → ~/git/o/moved/alpha-wb: 1 project key\(s\), 1 repo path\(s\)$' '&&' hasre '^    ~/git/o/alpha/lib → ~/git/o/moved/alpha/lib$' '&&' \
  hasre '^  → would rewrite 3 project key\(s\) and 2 repo path\(s\)$' '&&' [ ! -e "$BK" ]
run group move "$O/alpha" "$M/alpha"
check "move: the clone moved, exit 0, one block about the file" [ "$code" -eq 0 ] '&&' [ -d "$M/alpha/.git" ] '&&' [ -d "$M/alpha-wb" ] '&&' [ "$(nblocks)" -eq 1 ] '&&' \
  hasre '^  → rewrote 3 project key\(s\) and 2 repo path\(s\) \(a copy of the file from before is in ~/.cache/group/claude-backup/[^/]*/claude.json\)$'
check "move: the key of the clone, of a directory below it and of its worktree follow" has_key "$M/alpha" '&&' has_key "$M/alpha/lib" '&&' has_key "$M/alpha-wb" '&&' not has_key "$O/alpha" '&&' not has_key "$O/alpha/lib" '&&' not has_key "$O/alpha-wb"
check "move: a sibling whose name starts with it, and a dotted one, stay" has_key "$O/alpha-x" '&&' has_key "$O/alpha.bak" '&&' has_key "$O/beta" '&&' [ "$(jq -r --arg k "$O/alpha-x" '.projects[$k].lastSessionId' "$CJ")" = s-x ]
check "move: a moved entry is what it was (its secret server too), the order of the keys is kept" [ "$(jq -r --arg k "$M/alpha" '.projects[$k].mcpServers.srv.env.TOKEN' "$CJ")" = "$canary" ] '&&' \
  [ "$(jq -c --arg k "$M/alpha" '.projects[$k] | del(.mcpServers)' "$CJ")" = '{"allowedTools":["Bash(ls)","Read"],"enabledMcpjsonServers":["x"],"hasTrustDialogAccepted":true,"lastCost":0.1234}' ] '&&' \
  [ "$(pkeys | sed "s#^$M/alpha/lib\$#$O/alpha/lib#; s#^$M/alpha-wb\$#$O/alpha-wb#; s#^$M/alpha\$#$O/alpha#")" = "$order0" ]
check "move: the lists follow, one that did not change is as it was (its repeat, its numbers and null too)" [ "$(paths remotes/alpha)" = "$M/alpha,$M/alpha-wb" ] '&&' \
  [ "$(paths remotes/beta)" = "$O/beta,$O/beta,7,null" ] '&&' [ "$(paths remotes/dup)" = "$O/elsewhere,$O/elsewhere" ] '&&' [ "$(jq -r '.githubRepoPaths["remotes/odd"]' "$CJ")" = "not a list" ]
check "move: nothing else in the file changed" [ "$(rest)" = "$rest0" ] '&&' [ "$(jq -c '.bigNumber, .tengu_flag' "$CJ" | paste -sd, -)" = "12345678901234567890,1.50" ]
check "move: the file keeps its mode, no temporary file is left, the copy is mode 600 and what the file was" [ "$(stat -c %a "$CJ")" = 640 ] '&&' [ "$(leftover)" -eq 0 ] '&&' [ "$(nbk)" -eq 1 ] '&&' \
  [ "$(md5sum <"$(find "$BK" -name claude.json)" | cut -d' ' -f1)" = "$before" ] '&&' [ "$(stat -c %a "$(find "$BK" -name claude.json)")" = 600 ] '&&' [ ! -e "$PEND" ]
run group move "$M/alpha" "$O/alpha"
check "move back: the keys follow again, a second copy is made" [ "$code" -eq 0 ] '&&' has_key "$O/alpha" '&&' has_key "$O/alpha/lib" '&&' not has_key "$M/alpha" '&&' [ "$(nbk)" -eq 2 ] '&&' [ "$(rest)" = "$rest0" ]

# --- the list is deduplicated where it changed; the copies are kept three at a time.
jq --arg m "$M/delta" '.githubRepoPaths["remotes/delta"] += [$m]' "$CJ" >"$root/cj.tmp" && mv "$root/cj.tmp" "$CJ" # its new place is on the list already
run group move "$O/delta" "$M/delta"
check "list: a path that becomes one the list has already is there once" [ "$code" -eq 0 ] '&&' [ "$(paths remotes/delta)" = "$M/delta" ] '&&' has_key "$M/delta" '&&' [ "$(nbk)" -eq 3 ]
run group move "$O/gamma" "$M/gamma"
check "copies: only the newest three are kept" [ "$code" -eq 0 ] '&&' [ "$(nbk)" -eq 3 ] '&&' [ "$(find "$BK" -mindepth 1 -maxdepth 1 | wc -l)" -le 3 ]
run group move "$O/chi" "$M/chi"
run group move "$O/psi" "$M/psi"
check "copies: still three after more" [ "$(nbk)" -eq 3 ] '&&' [ "$(find "$BK" -mindepth 2 -name claude.json -exec stat -c %a {} + | sort -u)" = 600 ]

# --- nothing to say when the file names none of the places, or is not there.
base
jq --arg k "$O/xi" 'del(.projects[$k]) | del(.githubRepoPaths["remotes/xi"])' "$CJ" >"$root/cj.tmp" && mv "$root/cj.tmp" "$CJ" # no key for it at all
before=$(h)
nw=$(newest)
run group move "$O/xi" "$M/xi"
check "none: a file that names no such place is not touched, no block" [ "$code" -eq 0 ] '&&' [ -d "$M/xi/.git" ] '&&' [ "$(h)" = "$before" ] '&&' [ "$(nblocks)" -eq 0 ] '&&' [ "$(newest)" = "$nw" ]
mv "$CJ" "$root/claude.json.kept"
run group move "$M/xi" "$O/xi"
check "none: no file at all, nothing said" [ "$code" -eq 0 ] '&&' [ "$(nblocks)" -eq 0 ] '&&' [ ! -e "$CJ" ]
mv "$root/claude.json.kept" "$CJ"

# --- a place that is not JSON, or an entry the move may not touch.
base
printf '{"projects": {"%s/theta": {"mcpServers": {"s": {"env": {"TOKEN": "%s"\n' "$O" "$canary" >"$CJ" # cut off in the middle, as a session writing it may leave it
before=$(h)
run group move "$O/theta" "$M/theta"
check "not JSON: the file is left, said, exit 1; the repository moved; no value printed" [ "$code" -eq 1 ] '&&' [ "$(h)" = "$before" ] '&&' [ -d "$M/theta/.git" ] '&&' \
  hasre '^  ✗ left as it is: it is not valid JSON \(a session may be writing it just now\)$' '&&' hasre '^the move itself is done' '&&' [ "$(leftover)" -eq 0 ]
run group move "$M/theta" "$O/theta"
base

# --- --no-claude leaves the file with the folders.
before=$(h)
run group move --no-claude "$O/iota" "$M/iota"
check "--no-claude: the repository moves, the file is not touched, no block" [ "$code" -eq 0 ] '&&' [ -d "$M/iota/.git" ] '&&' [ "$(h)" = "$before" ] '&&' [ "$(nblocks)" -eq 0 ]
run group move "$M/iota" "$O/iota"

# --- the file is found where CLAUDE_CONFIG_DIR and GROUP_CLAUDE_JSON say.
mkdir -p "$root/cfg"
cp "$CJ" "$root/cfg/.claude.json"
before=$(h)
run env CLAUDE_CONFIG_DIR="$root/cfg" group move "$O/kappa" "$M/kappa"
check "CLAUDE_CONFIG_DIR: its .claude.json is the one rewritten" [ "$code" -eq 0 ] '&&' [ "$(h)" = "$before" ] '&&' [ "$(jq -r --arg k "$M/kappa" '.projects | has($k)' "$root/cfg/.claude.json")" = true ] '&&' hasre '^claude.json  .*/cfg/.claude.json$'
cp "$root/cfg/.claude.json" "$root/other.json"
run env CLAUDE_CONFIG_DIR="$root/cfg" GROUP_CLAUDE_JSON="$root/other.json" group move "$M/kappa" "$O/kappa"
check "GROUP_CLAUDE_JSON: that file is the one rewritten, and it wins" [ "$code" -eq 0 ] '&&' [ "$(h)" = "$before" ] '&&' [ "$(jq -r --arg k "$O/kappa" '.projects | has($k)' "$root/other.json")" = true ]
check "CLAUDE_CONFIG_DIR: ...and what GROUP_CLAUDE_JSON names wins over it, so its file is as it was" [ "$(jq -r --arg k "$M/kappa" '.projects | has($k)' "$root/cfg/.claude.json")" = true ]

# --- an open session, anywhere, leaves the step; `doctor --fix` finishes it.
base
sit "$O/mu" # a session in another project: not in what moves
sp=$pid
before=$(h)
nw=$(newest)
run group move -n "$O/zeta" "$M/zeta"
check "session -n: says it would be left, names the session, exit 1" [ "$code" -eq 1 ] '&&' hasre '^the move itself would be done; what is keyed by its place would not all be carried along' '&&' [ "$(h)" = "$before" ] '&&' hasre '^  ✗ would be left as it is: a Claude Code session is open, and this file is shared by all of them' '&&' \
  hasre "^  pid $sp \\(a claude process, no registry file\\), in ~/git/o/mu\$" '&&' hasre '^  → group doctor --fix does this once no Claude Code session is open$' '&&' [ ! -e "$PEND" ]
run group move "$O/zeta" "$M/zeta"
check "session: the repository moved, the file left, exit 1, said, nothing written" [ "$code" -eq 1 ] '&&' [ -d "$M/zeta/.git" ] '&&' [ "$(h)" = "$before" ] '&&' [ "$(newest)" = "$nw" ] '&&' \
  hasre '^  ✗ left as it is: a Claude Code session is open' '&&' hasre '^the move itself is done'
check "session: the pair is kept for doctor" [ "$(cat "$PEND")" = "$(printf '%s\t%s' "$O/zeta" "$M/zeta")" ]
run group doctor --only claudejson
check "session: doctor reports the pair, and the command that does it" [ "$code" -eq 1 ] '&&' hasre '^claudejson  ~/git/o/zeta$' '&&' hasf '~/.claude.json names it (1 project key(s), 1 repo path(s)) and it is gone' '&&' hasre '^  → group doctor --fix \(rewrites them, once no Claude Code session is open\)$'
run group doctor --fix --only claudejson
check "session: doctor --fix leaves it while the session is open, exit 1" [ "$code" -eq 1 ] '&&' [ "$(h)" = "$before" ] '&&' hasre '^  ✗ left as it is: a Claude Code session is open'
run group doctor --fix --sessions-closed --only claudejson
check "session: --sessions-closed does it (the author's word that none is open)" [ "$code" -eq 0 ] '&&' has_key "$M/zeta" '&&' not has_key "$O/zeta" '&&' [ ! -e "$PEND" ]
stop "$sp"
base

# --- a move that renames the folder, left for a session, is finished from the pair kept.
sit "$O/mu"
sp=$pid
run group move "$O/lambda" "$M/lambda-two"
check "rename: left for the session, the pair kept (the new name is not the old one's)" [ "$code" -eq 1 ] '&&' [ -d "$M/lambda-two/.git" ] '&&' has_key "$O/lambda" '&&' [ "$(cat "$PEND")" = "$(printf '%s\t%s' "$O/lambda" "$M/lambda-two")" ]
stop "$sp"
run group doctor --only claudejson
check "rename: doctor finds it from the pair kept" [ "$code" -eq 1 ] '&&' hasre '^claudejson  ~/git/o/lambda$' '&&' hasf '~/git/o/moved/lambda-two is its place now'
run group doctor --fix --only claudejson
check "rename: doctor --fix finishes it once no session is open; the pair is gone" [ "$code" -eq 0 ] '&&' has_key "$M/lambda-two" '&&' not has_key "$O/lambda" '&&' [ ! -e "$PEND" ]
run group doctor --only claudejson
check "rename: and then it says nothing" [ "$code" -eq 0 ] '&&' hasf 'nothing out of place'

# --- a key at the new place already is left, and merged only with --merge-claude.
base
jq --arg n "$M/nu" --arg o "$O/nu" '
  .projects[$o] = {allowedTools: ["A", "B"], enabledMcpjsonServers: ["x"], mcpServers: {one: {command: "old-one", env: {T: "old-secret"}}, both: {command: "old-both"}}, hasTrustDialogAccepted: true, lastSessionId: "old", onlyOld: 1}
  | .projects[$n] = {allowedTools: ["B", "C"], mcpServers: {both: {command: "new-both"}, two: {command: "new-two"}}, hasTrustDialogAccepted: false, lastSessionId: "new", onlyNew: 2}
  | .githubRepoPaths["remotes/nu"] = [$o]' "$CJ" >"$root/cj.tmp" && mv "$root/cj.tmp" "$CJ"
before=$(h)
run group move -n "$O/nu" "$M/nu"
check "merge -n: says there is a key of its own there already, exit 1" [ "$code" -eq 1 ] '&&' [ "$(h)" = "$before" ] '&&' hasre '^    ~/git/o/nu → ~/git/o/moved/nu \(a key of its own there already\)$' '&&' \
  hasre '^  ✗ would be left as it is: ~/git/o/moved/nu has a key of its own already \(a session was started at the new place\), so ~/.claude.json keeps the one at ~/git/o/nu$'
git -C "$O/nu" status >/dev/null 2>&1 || true
run group move "$O/nu" "$M/nu"
check "merge: without the flag the key stays, said, the command named, exit 1; the repository moved" [ "$code" -eq 1 ] '&&' [ -d "$M/nu/.git" ] '&&' [ "$(h)" = "$before" ] '&&' \
  hasre '^  → group doctor --fix --merge-claude merges it into that key \(with -n it says first what would move\)$' '&&' [ "$(cat "$PEND")" = "$(printf '%s\t%s' "$O/nu" "$M/nu")" ] '&&' [ "$(paths remotes/nu)" = "$O/nu" ]
run group doctor --json --only claudejson
check "merge: doctor says which command, and why" [ "$(jq -r '.findings | length' <<<"$out")" -eq 1 ] '&&' [ "$(jq -r '.findings[0].kind' <<<"$out")" = claudejson ] '&&' \
  [ "$(jq -r '.findings[0].hint' <<<"$out")" = "group doctor --fix --merge-claude (a session was started at the new place, so the file has a key for it: this merges the old one into it; with -n it says first what would move)" ]
run group doctor --fix --only claudejson
check "merge: doctor --fix alone leaves it too" [ "$code" -eq 1 ] '&&' [ "$(h)" = "$before" ]
run group doctor --fix -n --merge-claude --only claudejson
check "merge: doctor --fix -n --merge-claude says what it would do, changes nothing" [ "$(h)" = "$before" ] '&&' hasre '^  → would rewrite 1 project key\(s\) and 1 repo path\(s\), merging 1 into the key there already$'
run group doctor --fix --merge-claude --only claudejson
n="$M/nu"
check "merge: --merge-claude merges: what the new entry has stays, what it lacks comes from the old one" [ "$code" -eq 0 ] '&&' not has_key "$O/nu" '&&' \
  [ "$(jq -r --arg k "$n" '.projects[$k] | [.hasTrustDialogAccepted, .lastSessionId, .onlyOld, .onlyNew] | map(tostring) | join(",")' "$CJ")" = "false,new,1,2" ]
check "merge: the lists are united (the new one first, no repeats), the servers merged by name (the new one wins)" \
  [ "$(jq -c --arg k "$n" '.projects[$k] | [.allowedTools, .enabledMcpjsonServers]' "$CJ")" = '[["B","C","A"],["x"]]' ] '&&' \
  [ "$(jq -c --arg k "$n" '.projects[$k].mcpServers | keys' "$CJ")" = '["both","one","two"]' ] '&&' [ "$(jq -r --arg k "$n" '.projects[$k].mcpServers.both.command' "$CJ")" = new-both ] '&&' \
  [ "$(jq -r --arg k "$n" '.projects[$k].mcpServers.one.env.T' "$CJ")" = old-secret ]
check "merge: the repo path follows, the pair is gone from the list, a copy was made, the rest is as it was" [ "$(paths remotes/nu)" = "$M/nu" ] '&&' [ ! -e "$PEND" ] '&&' hasre ', merging 1 into the key there already \(a copy of the file' '&&' [ "$(rest)" = "$rest0" ]
run group move --merge-claude "$M/nu" "$O/nu"
check "merge: a key that did not exist at the new place is just rewritten, the flag or not" [ "$code" -eq 0 ] '&&' has_key "$O/nu" '&&' not has_key "$M/nu"

# --- what the rewrite refuses: a result that changes anything else, a file that changes under it.
real_jq=$(command -v jq)
mkdir -p "$root/shim"
cat >"$root/shim/jq" <<EOF
#!$(command -v bash)
# Stands in for jq: the rewrite (the program with "as moved" in it) is made to go wrong or to race.
case "\$*" in
  *'as \$moved'*)
    case "\${SHIM:-}" in
      drop) $real_jq "\$@" | $real_jq 'del(.userID)'; exit 0 ;;
      race1) [ -e "$root/raced" ] || { touch "$root/raced"; sleep 0.2; touch "$CJ"; } ;;
      race2) sleep 0.2; touch "$CJ" ;;
    esac
    ;;
esac
exec $real_jq "\$@"
EOF
chmod +x "$root/shim/jq"
base
before=$(h)
SHIM=drop GROUP_JQ=$root/shim/jq run group move "$O/theta" "$M/theta"
check "refused: a rewrite that would change something else is not written, said; no temporary file left" [ "$code" -eq 1 ] '&&' [ "$(h)" = "$before" ] '&&' [ "$(leftover)" -eq 0 ] '&&' [ -d "$M/theta/.git" ] '&&' \
  hasre '^  ✗ left as it is: the rewrite would have changed something else in the file \(nothing was written\)$' '&&' [ "$(cat "$PEND")" = "$(printf '%s\t%s' "$O/theta" "$M/theta")" ]
run group doctor --fix --only claudejson
check "refused: doctor --fix does it from the pair kept" [ "$code" -eq 0 ] '&&' has_key "$M/theta" '&&' [ ! -e "$PEND" ]
run group move "$M/theta" "$O/theta"
base
rm -f "$root/raced"
SHIM=race1 GROUP_JQ=$root/shim/jq run group move "$O/theta" "$M/theta"
check "race: the file changed once while it was rewritten, so it was done again, and written" [ "$code" -eq 0 ] '&&' has_key "$M/theta" '&&' [ "$(leftover)" -eq 0 ] '&&' [ "$(rest)" = "$rest0" ]
run group move "$M/theta" "$O/theta"
base
before=$(h)
SHIM=race2 GROUP_JQ=$root/shim/jq run group move "$O/theta" "$M/theta"
check "race: changed again, left, said; nothing written, no temporary file; kept for doctor" [ "$code" -eq 1 ] '&&' [ "$(leftover)" -eq 0 ] '&&' has_key "$O/theta" '&&' not has_key "$M/theta" '&&' \
  hasre '^  ✗ left as it is: the file is not JSON now, or changed again while it was rewritten' '&&' [ -f "$PEND" ]
run group doctor --fix --only claudejson
check "race: doctor --fix does it once the file keeps still" [ "$code" -eq 0 ] '&&' has_key "$M/theta" '&&' [ ! -e "$PEND" ]
run group move "$M/theta" "$O/theta"

# --- a repository moved by hand: found by githubRepoPaths and the clone's name, nothing guessed.
base
H=$O/hand
group new "$H" >/dev/null
for n in pi rho tau upsilon; do git clone -q "$R/$n.git" "$O/$n"; done
handbase
byhand() { # byhand NAME [NEWNAME]: moved into $H with mv, and recorded there
  mv "$O/$1" "$H/${2:-$1}"
  group -C "$H" add "$H/${2:-$1}" >/dev/null 2>&1
}
byhand pi
byhand rho rho-renamed
byhand tau
run group doctor --json --only claudejson
check "hand: the finding names the clone that has the name; a rename, and a deleted worktree in the list, are not guessed" [ "$(jq -r '.findings | length' <<<"$out")" -eq 2 ] '&&' \
  [ "$(jq -r '.findings[] | select(.place == "~/git/o/pi") | .what' <<<"$out")" = "~/.claude.json names it (2 project key(s), 1 repo path(s)) and it is gone; ~/git/o/hand/pi is its place now" ] '&&' \
  [ "$(jq -r '.findings[] | select(.place == "~/git/o/tau") | .hint' <<<"$out")" = "group doctor --fix (rewrites them, once no Claude Code session is open)" ] '&&' \
  [ "$(jq -r '[.findings[].place] | map(select(contains("rho") or contains("old-worktree"))) | length' <<<"$out")" -eq 0 ]
before=$(h)
run group doctor --fix -n --only claudejson
check "hand: --fix -n says what it would do, changes nothing, no report" [ "$(h)" = "$before" ] '&&' hasre '^  → would rewrite 3 project key\(s\) and 2 repo path\(s\)$' '&&' hasf '(-n: nothing was changed, and there is no report)'
run group doctor --fix --no-claude --only claudejson
check "hand: --no-claude leaves it" [ "$(h)" = "$before" ]
out=$(group doctor --fix --json --only claudejson 2>"$root/fix.err")
code=$?
check "hand: --fix --json keeps stdout the report alone, the mending on stderr" [ "$code" -eq 0 ] '&&' grep -qF "rewrote" "$root/fix.err" '&&' [ "$(jq -r '.findings | length' <<<"$out")" -eq 0 ] '&&' has_key "$H/pi" '&&' has_key "$H/pi/src" '&&' has_key "$H/tau" '&&' not has_key "$O/pi" '&&' [ "$(paths remotes/pi)" = "$H/pi" ] '&&' \
  [ "$(paths remotes/tau)" = "$H/tau,$root/far/old-worktree" ]
check "hand: the renamed one, and the entry of a worktree long deleted, are left" has_key "$O/rho" '&&' has_key "$root/far/old-worktree" '&&' has_key "/nowhere/anything" '&&' [ "$(paths remotes/rho)" = "$O/rho" ]
run group doctor --fix --only claudejson
check "hand: a second run finds nothing" [ "$(nblocks)" -eq 0 ] '&&' hasf 'nothing out of place'
# two clones with the origin: said by nothing, left.
byhand upsilon
git clone -q "$R/upsilon.git" "$H/upsilon-two"
group -C "$H" add "$H/upsilon-two" >/dev/null 2>&1
run group doctor --json --only claudejson
check "hand: two clones with that origin, nothing is guessed" [ "$(jq -r '.findings | length' <<<"$out")" -eq 0 ]

# --- two places, one below the other (a worktree inside a clone): the more specific one applies.
base
mkdir -p "$M/nest-a" "$M/nest-b"
jq --arg O "$O" '.projects += {($O + "/nest/x"): {lastSessionId: "in-a"}, ($O + "/nest/sub/y"): {lastSessionId: "in-b"}}' "$CJ" >"$root/cj.tmp" && mv "$root/cj.tmp" "$CJ"
printf '%s\t%s\n%s\t%s\n' "$O/nest" "$M/nest-a" "$O/nest/sub" "$M/nest-b" >"$PEND"
run group doctor --fix --only claudejson
check "nested: what is under both goes with the longer place" [ "$code" -eq 0 ] '&&' has_key "$M/nest-a/x" '&&' has_key "$M/nest-b/y" '&&' not has_key "$M/nest-a/sub/y" '&&' not has_key "$O/nest/sub/y" '&&' [ ! -e "$PEND" ]

printf '%s\t%s\n' "$O/ghost" "$M/nest-a" >"$PEND"
run group doctor --fix --only claudejson
check "pending: a pair that names nothing in the file is dropped from the list" [ "$code" -eq 0 ] '&&' [ ! -e "$PEND" ]

# --- the pending list is pruned of the pairs nothing will visit: the old place is
# there again, or the new one is gone; the pair that is still to do is done.
base
mkdir -p "$M/stale-new"
jq --arg O "$O" '.projects += {($O + "/gone-old/x"): {lastSessionId: "in-gone-old"}}' "$CJ" >"$root/cj.tmp" && mv "$root/cj.tmp" "$CJ"
printf '%s\t%s\n' "$O/alpha" "$M/stale-new" "$O/never-was" "$HOME/no-such-dir" "$O/gone-old" "$M/stale-new" >"$PEND"
before=$(h)
run group doctor --fix -n --only claudejson
check "prune -n: names the pairs it would drop and why, changes nothing" [ "$code" -eq 0 ] '&&' [ "$(h)" = "$before" ] '&&' [ "$(wc -l <"$PEND")" -eq 3 ] '&&' \
  hasre '^pending  ~/.cache/group/claude-json-pending$' '&&' hasre '^  ~/git/o/alpha → ~/git/o/moved/stale-new: the old place is there again$' '&&' \
  hasre '^  ~/git/o/never-was → ~/no-such-dir: the new place is gone$' '&&' hasre '^  → would drop 2 pair\(s\) there is nothing to do for$' '&&' not hasre 'gone-old: '
run group doctor --fix --only claudejson
check "prune: those two are dropped from the list, the one that is still to do is done and dropped too" [ "$code" -eq 0 ] '&&' [ ! -e "$PEND" ] '&&' has_key "$M/stale-new/x" '&&' not has_key "$O/gone-old/x" '&&' \
  hasre '^  → dropped 2 pair\(s\) there is nothing to do for$'
printf '%s\t%s\n' "$O/alpha" "$M/stale-new" >"$PEND"
run group doctor --fix --no-claude --only claudejson
check "prune: --no-claude leaves the list as it is" [ "$(wc -l <"$PEND")" -eq 1 ] '&&' not hasre '^pending  '
rm -f "$PEND"

# --- the registry of sessions cannot be read: the step is left, the way said.
base
mkdir -p "$CL/sessions"
printf 'not json at all\n' >"$CL/sessions/1.json"
before=$(h)
run group move "$O/eps" "$M/eps"
check "registry unreadable: the file is left, said, kept for doctor; the repository moved" [ "$code" -eq 1 ] '&&' [ -d "$M/eps/.git" ] '&&' [ "$(h)" = "$before" ] '&&' \
  hasre '^  ✗ left as it is: the registry of open sessions cannot be read: ~/.claude/sessions/1.json does not have the form this expects' '&&' hasre '^  → --sessions-closed, once you have looked that no session is open$' '&&' [ -f "$PEND" ]
run group doctor --fix --sessions-closed --only claudejson
check "registry unreadable: --sessions-closed goes on" [ "$code" -eq 0 ] '&&' has_key "$M/eps" '&&' [ ! -e "$PEND" ]
rm -f "$CL/sessions/1.json"

# --- the secret is in no output, anywhere.
check "no value is ever printed: the secret planted in the file is in no output of any run above" not grep -qF "$canary" "$root/all.out" '&&' not grep -qF old-secret "$root/all.out"

# --- usage.
run group doctor --only claudejson --merge-claude
check "usage: --merge-claude still belongs to --fix" [ "$code" -eq 64 ]

echo
if [ "$fails" -eq 0 ]; then echo "all passed"; else echo "$fails failed"; fi
[ "$fails" -eq 0 ]
