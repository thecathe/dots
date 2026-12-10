#!/usr/bin/env bash
# Behaviour of what `group move` and `group doctor --fix` do with Claude Code's
# project folders (memory and sessions, `projects/<path as ->/`), under a
# throwaway $HOME and a throwaway Claude directory: the folder of the clone, of a
# directory below it and of the worktree that goes with it follow the move, found
# by the directory the sessions recorded (never by a name that only looks like it,
# `alpha-src` is not below `alpha`), and one renamed by hand before is found by
# its name; a folder that exists at the new place is merged into only with
# --merge-claude (sessions and notes move across, identical files are dropped, a
# clash refuses all of it, MEMORY.md gains the lines whose link it lacks, both
# memory folders are copied first); a session open there (the registry of live
# sessions, or a running `claude` process) refuses the whole move before
# anything is changed, unless --sessions-closed; --no-claude leaves the folder;
# `doctor --fix` does the same for a repository moved by hand, where one clone
# has the name. Run by checks/group.nix (group, repos, git and jq on PATH); run by
# hand the same way, with `group` the script under test.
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
unset XDG_CACHE_HOME CLAUDE_CONFIG_DIR NO_COLOR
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
nblocks() { sed $'s/\e\\[[0-9;]*m//g' <<<"$out" | grep -c '^claude  '; } # the blocks about Claude in the last output, colour or not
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
# scratch repository (never empty), so that nothing but scratch is ever written;
# the Claude directory is the home's own.
O=$HOME/git/o
mkdir -p "$O"
export REPOS_ROOT=$HOME/git REPOS_OWNERS='["o"]' REPOS_NESTED_OWNERS='["o"]'
store=$root/store
git init -q "$store"
git -C "$store" commit -q --allow-empty -m start
export GROUP_STORE=$store GROUP_STORE_FILE='{host}/groups.conf' GROUP_HOST=lap
export GROUP_REPOS_ROOT=$HOME/git GROUP_REPOS=repos GROUP_CLAUDE_DIR=$HOME/.claude
export GROUP_REGISTRY="" GROUP_MENTIONS="" GROUP_REWRITE=""
CL=$GROUP_CLAUDE_DIR
names="alpha alphax beta gamma delta eps zeta theta iota kappa lambda mu nu xi omicron pi rho sigma tau upsilon phi qr chi psi"
for n in $names; do remote "$n"; done
for n in alpha alphax beta gamma delta eps zeta theta iota kappa lambda mu nu xi omicron qr chi psi; do git clone -q "$R/$n.git" "$O/$n"; done
mv "$O/alphax" "$O/alpha-x"
mv "$O/qr" "$O/q-r"
M=$O/moved # the group the clones move into: `repos` lists what a group records
group new "$M" >/dev/null

