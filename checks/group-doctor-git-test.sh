#!/usr/bin/env bash
# Behaviour of two `group doctor` kinds that look at what git itself says, under a
# throwaway $HOME and with real repositories:
#
# gitfile: a clone whose `.git` is a file (a submodule git absorbed into its
# superproject, a linked worktree) that points at a gitdir that is not there, so
# that git cannot read it. `doctor` reports it; `doctor --fix` writes the relative
# path of the one directory above it that has `.git/modules/<its name>` (nested
# names too), or runs `git worktree repair` from the clone that lists the
# worktree; never guesses (none, or several, are said and left), checks that git
# reads the clone afterwards and otherwise puts the file back; -n writes nothing.
#
# halfgroup: a repository named like a group (dots.group.publishPrefix) that holds
# submodules not kept like clones, the state `demos` was in; any other repository
# with submodules is quiet, and so is everything while no prefix is set.
#
# Run by checks/group.nix (group, repos, git and jq on PATH); run by hand the same
# way.
set -u

root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
export HOME=$root/home GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME"
git config --global user.name tester
git config --global user.email tester@example.invalid
git config --global init.defaultBranch main
git config --global protocol.file.allow always # local submodule URLs

fails=0
ok() { printf 'ok    %s\n' "$1"; }
bad() {
  printf 'FAIL  %s\n' "$1"
  # What the command under test said last, to read the failure by.
  [ -z "${out:-}" ] || sed 's/^/        | /' <<<"$out" | cut -c1-240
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
gitok() { git -C "$1" status >/dev/null 2>&1; } # git reads the clone at $1
run() { # run COMMAND...: the output (both streams) in $out, the status in $code
  out=$("$@" 2>&1)
  code=$?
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
for n in m1 m2 m3; do remote "$n"; done
withsubs() { # withsubs NAME PATH...: a bare repository NAME whose submodules (ordinary ones) are at those paths
  local n=$1 p i=0
  shift
  remote "$n"
  for p in "$@"; do
    i=$((i + 1))
    git -C "$root/seed-$n" submodule add -q "$R/m$i.git" "$p" 2>/dev/null
  done
  git -C "$root/seed-$n" commit -q -m "submodules"
  git -C "$root/seed-$n" push -q origin main
}

G=$HOME/git/o
mkdir -p "$G"
store=$root/store
git init -q "$store"
git -C "$store" commit -q --allow-empty -m start
export REPOS_ROOT=$HOME/git REPOS_OWNERS='["o"]' REPOS_NESTED_OWNERS='["o"]'
export GROUP_STORE=$store GROUP_STORE_FILE='{host}/groups.conf' GROUP_HOST=lap
export GROUP_REPOS_ROOT=$HOME/git GROUP_REPOS=repos
export GROUP_CLAUDE_DIR=$root/claude GROUP_MENTIONS="" GROUP_REGISTRY="" GROUP_REWRITE="" GROUP_PROSE="" GROUP_PUBLISH_PREFIX=group-
export GROUP_CLAUDE_JSON=$root/none.json

# --- gitfile: a healthy submodule says nothing.
withsubs sup artifacts lib/deps
git clone -q --recurse-submodules "$R/sup.git" "$G/sup"
A=$G/sup/artifacts
D=$G/sup/lib/deps
run group doctor --only gitfile
check "gitfile: a submodule that git reads is not mentioned" [ "$code" -eq 0 ] '&&' hasf 'nothing out of place' '&&' [ -f "$A/.git" ] '&&' [ -f "$D/.git" ]

# --- gitfile: a submodule whose gitfile was written with an absolute path from before a move.
good=$(cat "$A/.git")
printf 'gitdir: /gone/before/sup/.git/modules/artifacts\n' >"$A/.git"
check "gitfile: git cannot read it now" not gitok "$A"
run group doctor --json --only gitfile
check "gitfile: reported, with the file it holds and the mend that is meant" [ "$code" -eq 1 ] '&&' [ "$(jq -r '.findings | length' <<<"$out")" -eq 1 ] '&&' \
  [ "$(jq -r '.findings[0].kind + "|" + .findings[0].place' <<<"$out")" = "gitfile|~/git/o/sup/artifacts" ] '&&' \
  [ "$(jq -r '.findings[0].what' <<<"$out")" = "its .git file points at /gone/before/sup/.git/modules/artifacts, which is not there: git cannot read this clone, so the checks that ask git about it see nothing" ] '&&' \
  [ "$(jq -r '.findings[0].hint' <<<"$out")" = "group doctor --fix (writes gitdir: ../.git/modules/artifacts)" ]
run group doctor --only gitfile
check "gitfile: printed as a block of its own" hasre '^gitfile  ~/git/o/sup/artifacts$' '&&' hasre '^  → group doctor --fix \(writes gitdir: \.\./\.git/modules/artifacts\)$'
before=$(cat "$A/.git")
run group doctor --fix -n --only gitfile
check "fix -n: says the line it would write, changes nothing, no report" [ "$code" -eq 0 ] '&&' [ "$(cat "$A/.git")" = "$before" ] '&&' hasre '^  → would write gitdir: \.\./\.git/modules/artifacts$' '&&' hasf '(-n: nothing was changed, and there is no report)'
run group doctor --fix --only gitfile
check "fix: writes the relative path git writes, git reads it, the old line is said" [ "$code" -eq 0 ] '&&' [ "$(cat "$A/.git")" = "$good" ] '&&' gitok "$A" '&&' \
  hasre '^  → wrote gitdir: \.\./\.git/modules/artifacts; git reads it now \(it said: gitdir: /gone/before/sup/\.git/modules/artifacts\)$' '&&' hasf 'nothing out of place'
run group doctor --fix --only gitfile
check "fix: a second run finds nothing to mend" [ "$code" -eq 0 ] '&&' not hasre '^gitfile  '

# --- gitfile: a submodule whose name has a slash (lib/deps), and its gitdir inside .git/modules.
good=$(cat "$D/.git")
printf 'gitdir: /gone/before/sup/.git/modules/lib/deps\n' >"$D/.git"
run group doctor --fix --only gitfile
check "fix: a submodule named with a slash is found by its whole name" [ "$code" -eq 0 ] '&&' [ "$(cat "$D/.git")" = "$good" ] '&&' gitok "$D"

# --- gitfile: nothing is guessed.
printf 'gitdir: /gone/before/sup/.git/modules/not-there\n' >"$A/.git"
run group doctor --json --only gitfile
check "none: no directory above it has that module, said, no hint" [ "$(jq -r '.findings[0].hint' <<<"$out")" = null ] '&&' \
  [ "$(jq -r '.findings[0].what' <<<"$out")" = "its .git file points at /gone/before/sup/.git/modules/not-there, which is not there: git cannot read this clone, so the checks that ask git about it see nothing; no directory above it has .git/modules/not-there" ]
run group doctor --fix --only gitfile
check "none: --fix leaves it, says why, exit 1" [ "$code" -eq 1 ] '&&' [ "$(cat "$A/.git")" = 'gitdir: /gone/before/sup/.git/modules/not-there' ] '&&' hasre '^  ✗ left as it is: no directory above it has \.git/modules/not-there$'
printf 'gitdir: /gone/before/sup/.git/modules/artifacts\n' >"$A/.git"
mkdir -p "$G/.git/modules/artifacts"
run group doctor --json --only gitfile
check "several: two directories above it have the module, said, no hint" [ "$(jq -r '.findings | length' <<<"$out")" -eq 1 ] '&&' [ "$(jq -r '.findings[0].hint' <<<"$out")" = null ] '&&' \
  jq -e '.findings[0].what | test("2 directories above it have \\.git/modules/artifacts \\(.*\\): which one is it\\?$")' <<<"$out"
run group doctor --fix --only gitfile
check "several: --fix leaves it" [ "$code" -eq 1 ] '&&' [ "$(cat "$A/.git")" = 'gitdir: /gone/before/sup/.git/modules/artifacts' ]
rm -rf "$G/.git"
printf 'gitdir: /somewhere/else\n' >"$A/.git"
run group doctor --json --only gitfile
check "other: a gitfile that points into neither .git/modules nor .git/worktrees has nothing to look for" [ "$(jq -r '.findings[0].hint' <<<"$out")" = null ] '&&' \
  jq -e '.findings[0].what | endswith("so there is nothing to look for")' <<<"$out"
printf '%s\n' "$good" >/dev/null
printf 'gitdir: ../.git/modules/artifacts\n' >"$A/.git"

# --- gitfile: the mend is checked, and undone when git still cannot read the clone.
printf 'gitdir: /gone/before/sup/.git/modules/artifacts\n' >"$A/.git"
git config -f "$G/sup/.git/modules/artifacts/config" core.worktree /gone/before/sup/artifacts
run group doctor --fix --only gitfile
check "checked: git still cannot read it after the change, so the file is put back, said, exit 1" [ "$code" -eq 1 ] '&&' [ "$(cat "$A/.git")" = 'gitdir: /gone/before/sup/.git/modules/artifacts' ] '&&' \
  hasre '^  ✗ left as it is: git still cannot read it after the change \(the file is as it was\)$'
git config -f "$G/sup/.git/modules/artifacts/config" --unset core.worktree
run group doctor --fix --only gitfile
check "checked: and when it can, the same run works" [ "$code" -eq 0 ] '&&' gitok "$A"

# --- gitfile: a linked worktree whose repository moved by hand.
remote wrepo
git clone -q "$R/wrepo.git" "$G/wrepo"
git -C "$G/wrepo" worktree add -q -b wt "$G/wrepo-wt"
mv "$G/wrepo" "$G/wrepo2"
check "worktree: git cannot read it after its repository moved" not gitok "$G/wrepo-wt"
run group doctor --json --only gitfile
check "worktree: reported by the clone that lists it, with git's own repair as the mend" [ "$code" -eq 1 ] '&&' [ "$(jq -r '.findings | length' <<<"$out")" -eq 1 ] '&&' \
  [ "$(jq -r '.findings[0].place' <<<"$out")" = "~/git/o/wrepo-wt" ] '&&' \
  [ "$(jq -r '.findings[0].hint' <<<"$out")" = "group doctor --fix (git -C ~/git/o/wrepo2 worktree repair ~/git/o/wrepo-wt)" ]
run group doctor --fix -n --only gitfile
check "worktree: -n says the command, changes nothing" [ "$code" -eq 0 ] '&&' hasre '^  → would run git -C ~/git/o/wrepo2 worktree repair ~/git/o/wrepo-wt$' '&&' not gitok "$G/wrepo-wt"
run group doctor --fix --only gitfile
check "worktree: --fix repairs it, git reads it, the report is of what is left" [ "$code" -eq 0 ] '&&' gitok "$G/wrepo-wt" '&&' hasre '^  → git -C ~/git/o/wrepo2 worktree repair: git reads it now \(it said: gitdir: ' '&&' hasf 'nothing out of place'

# --- halfgroup: a repository named like a group that holds ordinary submodules.
withsubs group-half sub sub2
git clone -q --recurse-submodules "$R/group-half.git" "$G/half"
run group doctor --json --only halfgroup
check "halfgroup: a group- repository with submodules not kept like clones is reported, with each add" [ "$code" -eq 1 ] '&&' [ "$(jq -r '.findings | length' <<<"$out")" -eq 1 ] '&&' \
  [ "$(jq -r '.findings[0].kind + "|" + .findings[0].place' <<<"$out")" = "halfgroup|~/git/o/half" ] '&&' \
  [ "$(jq -r '.findings[0].what' <<<"$out")" = "named like a group (remotes/group-half), but it holds submodules that are not kept like clones: sub, sub2; group leaves them out of status, record and doctor" ] '&&' \
  [ "$(jq -r '.findings[0].hint' <<<"$out")" = "group -C ~/git/o/half add ~/git/o/half/sub && group -C ~/git/o/half add ~/git/o/half/sub2" ]
# Quiet: the same submodules in a repository that is not named like a group (the
# other four of the author's), a group- repository whose members are kept like clones.
withsubs plain sub
git clone -q "$R/plain.git" "$G/plain"
remote group-ok
git -C "$root/seed-group-ok" submodule add -q "$R/m3.git" m 2>/dev/null
git -C "$root/seed-group-ok" config -f .gitmodules submodule.m.ignore all
git -C "$root/seed-group-ok" config -f .gitmodules submodule.m.update none
git -C "$root/seed-group-ok" add -A
git -C "$root/seed-group-ok" commit -q -m "member kept like a clone"
git -C "$root/seed-group-ok" push -q origin main
git clone -q "$R/group-ok.git" "$G/ok"
run group doctor --json --only halfgroup
check "halfgroup: a repository not named like a group, and a group with its members kept, are quiet" [ "$(jq -r '[.findings[].place] | join(",")' <<<"$out")" = "~/git/o/half" ]
run env GROUP_PUBLISH_PREFIX= group doctor --only halfgroup
check "halfgroup: with no prefix set it is inert" [ "$code" -eq 0 ] '&&' hasf 'nothing out of place'
# One of two kept: only the other is named.
git -C "$G/half" config -f .gitmodules submodule.sub.ignore all
git -C "$G/half" config -f .gitmodules submodule.sub.update none
run group doctor --json --only halfgroup
check "halfgroup: a member kept like a clone is not named, the other still is" [ "$(jq -r '.findings[0].what' <<<"$out")" = "named like a group (remotes/group-half), but it holds submodules that are not kept like clones: sub2; group leaves them out of status, record and doctor" ] '&&' \
  [ "$(jq -r '.findings[0].hint' <<<"$out")" = "group -C ~/git/o/half add ~/git/o/half/sub2" ]
git -C "$G/half" checkout -q -- .gitmodules
# The command the report names does what it says.
run group -C "$G/half" add "$G/half/sub"
run group -C "$G/half" add "$G/half/sub2"
run group doctor --only halfgroup
check "halfgroup: after the add it names, the repository is a group and the report is empty" [ "$code" -eq 0 ] '&&' hasf 'nothing out of place'

# --- usage: the new kinds are parts doctor knows.
run group doctor --only nonsense
check "usage: an unknown part runs nothing and finds nothing" [ "$code" -eq 0 ] '&&' hasf 'nothing out of place'

echo
if [ "$fails" -eq 0 ]; then echo "all passed"; else echo "$fails failed"; fi
[ "$fails" -eq 0 ]