# --- fixtures.
proj() { printf '%s/projects/%s\n' "$CL" "$(sed 's/[^A-Za-z0-9]/-/g' <<<"$1")"; } # proj PLACE: its project folder
pn() { basename "$(proj "$1")"; }                                                    # pn PLACE: that folder's name
nbk() { find "$HOME/.cache/group/claude-backup" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | wc -l; }
age() { find "$1" -exec touch -d '2020-01-01 00:00:00' {} +; }
folder() { # folder PLACE [CWD]: a project folder named for PLACE, a session that began at CWD (PLACE), a note and the index
  local d c=${2:-$1}
  d=$(proj "$1")
  mkdir -p "$d/memory"
  printf '{"type":"user","cwd":"%s"}\n{"type":"assistant"}\n' "$c" >"$d/s1.jsonl"
  printf 'note of %s\n' "$1" >"$d/memory/n.md"
  printf -- '- [Note](n.md) - of %s\n' "$1" >"$d/memory/MEMORY.md"
  age "$d"
}
snap() { (cd "$CL" && find . | LC_ALL=C sort && find . -type f -exec md5sum {} + | LC_ALL=C sort) | md5sum | cut -d' ' -f1; }
mkdir -p "$root/bin"
cp "$(command -v bash)" "$root/bin/claude"
cp "$(command -v bash)" "$root/bin/.claude-wrapped"
sit() { # sit DIR [claude|.claude-wrapped]: a process that runs in DIR until the end of the test; its pid in $pid
  local i
  if [ -n "${2:-}" ]; then
    (cd "$1" && exec "$root/bin/$2" -c 'sleep 100; :') >/dev/null 2>&1 &
  else
    (cd "$1" && exec sleep 100) >/dev/null 2>&1 &
  fi
  pid=$!
  pids+=("$pid")
  for i in $(seq 1 100); do
    if [ "$(cat "/proc/$pid/comm" 2>/dev/null)" = "${2:-sleep}" ]; then break; fi
    sleep 0.05
  done
}
register() { # register PID CWD NAME [PROCSTART]: a registry file, as Claude Code writes one
  mkdir -p "$CL/sessions"
  printf '{"pid":%s,"sessionId":"x","cwd":"%s","startedAt":1,"procStart":"%s","version":"0","kind":"interactive","name":"%s","status":"idle"}\n' \
    "$1" "$2" "${4:-$(awk '{print $22}' "/proc/$1/stat")}" "$3" >"$CL/sessions/$1.json"
}

# --- rename: the clone, a directory below it and its worktree; not what looks like them.
git -C "$O/alpha" worktree add -q -b wb "$O/alpha-wb"
git -C "$O/alpha" worktree add -q -b far "$root/far/alpha-far"
mkdir -p "$O/alpha/lib"
folder "$O/alpha"
folder "$O/alpha/lib"        # sessions began in a directory below the clone
folder "$O/alpha-wb"         # the worktree beside it, which goes with it
folder "$root/far/alpha-far" # a worktree elsewhere: stays
folder "$O/alpha-x"          # another clone, whose name starts with alpha's
folder "$O/alpha-src" "$O/alpha-src" # a name that is `alpha`'s `src` and is not below it
before=$(snap)
out=$(group move -n "$O/alpha" "$M/alpha" 2>&1)
code=$?
check "rename -n: says what it would do, changes nothing" [ "$code" -eq 0 ] '&&' [ "$(snap)" = "$before" ] '&&' [ -d "$O/alpha/.git" ] '&&' \
  hasf "would rename it to ~/.claude/projects/$(pn "$M/alpha")" '&&' [ "$(nblocks)" -eq 3 ]
out=$(group move "$O/alpha" "$M/alpha" 2>&1)
code=$?
check "rename: the clone moves, exit 0" [ "$code" -eq 0 ] '&&' [ -d "$M/alpha/.git" ] '&&' [ -d "$M/alpha-wb" ]
check "rename: its folder, with the session and the memory, at the new place" [ -f "$(proj "$M/alpha")/s1.jsonl" ] '&&' [ -f "$(proj "$M/alpha")/memory/n.md" ] '&&' \
  [ "$(cat "$(proj "$M/alpha")/memory/n.md")" = "note of $O/alpha" ] '&&' [ ! -e "$(proj "$O/alpha")" ]
check "rename: a folder of a directory below it follows" [ -f "$(proj "$M/alpha/lib")/s1.jsonl" ] '&&' [ ! -e "$(proj "$O/alpha/lib")" ]
check "rename: the folder of the worktree that moved with it follows, by its own place" [ -f "$(proj "$M/alpha-wb")/s1.jsonl" ] '&&' [ ! -e "$(proj "$O/alpha-wb")" ]
check "rename: the folder of a worktree that stayed is left" [ -f "$(proj "$root/far/alpha-far")/s1.jsonl" ]
check "rename: a clone whose name starts with it, and a name that only looks like a directory below it, are left" \
  [ -f "$(proj "$O/alpha-x")/s1.jsonl" ] '&&' [ -f "$(proj "$O/alpha-src")/s1.jsonl" ] '&&' [ ! -e "$(proj "$M/alpha-src")" ]
check "rename: said, one block each, blank line before each, the folder first" [ "$(nblocks)" -eq 3 ] '&&' \
  hasre "^claude  ~/.claude/projects/$(pn "$O/alpha")\$" '&&' hasre '^  kept for ~/git/o/alpha, which is now at ~/git/o/moved/alpha$' '&&' \
  hasre "^  → renamed to ~/.claude/projects/$(pn "$M/alpha")\$" '&&' [ "$(grep -B1 '^claude  ' <<<"$out" | grep -c '^$')" -eq 3 ]
check "rename: plain without a terminal, no escape in it" not hasre $'\e'
out=$(group move --color=always "$M/alpha" "$O/alpha" 2>&1)
check "color: --color=always styles the kind, the place and the paths" hasre $'\e\\[1;34mclaude\e\\[0m' '&&' hasre $'\e\\[1m~/.claude/projects/' '&&' hasre $'\e\\[36m~/git/o/moved/alpha\e\\[0m' '&&' hasre $'\e\\[32m→\e\\[0m'
check "color: moved back, the folders follow again (those renamed by the first move too: their sessions still say the first place)" [ "$(nblocks)" -eq 3 ] '&&' \
  [ -f "$(proj "$O/alpha")/s1.jsonl" ] '&&' [ -f "$(proj "$O/alpha/lib")/s1.jsonl" ] '&&' [ -f "$(proj "$O/alpha-wb")/s1.jsonl" ] '&&' [ ! -e "$(proj "$M/alpha")" ] '&&' [ ! -e "$(proj "$M/alpha/lib")" ]
out=$(group move --color=never "$O/alpha" "$M/alpha" 2>&1)
check "color: --color=never has none" not hasre $'\e' '&&' [ "$(nblocks)" -eq 3 ]
rm -rf "$(proj "$O/alpha-src")" # a folder of a place nobody has: not what the sections below are about

# --- found by the name when the folder was renamed by hand; not when it is another place's.
folder "$O/beta" "$HOME/git/old/beta" # renamed for beta, its sessions began at a place that is gone
folder "$O/q-r" "$O/q/r"              # named for q-r, its sessions began at q/r: the same name, another place
out=$(group move "$O/beta" "$M/beta" 2>&1)
check "name: a folder renamed by hand follows (its sessions began elsewhere)" [ -f "$(proj "$M/beta")/s1.jsonl" ] '&&' [ ! -e "$(proj "$O/beta")" ] '&&' hasf "kept for ~/git/o/beta, which is now at ~/git/o/moved/beta"
out=$(group move "$O/q-r" "$M/q-r" 2>&1)
check "name: one whose sessions began at another place of that name is not taken" [ -f "$(proj "$O/q-r")/s1.jsonl" ] '&&' [ ! -e "$(proj "$M/q-r")" ] '&&' [ "$(nblocks)" -eq 0 ]
rm -rf "$(proj "$O/q-r")"

# --- no folder, nothing said.
out=$(group move "$O/chi" "$M/chi" 2>&1)
check "none: a clone with no folder is moved and no block is said about Claude" [ -d "$M/chi/.git" ] '&&' [ "$(nblocks)" -eq 0 ]

# --- merge: the new folder exists.
mkmerge() { # mkmerge OLDPLACE NEWPLACE: a folder at each; what is shared, what is only in one
  local f t
  folder "$1"
  folder "$2"
  f=$(proj "$1") t=$(proj "$2")
  rm -f "$f/memory/n.md" "$f/memory/MEMORY.md" "$t/memory/n.md" "$t/memory/MEMORY.md" "$t/s1.jsonl"
  printf '{"type":"user","cwd":"%s"}\n' "$1" >"$f/s-old.jsonl"
  printf '{"type":"user","cwd":"%s"}\n' "$2" >"$t/s-new.jsonl"
  printf '{"type":"user","cwd":"%s"}\n' "$1" >"$f/s-same.jsonl"
  printf '{"type":"user","cwd":"%s"}\n' "$1" >"$t/s-same.jsonl"
  printf 'g1\n' >"$f/memory/g1.md"
  printf 'n1\n' >"$t/memory/n1.md"
  printf 'same note\n' >"$f/memory/same.md"
  printf 'same note\n' >"$t/memory/same.md"
  mkdir -p "$f/uuid/sub" "$t/uuid"
  printf 'deep\n' >"$f/uuid/sub/x.txt"
  printf '# Memory\n- [G one](g1.md) - from the old\n- [Same](same.md) - old hook\n- [Shared](same.md) - dup\n- [Hmm](h.md)\n\nplain line\n' >"$f/memory/MEMORY.md"
  printf '# Memory\n- [N one](n1.md) - new\n- [Same](same.md) - new hook' >"$t/memory/MEMORY.md" # no newline at the end
  age "$f"
  age "$t"
}
mkmerge "$O/gamma" "$M/gamma"
before=$(snap)
out=$(group move "$O/gamma" "$M/gamma" 2>&1)
code=$?
check "merge: without the flag the folder is left, said, exit 1; the repository moved" [ "$code" -eq 1 ] '&&' [ -d "$M/gamma/.git" ] '&&' [ "$(snap)" = "$before" ] '&&' \
  hasre "^  ✗ left as it is: ~/.claude/projects/$(pn "$M/gamma") exists already: a session was started at the new place, so it has a folder of its own\$" '&&' \
  hasre '^  → group doctor --fix --merge-claude merges this one into it \(with -n it says first what would move\)$' '&&' hasre '^the move itself is done'
out=$(group doctor --fix 2>&1)
check "merge: doctor --fix leaves it too, and the report still has the finding" [ "$(snap)" = "$before" ] '&&' hasre "^claude  ~/.claude/projects/$(pn "$O/gamma")\$" '&&' hasf 'group doctor --fix --merge-claude'
out=$(group doctor --fix -n --merge-claude --only claude 2>&1)
check "merge: doctor --fix -n --merge-claude says what it would do, changes nothing" [ "$(snap)" = "$before" ] '&&' hasre "^  → would merge it into ~/.claude/projects/$(pn "$M/gamma"): 2 session\\(s\\)" '&&' \
  hasf 'would copy both memory folders to ~/.cache/group/claude-backup/' '&&' hasf '(-n: nothing was changed'
out=$(group doctor --fix --merge-claude --only claude 2>&1)
code=$?
t=$(proj "$M/gamma")
check "merge: doctor --fix --merge-claude merges, the old folder is gone" [ "$code" -eq 0 ] '&&' [ ! -e "$(proj "$O/gamma")" ] '&&' hasre "^  → merged into ~/.claude/projects/$(pn "$M/gamma"): " '&&' hasf 'nothing out of place'
check "merge: sessions from both are there, the identical one once, a folder under a session moved across" [ -f "$t/s-old.jsonl" ] '&&' [ -f "$t/s-new.jsonl" ] '&&' [ -f "$t/s-same.jsonl" ] '&&' [ -f "$t/s1.jsonl" ] '&&' [ "$(cat "$t/uuid/sub/x.txt")" = deep ]
check "merge: notes from both, the identical one once" [ -f "$t/memory/g1.md" ] '&&' [ -f "$t/memory/n1.md" ] '&&' [ "$(cat "$t/memory/same.md")" = "same note" ]
idx=$(cat "$t/memory/MEMORY.md")
check "merge: the index gains the lines whose link it lacked (G one, Hmm, the plain line) and keeps its own for the rest, once" \
  [ "$idx" = "$(printf '# Memory\n- [N one](n1.md) - new\n- [Same](same.md) - new hook\n- [G one](g1.md) - from the old\n- [Hmm](h.md)\nplain line')" ]
bk=$(find "$HOME/.cache/group/claude-backup" -mindepth 1 -maxdepth 1 -type d | head -n 1)
check "merge: both memory folders were copied first (the old one with its index, the new one as it was)" [ -n "$bk" ] '&&' [ -f "$bk/from/memory/g1.md" ] '&&' [ -f "$bk/from/memory/MEMORY.md" ] '&&' \
  [ -f "$bk/into/memory/n1.md" ] '&&' [ "$(tail -c 8 "$bk/into/memory/MEMORY.md")" = "new hook" ]
# the same, by `move`
mkmerge "$O/delta" "$M/delta"
before=$(snap)
out=$(group move -n --merge-claude "$O/delta" "$M/delta" 2>&1)
nb=$(nbk)
check "merge -n (move): would merge, changes nothing, makes no backup" [ "$(snap)" = "$before" ] '&&' [ -d "$O/delta/.git" ] '&&' hasre '^  → would merge it into ' '&&' [ "$(nbk)" -eq "$nb" ]
out=$(group move --merge-claude "$O/delta" "$M/delta" 2>&1)
code=$?
t=$(proj "$M/delta")
check "merge (move): merged, exit 0, one more backup, the counts said" [ "$code" -eq 0 ] '&&' [ ! -e "$(proj "$O/delta")" ] '&&' [ -f "$t/s-old.jsonl" ] '&&' [ -f "$t/s-new.jsonl" ] '&&' \
  hasre '^  → merged into .*: 2 session\(s\), 1 other file\(s\), 1 memory note\(s\) and 3 index line\(s\) moved across, 2 identical file\(s\) dropped$' '&&' \
  [ "$(nbk)" -eq $((nb + 1)) ]

# --- a clash refuses the whole merge.
mkmerge "$O/eps" "$M/eps"
printf 'old bytes\n' >"$(proj "$O/eps")/memory/c.md"
printf 'new bytes\n' >"$(proj "$M/eps")/memory/c.md"
printf 'x\n' >"$(proj "$O/eps")/s-clash.jsonl"
printf 'y\n' >"$(proj "$M/eps")/s-clash.jsonl"
before=$(snap)
nb=$(nbk)
out=$(group move --merge-claude "$O/eps" "$M/eps" 2>&1)
code=$?
check "clash: the same name with other bytes refuses all of it, listed; nothing changed, no backup made; exit 1" [ "$code" -eq 1 ] '&&' [ "$(snap)" = "$before" ] '&&' \
  hasre '^  ✗ not merged into .*: these are in both with different content, and nothing was changed:$' '&&' has '      memory/c.md' '&&' has '      s-clash.jsonl' '&&' \
  [ "$(nbk)" -eq "$nb" ] '&&' [ -d "$M/eps/.git" ]
rm -rf "$(proj "$O/eps")" "$(proj "$M/eps")"

# --- an open session refuses the whole move before anything changes.
folder "$O/zeta"
sit "$O/zeta"
register "$pid" "$O/zeta" "my-session"
sp=$pid
before=$(snap)
out=$(group move -n "$O/zeta" "$M/zeta" 2>&1)
code=$?
check "session (registry): -n says it would be refused, exit 1, names the session" [ "$code" -eq 1 ] '&&' [ -d "$O/zeta/.git" ] '&&' [ "$(snap)" = "$before" ] '&&' \
  hasre "^  pid $sp \"my-session\", in ~/git/o/zeta\$" '&&' hasre '^  → close it and run again$' '&&' hasre '^  → --no-claude moves the repository' '&&' hasre '^  → --sessions-closed' '&&' hasf 'group: not moved: nothing was changed'
out=$(group move "$O/zeta" "$M/zeta" 2>&1)
code=$?
check "session (registry): the move is refused, nothing changed: the clone, the folder" [ "$code" -eq 1 ] '&&' [ -d "$O/zeta/.git" ] '&&' [ ! -e "$M/zeta" ] '&&' [ "$(snap)" = "$before" ]
out=$(group move --sessions-closed "$O/zeta" "$M/zeta" 2>&1)
check "session: --sessions-closed moves it, folder and all" [ -d "$M/zeta/.git" ] '&&' [ -f "$(proj "$M/zeta")/s1.jsonl" ]
rm -f "$CL/sessions/$sp.json"

folder "$O/theta"
sit "$O/theta"
register "$pid" "$O/theta" "stale" 1 # that pid, another start time: not the process the file was written for
register 999999 "$O/theta" "dead"    # a pid that is not running
out=$(group move "$O/theta" "$M/theta" 2>&1)
check "session: a registry file whose process is gone, or is another one, does not count" [ -d "$M/theta/.git" ] '&&' [ -f "$(proj "$M/theta")/s1.jsonl" ]
rm -f "$CL"/sessions/*.json

folder "$O/iota"
sit "$O/iota" claude
before=$(snap)
out=$(group move "$O/iota" "$M/iota" 2>&1)
code=$?
check "session (process): a running claude with no registry file refuses it" [ "$code" -eq 1 ] '&&' [ -d "$O/iota/.git" ] '&&' [ "$(snap)" = "$before" ] '&&' hasre "^  pid $pid \(a claude process, no registry file\), in ~/git/o/iota\$"

folder "$O/kappa"
mkdir -p "$O/kappa/sub"
sit "$O/kappa/sub" .claude-wrapped
out=$(group move "$O/kappa" "$M/kappa" 2>&1)
code=$?
check "session (process): the wrapper's name counts, and a directory below the place" [ "$code" -eq 1 ] '&&' [ -d "$O/kappa/.git" ] '&&' hasre "^  pid $pid \(a claude process, no registry file\), in ~/git/o/kappa/sub\$"

folder "$O/nu"
sit "$O/nu" claude
out=$(group move --no-claude "$O/nu" "$M/nu" 2>&1)
code=$?
check "--no-claude: moves the repository, leaves the folder, no block about Claude, exit 0" [ "$code" -eq 0 ] '&&' [ -d "$M/nu/.git" ] '&&' [ -f "$(proj "$O/nu")/s1.jsonl" ] '&&' [ ! -e "$(proj "$M/nu")" ] '&&' [ "$(nblocks)" -eq 0 ]
rm -rf "$(proj "$O/nu")" # left on purpose: `doctor --fix` would carry it, which the sections below are not about

# a session that is not in what moves does not count: above it, or in a worktree that stays.
git -C "$O/xi" worktree add -q -b far "$root/far/xi-far"
folder "$O/xi"
folder "$root/far/xi-far"
sit "$O" claude
sit "$root/far/xi-far"
register "$pid" "$root/far/xi-far" "elsewhere"
out=$(group move "$O/xi" "$M/xi" 2>&1)
code=$?
check "session: one above the place, or in a worktree that stays, does not stop it" [ "$code" -eq 0 ] '&&' [ -d "$M/xi/.git" ] '&&' [ -f "$(proj "$M/xi")/s1.jsonl" ] '&&' [ -f "$(proj "$root/far/xi-far")/s1.jsonl" ]

# the registry cannot be read: refused when there are folders, ignored when there are none.
mkdir -p "$CL/sessions"
printf 'not json at all\n' >"$CL/sessions/1.json"
folder "$O/lambda"
before=$(snap)
out=$(group move "$O/lambda" "$M/lambda" 2>&1)
code=$?
check "registry unreadable: a folder to carry, so refused, said, nothing changed" [ "$code" -eq 1 ] '&&' [ -d "$O/lambda/.git" ] '&&' [ "$(snap)" = "$before" ] '&&' hasre '^  the registry of open sessions cannot be read: ~/.claude/sessions/1.json does not have the form this expects' '&&' hasre '^  → --sessions-closed, once you have looked'
out=$(group move --sessions-closed "$O/lambda" "$M/lambda" 2>&1)
check "registry unreadable: --sessions-closed goes on" [ -d "$M/lambda/.git" ] '&&' [ -f "$(proj "$M/lambda")/s1.jsonl" ]
out=$(group move "$O/mu" "$M/mu" 2>&1)
check "registry unreadable: no folder to carry, so it does not matter" [ -d "$M/mu/.git" ] '&&' [ "$(nblocks)" -eq 0 ]
rm -f "$CL/sessions/1.json"

# a folder written to a moment ago: a warning only.
folder "$O/omicron"
printf 'x\n' >>"$(proj "$O/omicron")/s1.jsonl"
out=$(group move "$O/omicron" "$M/omicron" 2>&1)
check "recent: a folder written to in the last two minutes is renamed, with a note" [ -f "$(proj "$M/omicron")/s1.jsonl" ] '&&' hasre '^  note: written to in the last two minutes: a session may still be open$'

# --- doctor --fix, for a repository moved by hand.
rm -rf "$CL/projects" "$CL/sessions" # a clean start
H=$O/hand # another group; the clones are put into it by hand, then recorded (`group add`, as doctor says)
group new "$H" >/dev/null
for n in pi rho tau upsilon phi psi; do git clone -q "$R/$n.git" "$O/$n"; done
mkdir -p "$O/rho/src"
folder "$O/pi"
folder "$O/rho"
folder "$O/rho/src"
byhand() { # byhand NAME...: moved into $H with mv, and recorded there
  local n
  for n in "$@"; do
    mv "$O/$n" "$H/$n"
    group -C "$H" add "$H/$n" >/dev/null 2>&1
  done
}
byhand pi rho
out=$(group doctor --json --only claude)
check "doctor: the finding of a hand move names the command that carries it" [ "$(jq -r '.findings | length' <<<"$out")" -eq 3 ] '&&' \
  [ "$(jq -r '.findings[] | select(.place | endswith("-pi")) | .hint' <<<"$out")" = "group doctor --fix (renames it to ~/.claude/projects/$(pn "$H/pi"))" ] '&&' \
  [ "$(jq -r '.findings[] | select(.place | endswith("-rho-src")) | .what' <<<"$out")" = "kept for ~/git/o/rho/src, which is gone; ~/git/o/hand/rho/src is its place now" ]
before=$(snap)
out=$(group doctor --fix -n --only claude 2>&1)
code=$?
check "fix -n: says what it would rename, changes nothing, no report" [ "$code" -eq 0 ] '&&' [ "$(snap)" = "$before" ] '&&' [ "$(nblocks)" -eq 3 ] '&&' hasre "^  → would rename it to ~/.claude/projects/$(pn "$H/pi")\$" '&&' hasf '(-n: nothing was changed, and there is no report)'
out=$(group doctor --fix --no-claude --only claude 2>&1)
check "fix: --no-claude leaves them" [ "$(snap)" = "$before" ]
out=$(group doctor --fix --json --only claude 2>"$root/fix.err")
code=$?
check "fix --json: stdout is the report alone (valid JSON, nothing left to find), the mending on stderr" [ "$code" -eq 0 ] '&&' [ "$(jq -r '.findings | length' <<<"$out")" -eq 0 ] '&&' grep -qF 'renamed to' "$root/fix.err"
check "fix: the clone's folder, and the one of a directory below it (found by the name of the clone above), renamed" [ -f "$(proj "$H/pi")/s1.jsonl" ] '&&' [ ! -e "$(proj "$O/pi")" ] '&&' \
  [ -f "$(proj "$H/rho")/s1.jsonl" ] '&&' [ -f "$(proj "$H/rho/src")/s1.jsonl" ] '&&' [ ! -e "$(proj "$O/rho")" ] '&&' [ ! -e "$(proj "$O/rho/src")" ]
out=$(group doctor --fix --only claude 2>&1)
check "fix: a second run finds nothing" [ "$(nblocks)" -eq 0 ] '&&' hasf 'nothing out of place'

# two clones have the name: said, left.
for g in s1 s2; do
  group new "$O/$g" >/dev/null
  git clone -q "$R/sigma.git" "$O/$g/sigma"
  group -C "$O/$g" add "$O/$g/sigma" >/dev/null 2>&1
done
folder "$O/sigma"
before=$(snap)
out=$(group doctor --fix --only claude 2>&1)
code=$?
check "fix: several clones of that name, left, said which" [ "$code" -eq 1 ] '&&' [ "$(snap)" = "$before" ] '&&' hasre '^  kept for ~/git/o/sigma, which is gone; 2 clones have its name \(~/git/o/s[12]/sigma, ~/git/o/s[12]/sigma\): which one is it\?$' '&&' hasf '2 clones have its name'
out=$(group doctor --json --only claude)
check "doctor: the finding for it names no hint (nothing is guessed)" [ "$(jq -r '.findings[0].hint' <<<"$out")" = null ] '&&' [ "$(jq -r '.findings | length' <<<"$out")" -eq 1 ]
rm -rf "$(proj "$O/sigma")" "$O/s1" "$O/s2"

# a session open at the new place refuses that folder, not the others.
folder "$O/tau"
folder "$O/upsilon"
folder "$O/phi"
byhand tau upsilon phi
sit "$H/tau"
register "$pid" "$O/tau" "moved-under-it" # the registry still says the old place; the process is at the new one
tp=$pid
sit "$H/upsilon" claude
up=$pid
out=$(group doctor --fix --only claude 2>&1)
code=$?
check "fix: a session open (by the registry's old directory, or a process now at the new place) refuses that folder only" [ "$code" -eq 1 ] '&&' \
  [ -f "$(proj "$O/tau")/s1.jsonl" ] '&&' [ -f "$(proj "$O/upsilon")/s1.jsonl" ] '&&' [ -f "$(proj "$H/phi")/s1.jsonl" ] '&&' [ ! -e "$(proj "$O/phi")" ] '&&' \
  hasre "^  pid $tp \"moved-under-it\", in ~/git/o/tau\$" '&&' hasre "^  pid $up \(a claude process, no registry file\), in ~/git/o/hand/upsilon\$" '&&' not hasf '--no-claude moves the repository'
out=$(group doctor --fix --sessions-closed --only claude 2>&1)
check "fix: --sessions-closed carries them" [ -f "$(proj "$H/tau")/s1.jsonl" ] '&&' [ -f "$(proj "$H/upsilon")/s1.jsonl" ]
rm -f "$CL"/sessions/*.json

# a hand move onto a folder that exists: --merge-claude.
mkmerge "$O/psi" "$H/psi"
byhand psi
out=$(group doctor --fix --only claude 2>&1)
check "fix: a folder at the new place already is left without --merge-claude" [ -f "$(proj "$O/psi")/s-old.jsonl" ] '&&' hasre '^  ✗ left as it is: .* exists already: a session was started at the new place, so it has a folder of its own$' '&&' hasre '^  → group doctor --fix --merge-claude merges this one into it '

# --- usage.
out=$(group doctor --merge-claude 2>&1)
check "usage: the Claude switches belong to --fix" [ $? -eq 64 ] '&&' hasf 'usage:'
out=$(group move --nonsense a b 2>&1)
check "usage: an unknown switch of move" [ $? -eq 64 ]

echo
if [ "$fails" -eq 0 ]; then echo "all passed"; else echo "$fails failed"; fi
[ "$fails" -eq 0 ]
