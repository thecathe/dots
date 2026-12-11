#!/usr/bin/env bash
# Behaviour of repos against real repositories under a throwaway root: a
# repository with a bare origin, merged and unmerged branches, a dirty tree
# and a linked worktree; one with no remote, detached; one on master; a linked
# worktree at the top level (skipped as a repository); an excluded one; and,
# near the end, a clean filter's size-only change, `pull` against one
# origin with clones in each state it reports, and `push`, with a clone per
# case and a second clone of each origin standing in for another machine; then
# nested repositories (submodules counted as repositories). Run by
# checks/repos.nix (repos, git and jq on PATH); run by hand the same way.
set -u

root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
export HOME=$root/home GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME"
git config --global user.name tester
git config --global user.email tester@example.invalid
git config --global init.defaultBranch main
git config --global core.editor false

fails=0
ok() { printf 'ok    %s\n' "$1"; }
bad() {
  printf 'FAIL  %s\n' "$1"
  fails=$((fails + 1))
}
# check NAME CONDITION...: several conditions are joined by an argument '&&' (quoted:
# an unquoted && ends the check's own command, and whatever follows it is not
# part of the assertion at all), and every one must hold. A condition that reads
# stdin cannot be joined to another (the first would use it up): `has` is the
# one for the last output.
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
# has LINE: whether the last output ($out) has exactly that line
has() { grep -qx -- "$1" <<<"$out"; }
hasre() { grep -qE -- "$1" <<<"$out"; } # hasre REGEX: a line of the last output matches
# field ID JQ-EXPR: that field of the repository ID in the last status
field() { jq -r --arg id "$1" ".repos[] | select(.id == \$id) | $2" <<<"$json"; }
is() { [ "$(field "$1" "$2")" = "$3" ]; }
# listed ID: whether the last status lists the repository
listed() { jq -e --arg id "$1" '.repos[] | select(.id == $id)' <<<"$json" >/dev/null; }
json_ok() { jq -e . <<<"$json" >/dev/null; }
commit() { # commit DIR FILE CONTENT MESSAGE
  printf '%s\n' "$3" >"$1/$2"
  git -C "$1" add "$2"
  git -C "$1" commit -q -m "$4"
}

g=$root/git
export REPOS_ROOT=$g
export REPOS_INTEGRATION='{"o/legacy":"master"}'
export REPOS_EXCLUDE='["o/skip"]'
unset REPOS_CONFIG

# o/a: origin, branches, dirty, a worktree at the top level.
origin=$root/a.git
git init -q --bare "$origin"
mkdir -p "$g/o"
git clone -q "$origin" "$g/o/a" 2>/dev/null
A=$g/o/a
commit "$A" README "one" "docs: one"
git -C "$A" push -q origin main
git -C "$A" switch -q -c chore/done
commit "$A" done "x" "chore: done"
git -C "$A" switch -q main
git -C "$A" merge -q --no-ff -m "Merge branch 'chore/done'" chore/done
git -C "$A" switch -q -c feat/wip
commit "$A" wip "y" "feat: wip 1"
commit "$A" wip2 "z" "feat: wip 2"
git -C "$A" push -q -u origin feat/wip 2>/dev/null
git -C "$A" push -q origin --delete feat/wip 2>/dev/null # its upstream is now gone
git -C "$A" fetch -q --prune
git -C "$A" switch -q main
git -C "$A" worktree add -q "$g/o/a-wt" -b feat/other
echo dirty >"$A/README"
echo untracked >"$g/o/a-wt/new"

# o/b: no remote, detached HEAD.
git init -q "$g/o/b"
commit "$g/o/b" f "1" "one"
commit "$g/o/b" f "2" "two"
git -C "$g/o/b" checkout -q HEAD~1

# o/legacy: master, named by the integration map.
git init -q -b master "$g/o/legacy"
commit "$g/o/legacy" f "1" "one"
git -C "$g/o/legacy" switch -q -c topic
commit "$g/o/legacy" t "1" "topic"
git -C "$g/o/legacy" switch -q master

# o/skip: excluded. o/notgit: no .git at all.
git init -q "$g/o/skip"
mkdir -p "$g/o/notgit"

json=$(repos --json)
check "status is JSON" json_ok
check "root reported" [ "$(jq -r .root <<<"$json")" = "$g" ]
check "three repositories, sorted" [ "$(jq -r '.repos | map(.id) | join(",")' <<<"$json")" = "o/a,o/b,o/legacy" ]
check "the top-level worktree is not a repository" not listed o/a-wt
check "excluded one left out" not listed o/skip

check "a: branch main" is o/a .branch main
check "a: upstream" is o/a .upstream origin/main
check "a: ahead 2 (merge + chore)" is o/a .ahead 2
check "a: behind 0" is o/a .behind 0
check "a: one changed path" is o/a .dirty 1
check "a: no operation" is o/a .operation null
check "a: fetched set" [ "$(field o/a .fetched)" != null ]
check "a: integration main" is o/a .integration main
check "a: chore/done merged" is o/a '.branches[] | select(.name == "chore/done") | .merged' true
check "a: feat/wip unmerged, 2 ahead, upstream gone" is o/a '.branches[] | select(.name == "feat/wip") | [.merged, .ahead, .gone] | join(",")' "false,2,true"
check "a: main is head and integration" is o/a '.branches[] | select(.name == "main") | [.head, .integration] | join(",")' "true,true"
# feat/other (the worktree's branch) sits on main's commit, so it counts as merged.
check "a: unmerged 1 (feat/wip)" is o/a .unmerged 1
check "a: feat/other merged, nothing beyond main" is o/a '.branches[] | select(.name == "feat/other") | [.merged, .ahead] | join(",")' "true,0"
check "a: worktrees main first" is o/a '.worktrees[0] | [.main, .path] | join(",")' "true,$A"
check "a: linked worktree with its branch and one changed path" is o/a '.worktrees[1] | [.main, .path, .branch, .dirty, .exists] | map(tostring) | join(",")' "false,$g/o/a-wt,feat/other,1,true"

check "b: detached" is o/b .detached true
check "b: no upstream, no remote" is o/b '[.upstream, .remote, .ahead] | map(tostring) | join(",")' "null,null,null"
check "b: integration main" is o/b .integration main

check "legacy: integration from the map" is o/legacy .integration master
check "legacy: topic unmerged by master" is o/legacy '.branches[] | select(.name == "topic") | .merged' false

table=$(repos)
check "table lists each repository" grep -q "^o/a " <<<"$table"
check "table says changed" grep -q "1 changed" <<<"$table"
check "table says unmerged" grep -q "1 unmerged" <<<"$table"
check "table says worktree" grep -q "1 worktree " <<<"$table"

# Operation in progress.
git -C "$g/o/legacy" switch -q topic
printf 'conflict\n' >"$g/o/legacy/f"
git -C "$g/o/legacy" commit -q -am "topic: f"
git -C "$g/o/legacy" switch -q master
printf 'other\n' >"$g/o/legacy/f"
git -C "$g/o/legacy" commit -q -am "master: f"
git -C "$g/o/legacy" merge -q topic >/dev/null 2>&1 || true
json=$(repos --json)
check "legacy: merge in progress" is o/legacy .operation merge
git -C "$g/o/legacy" merge --abort

# Actions.
out=$(repos path o/a)
check "path" [ "$out" = "$A" ]
out=$(repos path o/none 2>&1)
code=$?
check "path of a missing repository: exit 2" [ "$code" -eq 2 ]

out=$(repos branch-delete o/a feat/wip 2>&1)
code=$?
check "unmerged branch is refused (exit 3)" [ "$code" -eq 3 ]
check "...with git's reason on stdout" grep -q "not fully merged" <<<"$out"
check "...and still there" git -C "$A" show-ref -q --verify refs/heads/feat/wip
out=$(repos branch-delete o/a chore/done 2>&1)
code=$?
check "merged branch deleted" [ "$code" -eq 0 ]
check "...and gone" not git -C "$A" show-ref -q --verify refs/heads/chore/done

out=$(repos worktree-remove o/a "$g/o/a-wt" 2>&1)
code=$?
check "dirty worktree is refused (exit 3)" [ "$code" -eq 3 ]
check "...and still there" [ -d "$g/o/a-wt" ]
rm "$g/o/a-wt/new"
out=$(repos worktree-remove o/a "$g/o/a-wt" 2>&1)
code=$?
check "clean worktree removed" [ "$code" -eq 0 ]
check "...and gone" [ ! -d "$g/o/a-wt" ]

# Branch actions. feat/wip's upstream is gone; feat/other has none.
out=$(repos branch-publish o/a feat/wip 2>&1)
code=$?
check "publish recreates the gone upstream" [ "$code" -eq 0 ]
json=$(repos --json)
check "...no longer gone, in step" is o/a '.branches[] | select(.name == "feat/wip") | [.gone, .aheadUpstream, .behindUpstream] | map(tostring) | join(",")' "false,0,0"
check "a branch without an upstream has null counts" is o/a '.branches[] | select(.name == "feat/other") | [.aheadUpstream, .behindUpstream] | map(tostring) | join(",")' "null,null"
git -C "$A" switch -q feat/wip
commit "$A" wip3 "w" "feat: wip 3"
json=$(repos --json)
check "ahead of its upstream after a commit" is o/a '.branches[] | select(.name == "feat/wip") | .aheadUpstream' 1
out=$(repos branch-push o/a feat/wip 2>&1)
code=$?
check "push" [ "$code" -eq 0 ]
json=$(repos --json)
check "...now in step" is o/a '.branches[] | select(.name == "feat/wip") | .aheadUpstream' 0
out=$(repos branch-push o/a feat/other 2>&1)
code=$?
check "push without an upstream is refused (exit 3)" [ "$code" -eq 3 ]
git clone -q "$origin" "$root/other" 2>/dev/null
git -C "$root/other" switch -q feat/wip
commit "$root/other" theirs "t" "theirs"
git -C "$root/other" push -q origin feat/wip 2>/dev/null
git -C "$A" fetch -q
json=$(repos --json)
check "behind its upstream after their push" is o/a '.branches[] | select(.name == "feat/wip") | .behindUpstream' 1
out=$(repos branch-pull o/a main 2>&1)
code=$?
check "pull of a branch not checked out is refused (exit 3)" [ "$code" -eq 3 ]
out=$(repos branch-pull o/a feat/wip 2>&1)
code=$?
check "pull fast-forwards" [ "$code" -eq 0 ]
json=$(repos --json)
check "...and in step" is o/a '.branches[] | select(.name == "feat/wip") | .behindUpstream' 0
out=$(repos branch-switch o/a main 2>&1)
code=$?
check "switch with uncommitted changes is refused (exit 3)" [ "$code" -eq 3 ]
git -C "$A" checkout -q -- README
out=$(repos branch-switch o/a main 2>&1)
code=$?
check "switch when clean" [ "$code" -eq 0 ]
check "...is on main" [ "$(git -C "$A" symbolic-ref --short HEAD)" = main ]

rm -rf "$g/o/b"
git -C "$A" worktree add -q "$root/elsewhere" -b feat/else
rm -rf "$root/elsewhere"
json=$(repos --json)
check "a worktree whose directory is gone says so" is o/a '.worktrees[] | select(.path == "'"$root"'/elsewhere") | .exists' false
out=$(repos worktree-prune o/a 2>&1)
json=$(repos --json)
check "worktree-prune forgets it" [ "$(field o/a '[.worktrees[] | select(.path == "'"$root"'/elsewhere")] | length')" = 0 ]

out=$(repos fetch o/a 2>&1)
code=$?
check "fetch from the bare origin" [ "$code" -eq 0 ]
check "...reports it" grep -q "^o/a: fetched" <<<"$out"
json=$(repos --json)
check "...and fetched is now set" [ "$(field o/a .fetched)" != null ]
out=$(repos fetch o/legacy 2>&1)
code=$?
check "fetch with no remote is not an error" [ "$code" -eq 0 ]
check "...and says so" grep -q "no remote" <<<"$out"
git -C "$A" remote set-url origin "$root/missing.git"
out=$(repos fetch 2>&1)
code=$?
check "a failing fetch is exit 3" [ "$code" -eq 3 ]
check "...naming the repository" grep -q "^o/a: failed" <<<"$out"

# The config file, as the module writes it.
conf=$root/conf.json
printf '{"root":"%s","integration":{"o/legacy":"master"},"exclude":["o/legacy"]}\n' "$g" >"$conf"
json=$(env -u REPOS_ROOT -u REPOS_INTEGRATION -u REPOS_EXCLUDE REPOS_CONFIG="$conf" repos --json)
check "config file: root" [ "$(jq -r .root <<<"$json")" = "$g" ]
check "config file: exclude" not listed o/legacy
json=$(env -u REPOS_INTEGRATION -u REPOS_EXCLUDE REPOS_CONFIG="$conf" REPOS_EXCLUDE='[]' repos --json)
check "environment overrides a config field" jq -e '.repos[] | select(.id == "o/legacy") | select(.integration == "master")' <<<"$json" >/dev/null

# Owners: only the repositories of the named owners are listed (and fetched). A
# second owner, q, so there is something to leave out. By now o/b is gone and
# o/skip is excluded, so o lists o/a and o/legacy.
mkdir -p "$g/q"
for r in x y; do
  git init -q "$g/q/$r"
  commit "$g/q/$r" f "1" "one"
done
ids() { jq -r '.repos | map(.id) | join(",")' <<<"$json"; }

json=$(repos --json)
check "owners: none named lists every owner" [ "$(ids)" = "o/a,o/legacy,q/x,q/y" ]
json=$(REPOS_OWNERS='[]' repos --json)
check "owners: an empty list is the same" [ "$(ids)" = "o/a,o/legacy,q/x,q/y" ]
json=$(REPOS_OWNERS='["q"]' repos --json)
check "owners: only the named owner" [ "$(ids)" = "q/x,q/y" ]
json=$(REPOS_OWNERS='["o","q"]' repos --json)
check "owners: several, all of them" [ "$(ids)" = "o/a,o/legacy,q/x,q/y" ]
json=$(REPOS_OWNERS='["nobody"]' repos --json)
check "owners: a name matching nothing lists nothing, as valid JSON" [ "$(jq -c .repos <<<"$json")" = '[]' ]
json=$(REPOS_OWNERS='["q"]' REPOS_EXCLUDE='["q/y"]' repos --json)
check "owners: exclude still removes single repositories" [ "$(ids)" = "q/x" ]
out=$(REPOS_OWNERS='["q"]' repos)
check "owners: the table lists only that owner" [ "$(wc -l <<<"$out")" -eq 2 ]
check "...and not the other" not grep -q '^o/' <<<"$out"
out=$(REPOS_OWNERS='["q"]' repos fetch 2>&1)
check "owners: a bare fetch covers only that owner" [ "$out" = "$(printf 'q/x: no remote\nq/y: no remote')" ]
out=$(REPOS_OWNERS='["q"]' repos path o/a)
check "owners: a repository named explicitly is still found" [ "$out" = "$A" ]
printf '{"root":"%s","owners":["q"]}\n' "$g" >"$conf"
json=$(env -u REPOS_ROOT -u REPOS_EXCLUDE REPOS_CONFIG="$conf" repos --json)
check "config file: owners" [ "$(ids)" = "q/x,q/y" ]

# Changed paths are counted by content: a file whose size differs from the
# index's but whose content through a clean filter does not (dots' DMS
# settings.json) is listed by `git status` and is not a change. And `pull`:
# owner p, one origin, a clone that pushes and five that are behind it.
P=$root/p.git
git init -q --bare "$P"
git config --global filter.strip.clean "tr -d X"
mkdir -p "$g/p"
git clone -q "$P" "$g/p/pusher" 2>/dev/null
commit "$g/p/pusher" f "1" "one"
commit "$g/p/pusher" g "1" "two"
printf 's filter=strip\n' >"$g/p/pusher/.gitattributes"
commit "$g/p/pusher" s "abc" "three"
git -C "$g/p/pusher" add .gitattributes
git -C "$g/p/pusher" commit -q -m attributes
git -C "$g/p/pusher" push -q origin main
for r in up dirty-ok blocked diverged filter; do git clone -q "$P" "$g/p/$r" 2>/dev/null; done
commit "$g/p/pusher" f "2" "upstream changes f"
git -C "$g/p/pusher" push -q origin main
for r in up dirty-ok blocked diverged filter; do git -C "$g/p/$r" fetch -q; done
echo local >"$g/p/dirty-ok/g"
echo local >"$g/p/blocked/f"
commit "$g/p/diverged" h "1" "local only"
printf 'abcX\n' >"$g/p/filter/s"

check "filter: git status lists the file" [ -n "$(git -C "$g/p/filter" status --porcelain)" ]
json=$(REPOS_OWNERS='["p"]' repos --json)
check "filter: ...but it is not a changed path" is p/filter .dirty 0
check "a real change still counts" is p/dirty-ok .dirty 1
mkdir -p "$g/p/up/newdir"
touch "$g/p/up/newdir/a" "$g/p/up/newdir/b"
json=$(REPOS_OWNERS='["p"]' repos --json)
check "an untracked directory counts once, as git status shows it" is p/up .dirty 1
rm -rf "$g/p/up/newdir"

out=$(REPOS_OWNERS='["p"]' repos pull 2>&1)
code=$?
check "pull: one not fast-forwarded is exit 3" [ "$code" -eq 3 ]
check "pull: a clean one behind is pulled" has "p/up: pulled 1"
check "pull: local changes the pull does not touch do not stop it" has "p/dirty-ok: pulled 1"
check "pull: ...and are kept" [ "$(cat "$g/p/dirty-ok/g")" = local ]
check "pull: the filter's size-only change does not stop it" has "p/filter: pulled 1"
check "pull: local changes in the way are refused" has "p/blocked: not pulled: local changes are in the way"
check "pull: ...and kept" [ "$(cat "$g/p/blocked/f")" = local ]
check "pull: a diverged branch is refused" has "p/diverged: not pulled: diverged from its upstream"
check "pull: ...and not merged" [ "$(git -C "$g/p/diverged" rev-list --count --merges HEAD)" = 0 ]
check "pull: one in step is up to date" has "p/pusher: up to date"
out=$(REPOS_OWNERS='["p"]' repos pull p/up 2>&1)
code=$?
check "pull: one named, nothing to do, exit 0" [ "$code" -eq 0 ] '&&' [ "$out" = "p/up: up to date" ]
out=$(repos pull o/legacy q/x 2>&1)
code=$?
check "pull: no remote is not an error" [ "$code" -eq 0 ]
check "...and says so" [ "$out" = "$(printf 'o/legacy: no remote\nq/x: no remote')" ]
git -C "$g/p/up" switch -q -c topic
out=$(repos pull p/up 2>&1)
check "pull: a branch with no upstream says so" [ "$out" = "p/up: no upstream" ]
git -C "$g/p/up" checkout -q --detach
out=$(repos pull p/up 2>&1)
check "pull: detached says so" [ "$out" = "p/up: detached" ]

# push: owner s, each repository with its own origin and a second clone
# ($root/other-NAME) that pushes the remote side's commits.
mkdir -p "$g/s"
pair() { # pair NAME: an origin with one commit (files f and g), cloned to s/NAME and other-NAME
  git init -q --bare "$root/s-$1.git"
  git clone -q "$root/s-$1.git" "$g/s/$1" 2>/dev/null
  printf 'a\nb\nc\n' >"$g/s/$1/f"
  commit "$g/s/$1" g "1" "base"
  git -C "$g/s/$1" add f
  git -C "$g/s/$1" commit -q -m "base f"
  git -C "$g/s/$1" push -q origin main
  git clone -q "$root/s-$1.git" "$root/other-$1" 2>/dev/null
}
remote_side() { # remote_side NAME FILE CONTENT: the other machine commits and pushes
  commit "$root/other-$1" "$2" "$3" "remote: $2"
  git -C "$root/other-$1" push -q origin HEAD
}
heads() { git -C "$g/s/$1" rev-parse HEAD; }
on_origin() { git --git-dir="$root/s-$1.git" rev-parse "${2:-main}"; }

pair ahead
commit "$g/s/ahead" h "1" "local"
pair clean
commit "$g/s/clean" h "1" "local h"
remote_side clean g "2"
pair conflict
commit "$g/s/conflict" g "local" "local g"
remote_side conflict g "remote"
conflict_head=$(heads conflict)
conflict_origin=$(on_origin conflict)
pair delete
git -C "$g/s/delete" rm -q g
git -C "$g/s/delete" commit -q -m "local: delete g"
remote_side delete g "changed"
pair inway
commit "$g/s/inway" h "1" "local h"
remote_side inway g "2"
echo uncommitted >"$g/s/inway/g"
inway_head=$(heads inway)
pair side
git -C "$g/s/side" push -q -u origin main:topic 2>/dev/null
git -C "$g/s/side" branch -q --track topic origin/topic
git -C "$g/s/side" switch -q topic
commit "$g/s/side" h "1" "local topic"
git -C "$g/s/side" switch -q main
git -C "$root/other-side" fetch -q
git -C "$root/other-side" switch -q topic 2>/dev/null
remote_side side g "2"
echo uncommitted >"$g/s/side/f"
pair rename
git -C "$g/s/rename" branch -q -m main mine
git -C "$g/s/rename" branch -q -u origin/main mine
commit "$g/s/rename" h "1" "local"
pair still
git -C "$g/s/still" switch -q -c unpublished
commit "$g/s/still" h "1" "not on the remote"

out=$(REPOS_OWNERS='["s"]' repos push 2>&1)
code=$?
printf '%s\n' "$out" | sed 's/^/      /'
check "push: one refused is exit 3" [ "$code" -eq 3 ]
check "push: ahead is pushed" has "s/ahead: main: pushed 1"
check "push: ...and the origin has it" [ "$(on_origin ahead)" = "$(heads ahead)" ]
check "push: diverged with a clean merge is merged and pushed" has "s/clean: main: merged origin/main, pushed 2"
check "push: ...a merge commit with both sides" [ "$(git -C "$g/s/clean" rev-list --count --merges HEAD)" = 1 ] '&&' \
  [ "$(cat "$g/s/clean/g")" = 2 ] '&&' [ "$(cat "$g/s/clean/h")" = 1 ]
check "push: ...the tree is clean after" [ -z "$(git -C "$g/s/clean" status --porcelain)" ]
check "push: ...and the origin has it" [ "$(on_origin clean)" = "$(heads clean)" ]
check "push: a conflicting merge is refused" has "s/conflict: main: not pushed: diverged from origin/main, and merging it conflicts in 1 file(s)"
check "push: ...nothing moved, locally or on the origin" [ "$(heads conflict)" = "$conflict_head" ] '&&' [ "$(on_origin conflict)" = "$conflict_origin" ]
check "push: ...and the tree is untouched" [ -z "$(git -C "$g/s/conflict" status --porcelain)" ] '&&' [ "$(cat "$g/s/conflict/g")" = local ]
check "push: a modify/delete conflict is refused" grep -q "^s/delete: main: not pushed: diverged from origin/main, and merging it conflicts" <<<"$out"
check "push: a clean merge with local changes in the way is refused" has "s/inway: main: not pushed: diverged from origin/main; it merges cleanly, but local changes are in the way"
check "push: ...the change is kept and nothing moved" [ "$(cat "$g/s/inway/g")" = uncommitted ] '&&' [ "$(heads inway)" = "$inway_head" ]
check "push: a branch not checked out is merged and pushed" has "s/side: topic: merged origin/topic, pushed 2"
check "push: ...without touching the worktree" [ "$(git -C "$g/s/side" symbolic-ref --short HEAD)" = main ] '&&' [ "$(cat "$g/s/side/f")" = uncommitted ]
check "push: ...and the origin has it" [ "$(on_origin side topic)" = "$(git -C "$g/s/side" rev-parse topic)" ]
check "push: an upstream of another name is refused" has "s/rename: mine: not pushed: its upstream origin/main has another name (push it by hand)"
check "push: ...and not pushed" [ "$(on_origin rename)" != "$(heads rename)" ]
check "push: a branch with no upstream is left alone" has "s/still: nothing to push"
check "push: ...and not published" not git --git-dir="$root/s-still.git" rev-parse -q --verify unpublished
out=$(repos push s/ahead 2>&1)
code=$?
check "push: again, nothing to push, exit 0" [ "$code" -eq 0 ] '&&' [ "$out" = "s/ahead: nothing to push" ]
out=$(repos push o/legacy 2>&1)
check "push: no remote says so" [ "$out" = "o/legacy: no remote" ]

# Nested: n/super lists its checked-out submodules (REPOS_NESTED). paper is a
# clone added in place (its .git a directory), other is added by git (its .git
# a file, the absorbed layout), absent is registered but not checked out here,
# skipped is excluded by ID. n/plain has a submodule but is not nested.
git config --global protocol.file.allow always # local submodule URLs
for p in paper other absent skipped plainsub; do
  git init -q --bare "$root/n-$p.git"
  git clone -q "$root/n-$p.git" "$root/seed-$p" 2>/dev/null
  commit "$root/seed-$p" f "1" "one"
  git -C "$root/seed-$p" push -q origin main
done
mkdir -p "$g/n"
git init -q --bare "$root/n-super.git"
git clone -q "$root/n-super.git" "$g/n/super" 2>/dev/null
S=$g/n/super
git clone -q "$root/n-paper.git" "$S/paper"
git -C "$S" submodule add -q "$root/n-paper.git" paper
for p in other absent skipped; do git -C "$S" submodule add -q "$root/n-$p.git" "$p"; done
git -C "$S" commit -q -m "chore: papers"
git -C "$S" push -q -u origin main 2>/dev/null
git -C "$S" submodule deinit -q absent
git init -q "$g/n/plain"
git -C "$g/n/plain" submodule add -q "$root/n-plainsub.git" sub
git -C "$g/n/plain" commit -q -m "chore: sub"

export REPOS_NESTED='["n/super"]'
json=$(REPOS_OWNERS='["n"]' REPOS_EXCLUDE='["n/super/skipped"]' repos --json)
check "nested: checked-out submodules listed after their superproject" \
  [ "$(jq -r '.repos | map(.id) | join(",")' <<<"$json")" = "n/plain,n/super,n/super/other,n/super/paper" ]
check "nested: .git a directory or a file both count" [ -d "$S/paper/.git" ] '&&' [ -f "$S/other/.git" ]
check "nested: owner, name and parent" is n/super/paper '[.owner, .name, .parent] | join(",")' "n,super/paper,n/super"
check "nested: a superproject has no parent" is n/super .parent null
check "nested: on its branch with its upstream" is n/super/other '[.branch, .upstream] | join(",")' "main,origin/main"
check "nested: an absorbed one's worktree is itself" is n/super/other '.worktrees[0] | [.main, .path] | map(tostring) | join(",")' "true,$S/other"
json=$(REPOS_OWNERS='["n"]' REPOS_NESTED='[]' repos --json)
check "nested: off, no submodule is listed" [ "$(jq -r '.repos | map(.id) | join(",")' <<<"$json")" = "n/plain,n/super" ]
check "nested: path of a nested one" [ "$(repos path n/super/other)" = "$S/other" ]
repos path n/super/absent >/dev/null 2>&1
check "nested: one not checked out is not found (2)" [ $? -eq 2 ]
repos push n/nothere >/dev/null 2>&1
check "nested: a named repository that is missing is exit 2" [ $? -eq 2 ]

commit "$S/paper" g "1" "paper: local"
commit "$S/other" g "1" "other: local"
commit "$root/seed-skipped" g "1" "skipped: remote"
git -C "$root/seed-skipped" push -q origin main
out=$(REPOS_EXCLUDE='["n/super/skipped"]' repos push n/super 2>&1)
code=$?
printf '%s\n' "$out" | sed 's/^/      /'
check "nested: push of the superproject covers them, exit 0" [ "$code" -eq 0 ]
check "nested: ...superproject" has "n/super: nothing to push"
check "nested: ...a clone in place" has "n/super/paper: main: pushed 1"
check "nested: ...an absorbed one" has "n/super/other: main: pushed 1"
check "nested: ...and the origin has it" [ "$(git --git-dir="$root/n-other.git" rev-parse main)" = "$(git -C "$S/other" rev-parse main)" ]
check "nested: ...not the excluded one" not grep -q "skipped" <<<"$out"
commit "$root/seed-paper" h "1" "paper: from another machine"
git -C "$root/seed-paper" pull -q --no-rebase 2>/dev/null
git -C "$root/seed-paper" push -q origin main
out=$(REPOS_EXCLUDE='["n/super/skipped"]' repos pull n/super 2>&1)
printf '%s\n' "$out" | sed 's/^/      /'
check "nested: pull of the superproject covers them" has "n/super/paper: pulled 2" '&&' \
  has "n/super/other: up to date" '&&' has "n/super: up to date"
json=$(REPOS_OWNERS='["n"]' repos --json)
check "nested: an absorbed one's fetch time is read" [ "$(field n/super/other .fetched)" != null ]
check "nested: an absorbed one has no linked worktree" is n/super/other '.worktrees | length' 1
out=$(repos fetch n/super/paper 2>&1)
check "nested: one named alone is only itself" [ "$out" = "n/super/paper: fetched" ]
out=$(repos pull n/plain 2>&1)
check "nested: a superproject not nested is only itself" [ "$out" = "n/plain: no remote" ]
# Push order and the guard. A superproject commit pinning a new paper commit:
# the paper goes up first, so git's check lets the superproject follow.
commit "$S/paper" k "1" "paper: pinned"
git -C "$S" add paper
git -C "$S" commit -q -m "chore: pin paper"
out=$(REPOS_EXCLUDE='["n/super/skipped"]' repos push n/super 2>&1)
code=$?
printf '%s\n' "$out" | sed 's/^/      /'
check "nested: push takes the submodule before its superproject" \
  [ "$(grep -n '^n/super/paper: ' <<<"$out" | cut -d: -f1)" -lt "$(grep -n '^n/super: ' <<<"$out" | cut -d: -f1)" ]
check "nested: ...both pushed, exit 0" [ "$code" -eq 0 ] '&&' has "n/super/paper: main: pushed 1" '&&' \
  has "n/super: main: pushed 1"
# other's own push is refused (its remote conflicts), so the superproject commit
# pinning other's unpushed commit must not go up either.
git -C "$root/seed-other" pull -q --no-rebase 2>/dev/null
commit "$root/seed-other" g "remote" "other: remote"
git -C "$root/seed-other" push -q origin main
commit "$S/other" g "local" "other: local"
git -C "$S" add other
git -C "$S" commit -q -m "chore: pin other"
super_before=$(git --git-dir="$root/n-super.git" rev-parse main)
out=$(REPOS_EXCLUDE='["n/super/skipped"]' repos push n/super 2>&1)
code=$?
printf '%s\n' "$out" | sed 's/^/      /'
check "nested: the submodule's push is refused" [ "$code" -eq 3 ] '&&' \
  has "n/super/other: main: not pushed: diverged from origin/main, and merging it conflicts in 1 file(s)"
check "nested: ...so the superproject pinning it is refused" \
  has "n/super: main: not pushed: it pins commits of other that are on no remote (push those first)"
check "nested: ...and its remote is unchanged" [ "$(git --git-dir="$root/n-super.git" rev-parse main)" = "$super_before" ]
unset REPOS_NESTED

# Extra repositories (REPOS_EXTRA, ID -> directory): x/home is a checkout outside
# the root with a submodule, x/dup has the ID of a repository under the root, and
# x/missing is declared but not cloned on this machine. They are listed, fetched,
# pulled and pushed like the others; the owner filter, exclude, the integration
# map and nested all read the declared ID.
xh=$root/elsewhere/home
git init -q --bare "$root/x-home.git"
git clone -q "$root/x-home.git" "$xh" 2>/dev/null
commit "$xh" f "1" "one"
git -C "$xh" push -q -u origin main 2>/dev/null
git -C "$xh" submodule add -q "$root/n-plainsub.git" sub
git -C "$xh" commit -q -m "chore: sub"
git -C "$xh" push -q origin main 2>/dev/null
mkdir -p "$g/x"
git init -q "$g/x/dup"
git init -q "$root/elsewhere/dup"
export REPOS_EXTRA="{\"x/home\":\"$xh/\",\"x/dup\":\"$root/elsewhere/dup\",\"x/missing\":\"$root/elsewhere/missing\"}"
ids() { jq -r '.repos | map(.id) | join(",")' <<<"$json"; }
json=$(REPOS_OWNERS='["x"]' repos --json)
check "extra: listed by its declared ID; one not cloned here is skipped" [ "$(ids)" = "x/dup,x/home" ]
check "extra: its path is where it is (a trailing slash dropped)" is x/home .path "$xh"
check "extra: owner and name come from the ID" is x/home '[.owner, .name] | join(",")' "x,home"
check "extra: it is described like any other" is x/home '[.branch, .upstream, .dirty] | map(tostring) | join(",")' "main,origin/main,0"
check "extra: it replaces a repository of the same ID under the root" is x/dup .path "$root/elsewhere/dup"
check "extra: ...which is not listed twice" [ "$(jq '[.repos[] | select(.id == "x/dup")] | length' <<<"$json")" = 1 ]
json=$(REPOS_OWNERS='["o"]' repos --json)
check "extra: the owner filter reads its ID" not listed x/home
json=$(REPOS_OWNERS='["x"]' REPOS_EXCLUDE='["x/home"]' repos --json)
check "extra: exclude reads its ID" [ "$(ids)" = "x/dup" ]
json=$(REPOS_OWNERS='["x"]' REPOS_INTEGRATION='{"x/home":"trunk"}' repos --json)
check "extra: the integration map reads its ID" is x/home .integration trunk
check "extra: path" [ "$(repos path x/home)" = "$xh" ]
repos path x/missing >/dev/null 2>&1
check "extra: a declared one that is not there is exit 2" [ $? -eq 2 ]
json=$(REPOS_OWNERS='["x"]' REPOS_NESTED='["x/home"]' repos --json)
check "extra: nested: its submodule is x/home/sub, after it" [ "$(ids)" = "x/dup,x/home,x/home/sub" ]
check "extra: nested: parent and path" is x/home/sub '[.parent, .path] | join(",")' "x/home,$xh/sub"
check "extra: nested: path of a submodule" [ "$(REPOS_NESTED='["x/home"]' repos path x/home/sub)" = "$xh/sub" ]
out=$(REPOS_OWNERS='["x"]' REPOS_NESTED='["x/home"]' repos fetch)
check "extra: a bare fetch covers it and its submodule" has "x/home: fetched" '&&' has "x/home/sub: fetched"
out=$(REPOS_OWNERS='["o"]' repos fetch)
check "extra: ...and not when its owner is filtered out" not grep -q "^x/" <<<"$out"
# Another clone pushes; pull takes it, then a local commit is pushed.
git clone -q "$root/x-home.git" "$root/other-xhome" 2>/dev/null
commit "$root/other-xhome" r "1" "remote"
git -C "$root/other-xhome" push -q origin main
out=$(REPOS_OWNERS='["x"]' repos pull x/home)
check "extra: pull" has "x/home: pulled 1"
commit "$xh" l "1" "local"
out=$(REPOS_OWNERS='["x"]' repos push x/home)
check "extra: push" has "x/home: main: pushed 1" '&&' \
  [ "$(git --git-dir="$root/x-home.git" rev-parse main)" = "$(git -C "$xh" rev-parse main)" ]
# The config file carries it too (what package.nix writes).
unset REPOS_EXTRA
printf '{"root":"%s","owners":["x"],"extra":{"x/home":"%s"}}\n' "$g" "$xh" >"$root/extra-config.json"
json=$(REPOS_CONFIG=$root/extra-config.json repos --json)
check "extra: from the config file" [ "$(ids)" = "x/dup,x/home" ] '&&' is x/home .path "$xh"
json=$(REPOS_OWNERS='["x"]' repos --json)
check "extra: unset, the one under the root is listed again" is x/dup .path "$g/x/dup" '&&' not listed x/home

# nestedOwners (REPOS_NESTED_OWNERS): every repository of the named owners counts
# as nested, without naming each. With nothing in `nested`, n/plain's submodule
# (which is not listed when only n/super is nested) is listed along with n/super's;
# another owner's (x/home, an extra, with a submodule) is not.
xtra="{\"x/home\":\"$xh\"}"
json=$(REPOS_EXTRA=$xtra REPOS_OWNERS='["n","x"]' REPOS_NESTED='[]' REPOS_NESTED_OWNERS='["n"]' REPOS_EXCLUDE='["n/super/skipped"]' repos --json)
check "nestedOwners: every repository of the owner brings its submodules" \
  [ "$(ids)" = "n/plain,n/plain/sub,n/super,n/super/other,n/super/paper,x/dup,x/home" ]
check "nestedOwners: another owner's submodule is not listed" not listed x/home/sub
check "nestedOwners: parent" is n/plain/sub .parent n/plain
json=$(REPOS_EXTRA=$xtra REPOS_OWNERS='["n","x"]' REPOS_NESTED='[]' REPOS_NESTED_OWNERS='[]' REPOS_EXCLUDE='["n/super/skipped"]' repos --json)
check "nestedOwners: off, no submodule is listed" [ "$(ids)" = "n/plain,n/super,x/dup,x/home" ]
json=$(REPOS_EXTRA=$xtra REPOS_OWNERS='["n","x"]' REPOS_NESTED='["x/home"]' REPOS_NESTED_OWNERS='["n"]' REPOS_EXCLUDE='["n/super/skipped"]' repos --json)
check "nestedOwners: together with nested, both apply" listed x/home/sub '&&' listed n/plain/sub
json=$(REPOS_OWNERS='["n"]' REPOS_NESTED_OWNERS='["n"]' REPOS_EXCLUDE='["n/super/skipped","n/plain/sub"]' repos --json)
check "nestedOwners: exclude still names a submodule" not listed n/plain/sub '&&' listed n/super/paper
out=$(REPOS_NESTED_OWNERS='["n"]' repos fetch n/plain)
check "nestedOwners: a named fetch covers the submodule" has "n/plain/sub: fetched"
printf '{"root":"%s","owners":["n"],"nestedOwners":["n"]}\n' "$g" >"$root/nested-owners-config.json"
json=$(REPOS_NESTED='[]' REPOS_EXCLUDE='["n/super/skipped"]' REPOS_CONFIG=$root/nested-owners-config.json repos --json)
check "nestedOwners: from the config file" listed n/plain/sub

# Submodules of submodules: d/top holds mid (cloned in place), which holds leaf
# (a plain path) and vendor/lib (a path with a slash), both added by git (their
# .git a file). Each level is a repository of its own, and each repository
# comes after everything under it when pushing.
for p in leaf lib mid top; do git init -q --bare "$root/d-$p.git"; done
for p in leaf lib; do
  git clone -q "$root/d-$p.git" "$root/seed-d-$p" 2>/dev/null
  commit "$root/seed-d-$p" f "1" "one"
  git -C "$root/seed-d-$p" push -q origin main
done
git clone -q "$root/d-mid.git" "$root/seed-d-mid" 2>/dev/null
commit "$root/seed-d-mid" f "1" "one"
git -C "$root/seed-d-mid" submodule add -q "$root/d-leaf.git" leaf
git -C "$root/seed-d-mid" submodule add -q "$root/d-lib.git" vendor/lib
git -C "$root/seed-d-mid" commit -q -m "subs"
git -C "$root/seed-d-mid" push -q origin main
mkdir -p "$g/d"
git clone -q "$root/d-top.git" "$g/d/top" 2>/dev/null
D=$g/d/top
git clone -q "$root/d-mid.git" "$D/mid"
git -C "$D/mid" submodule update --init -q
git -C "$D/mid/leaf" switch -q main
git -C "$D" submodule add -q "$root/d-mid.git" mid
git -C "$D" commit -q -m "chore: mid"
git -C "$D" push -q -u origin main 2>/dev/null
deep() { REPOS_OWNERS='["d"]' REPOS_NESTED='["d/top"]' "$@"; }
json=$(deep repos --json)
check "deep: every level is listed, each after its parent" \
  [ "$(ids)" = "d/top,d/top/mid,d/top/mid/leaf,d/top/mid/vendor/lib" ]
check "deep: parent is the repository holding it" is d/top/mid/leaf .parent d/top/mid '&&' \
  is d/top/mid/vendor/lib .parent d/top/mid '&&' is d/top/mid .parent d/top '&&' is d/top .parent null
check "deep: owner and name" is d/top/mid/vendor/lib '[.owner, .name] | join(",")' "d,top/mid/vendor/lib"
check "deep: path of the deepest" [ "$(repos path d/top/mid/vendor/lib)" = "$D/mid/vendor/lib" ]
json=$(REPOS_OWNERS='["d"]' REPOS_NESTED='["d/top"]' REPOS_EXCLUDE='["d/top/mid"]' repos --json)
check "deep: excluding a submodule leaves out what is under it" [ "$(ids)" = "d/top" ]
json=$(REPOS_OWNERS='["d"]' REPOS_NESTED='[]' repos --json)
check "deep: not nested, none of it" [ "$(ids)" = "d/top" ]
json=$(REPOS_OWNERS='["d"]' REPOS_NESTED='[]' REPOS_NESTED_OWNERS='["d"]' repos --json)
check "deep: nestedOwners reaches every level" [ "$(ids)" = "d/top,d/top/mid,d/top/mid/leaf,d/top/mid/vendor/lib" ]
out=$(deep repos fetch d/top)
check "deep: a named fetch covers every level" has "d/top/mid/leaf: fetched" '&&' \
  has "d/top/mid/vendor/lib: fetched"
# A new leaf commit, pinned by mid, pinned by top: all three go up, leaf first.
commit "$D/mid/leaf" k "1" "leaf: new"
git -C "$D/mid" add leaf
git -C "$D/mid" commit -q -m "chore: pin leaf"
git -C "$D" add mid
git -C "$D" commit -q -m "chore: pin mid"
out=$(deep repos push d/top 2>&1)
code=$?
printf '%s\n' "$out" | sed 's/^/      /'
line() { grep -n "^$1: " <<<"$out" | head -n 1 | cut -d: -f1; }
check "deep: push, exit 0, each level pushed" [ "$code" -eq 0 ] '&&' has "d/top/mid/leaf: main: pushed 1" '&&' \
  has "d/top/mid: main: pushed 1" '&&' has "d/top: main: pushed 1"
check "deep: ...leaf before mid before top" \
  [ "$(line d/top/mid/leaf)" -lt "$(line d/top/mid)" ] '&&' [ "$(line d/top/mid)" -lt "$(line d/top)" ]
# leaf's own push is refused (its remote conflicts): mid pins it, top pins mid, so
# neither may go up, and the remote of top is unchanged.
git -C "$root/seed-d-leaf" pull -q --no-rebase 2>/dev/null
commit "$root/seed-d-leaf" f "remote" "leaf: remote"
git -C "$root/seed-d-leaf" push -q origin main
commit "$D/mid/leaf" f "local" "leaf: local"
git -C "$D/mid" add leaf
git -C "$D/mid" commit -q -m "chore: pin leaf again"
git -C "$D" add mid
git -C "$D" commit -q -m "chore: pin mid again"
top_before=$(git --git-dir="$root/d-top.git" rev-parse main)
mid_before=$(git --git-dir="$root/d-mid.git" rev-parse main)
out=$(deep repos push d/top 2>&1)
code=$?
printf '%s\n' "$out" | sed 's/^/      /'
check "deep: the deepest refusal holds back every level above it" [ "$code" -eq 3 ] '&&' \
  has "d/top/mid/leaf: main: not pushed: diverged from origin/main, and merging it conflicts in 1 file(s)" '&&' \
  has "d/top/mid: main: not pushed: it pins commits of leaf that are on no remote (push those first)" '&&' \
  has "d/top: main: not pushed: it pins commits of mid that are on no remote (push those first)"
check "deep: ...and neither remote changed" [ "$(git --git-dir="$root/d-top.git" rev-parse main)" = "$top_before" ] '&&' \
  [ "$(git --git-dir="$root/d-mid.git" rev-parse main)" = "$mid_before" ]

# Fetch and pull through clones in place, as a group keeps its members: c/top
# holds mid, which holds leaf, every level with a .git directory of its own.
# A new leaf commit, pinned by mid, pinned by top, comes from the other side.
# Left to itself, git's fetch of top would follow the new pins into mid and on
# into leaf, which it cannot reach there ("Could not access submodule"); repos
# visits every level itself, so git must not.
for p in leaf mid top; do git init -q --bare "$root/c-$p.git"; done
C2=$root/other-c
git clone -q "$root/c-top.git" "$C2" 2>/dev/null
git clone -q "$root/c-mid.git" "$C2/mid" 2>/dev/null
git clone -q "$root/c-leaf.git" "$C2/mid/leaf" 2>/dev/null
commit "$C2/mid/leaf" f 1 "leaf: one"
git -C "$C2/mid/leaf" push -q origin main
git -C "$C2/mid" submodule add -q "$root/c-leaf.git" leaf 2>/dev/null
git -C "$C2/mid" commit -q -m "chore: leaf"
git -C "$C2/mid" push -q origin main
git -C "$C2" submodule add -q "$root/c-mid.git" mid 2>/dev/null
git -C "$C2" commit -q -m "chore: mid"
git -C "$C2" push -q origin main
mkdir -p "$g/c"
C=$g/c/top
git clone -q "$root/c-top.git" "$C"
git clone -q "$root/c-mid.git" "$C/mid"
git clone -q "$root/c-leaf.git" "$C/mid/leaf"
bump_c() { # bump_c N: a new leaf commit on the other side, pinned by mid and by top, all pushed
  commit "$C2/mid/leaf" f "$1" "leaf: $1"
  git -C "$C2/mid/leaf" push -q origin main
  git -C "$C2/mid" commit -q -am "chore: pin leaf ($1)"
  git -C "$C2/mid" push -q origin main
  git -C "$C2" commit -q -am "chore: pin mid ($1)"
  git -C "$C2" push -q origin main
}
clones() { REPOS_OWNERS='["c"]' REPOS_NESTED='["c/top"]' "$@"; }
check "clones: each level's .git is a directory" [ -d "$C/.git" ] '&&' [ -d "$C/mid/.git" ] '&&' [ -d "$C/mid/leaf/.git" ]
bump_c 2
out=$(clones repos fetch 2>&1)
code=$?
printf '%s\n' "$out" | sed 's/^/      /'
check "clones: fetch past new pins at every level, exit 0" [ "$code" -eq 0 ] '&&' has "c/top: fetched" '&&' \
  has "c/top/mid: fetched" '&&' has "c/top/mid/leaf: fetched"
bump_c 3
out=$(clones repos pull 2>&1)
code=$?
printf '%s\n' "$out" | sed 's/^/      /'
check "clones: pull past new pins at every level, exit 0" [ "$code" -eq 0 ] '&&' has "c/top: pulled 2" '&&' \
  has "c/top/mid: pulled 2" '&&' has "c/top/mid/leaf: pulled 2"

# Local-only members (`group add --local`): `[local "NAME"] path =` in a group's
# .gitmodules, which no submodule command reads. l/top (no remote) holds solo,
# a local-only member that is a group itself, holding the local-only inner and
# the submodule sub; gone is a local entry not cloned here, and wt one whose
# .git is a file (a linked worktree, never a member). Each is listed after the
# repository whose entry it is, with that one as its parent.
L=$g/l/top
git init -q "$L"
git init -q "$L/solo"
git init -q "$L/solo/inner"
commit "$L/solo/inner" f 1 one
git -C "$L/solo" submodule add -q "$root/n-plainsub.git" sub
printf '[local "inner"]\n\tpath = inner\n' >>"$L/solo/.gitmodules"
commit "$L/solo" f 1 "solo"
git -C "$L/solo" worktree add -q "$L/wt" 2>/dev/null
printf '[local "solo"]\n\tpath = solo\n[local "gone"]\n\tpath = gone\n[local "wt"]\n\tpath = wt\n' >"$L/.gitmodules"
commit "$L" .gitignore "solo" "top"
json=$(REPOS_OWNERS='["l"]' REPOS_NESTED='["l/top"]' repos --json)
check "local: local-only members are listed, at any depth, beside submodules" \
  [ "$(ids)" = "l/top,l/top/solo,l/top/solo/inner,l/top/solo/sub" ]
check "local: parent is the group whose entry it is" is l/top/solo .parent l/top '&&' \
  is l/top/solo/inner .parent l/top/solo '&&' is l/top/solo/sub .parent l/top/solo
json=$(REPOS_OWNERS='["l"]' REPOS_NESTED='[]' repos --json)
check "local: not nested, none of it" [ "$(ids)" = "l/top" ]
json=$(REPOS_OWNERS='["l"]' REPOS_NESTED='["l/top"]' REPOS_EXCLUDE='["l/top/solo"]' repos --json)
check "local: excluding one leaves out what is under it" [ "$(ids)" = "l/top" ]
out=$(REPOS_OWNERS='["l"]' REPOS_NESTED='["l/top"]' repos push l/top 2>&1)
check "local: a push of the group covers them" has "l/top/solo/inner: no remote" '&&' has "l/top/solo: no remote"
check "local: ...each after what is under it" \
  [ "$(grep -n '^l/top/solo/inner:' <<<"$out" | cut -d: -f1)" -lt "$(grep -n '^l/top/solo:' <<<"$out" | cut -d: -f1)" ]

# Pins of members kept like clones (`repos bump`, `repos push --bump`). k/top
# holds mid, which holds leaf, each cloned in place (its .git a directory) and
# kept (`ignore = all`, `update = none`), the `group` layout; mid also holds
# plain, an ordinary submodule, never touched. A pin is read with `git ls-tree`
# and what a commit touched with `diff-tree --ignore-submodules=none`: with
# `ignore = all`, `git show` and plain `diff-tree` hide a pin change.
for p in leaf plain mid top; do
  git init -q --bare "$root/k-$p.git"
  git clone -q "$root/k-$p.git" "$root/seed-k-$p" 2>/dev/null
  commit "$root/seed-k-$p" f "1" "one"
  git -C "$root/seed-k-$p" push -q origin main
done
mkdir -p "$g/k"
K=$g/k/top
git clone -q "$root/k-top.git" "$K"
git clone -q "$root/k-mid.git" "$K/mid"
git clone -q "$root/k-leaf.git" "$K/mid/leaf"
git clone -q "$root/k-plain.git" "$K/mid/plain"
keep() { # keep DIR NAME: mark the submodule NAME of DIR kept like a clone
  git -C "$1" config -f .gitmodules "submodule.$2.ignore" all
  git -C "$1" config -f .gitmodules "submodule.$2.update" none
  git -C "$1" add .gitmodules
}
git -C "$K/mid" submodule add -q "$root/k-leaf.git" leaf
git -C "$K/mid" submodule add -q "$root/k-plain.git" plain
keep "$K/mid" leaf
git -C "$K/mid" commit -q -m "members"
git -C "$K/mid" push -q origin main
git -C "$K" submodule add -q "$root/k-mid.git" mid
keep "$K" mid
git -C "$K" commit -q -m "members"
git -C "$K" push -q origin main
kb() { REPOS_OWNERS='["k"]' REPOS_NESTED='["k/top"]' "$@"; }
pin() { git -C "$1" ls-tree HEAD -- "$2" | awk '{ print $3 }'; } # pin DIR PATH
head_of() { git -C "$1" rev-parse HEAD; }
short_of() { git -C "$1" rev-parse --short HEAD; }
touched() { git -C "$1" diff-tree -r --name-only --no-commit-id --ignore-submodules=none HEAD~1 HEAD | paste -sd,; }
remote_pin() { git --git-dir="$root/k-$1.git" ls-tree main -- "$2" | awk '{ print $3 }'; }
leaf_commit() { # a new leaf commit, pushed unless told not to
  commit "$K/mid/leaf" k "$1" "leaf: $1"
  [ "${2:-}" = unpushed ] || git -C "$K/mid/leaf" push -q origin main
}
leaf_commit a
mid_before=$(head_of "$K/mid")
out=$(kb repos bump k/top/mid 2>&1)
code=$?
printf '%s\n' "$out" | sed 's/^/      /'
check "bump: records a pushed member head, exit 0" [ "$code" -eq 0 ] '&&' \
  has "k/top/mid: recorded leaf at $(short_of "$K/mid/leaf")" '&&' \
  [ "$(pin "$K/mid" leaf)" = "$(head_of "$K/mid/leaf")" ]
check "bump: ...in one commit of that path alone" [ "$(git -C "$K/mid" rev-list --count "$mid_before..HEAD")" = 1 ] '&&' \
  [ "$(touched "$K/mid")" = leaf ] '&&' \
  [ "$(git -C "$K/mid" log -1 --format=%s)" = "chore: bump leaf to $(short_of "$K/mid/leaf")" ]
check "bump: ...and the group is left clean" [ -z "$(git -C "$K/mid" status --porcelain --ignore-submodules=all)" ]
check "bump: no git hint about skipping a submodule" not grep -q "Skipping submodule" <<<"$out"
top_before=$(head_of "$K")
out=$(kb repos bump k/top 2>&1)
code=$?
check "bump: a member head not on a remote is not recorded, exit 0" [ "$code" -eq 0 ] '&&' \
  [ "$out" = "k/top: mid: not recorded: its head is not on a remote yet" ] '&&' [ "$(head_of "$K")" = "$top_before" ]
mid_before=$(head_of "$K/mid")
out=$(kb repos bump k/top/mid 2>&1)
check "bump: a second run records nothing" [ -z "$out" ] '&&' [ "$(head_of "$K/mid")" = "$mid_before" ]
leaf_commit b
out=$(kb repos bump --dry-run k/top/mid 2>&1)
check "bump: --dry-run says what it would record and commits nothing" \
  [ "$out" = "k/top/mid: would record leaf at $(short_of "$K/mid/leaf")" ] '&&' [ "$(head_of "$K/mid")" = "$mid_before" ]
# A member committed but not pushed yet: left, and recorded once pushed.
leaf_commit c unpushed
out=$(kb repos bump k/top/mid 2>&1)
check "bump: an unpushed member head is left" [ "$out" = "k/top/mid: leaf: not recorded: its head is not on a remote yet" ] '&&' \
  [ "$(head_of "$K/mid")" = "$mid_before" ]
git -C "$K/mid/leaf" push -q origin main
# A staged file and a changed file in the group: the bump commit takes the
# member's path only, and both stay as they were.
echo s >"$K/mid/staged"
git -C "$K/mid" add staged
echo changed >"$K/mid/f"
out=$(kb repos bump k/top/mid 2>&1)
check "bump: with other work in the group, only the member is committed" \
  has "k/top/mid: recorded leaf at $(short_of "$K/mid/leaf")" '&&' [ "$(touched "$K/mid")" = leaf ] '&&' \
  [ "$(git -C "$K/mid" diff --cached --name-only)" = staged ] '&&' [ "$(git -C "$K/mid" diff --name-only)" = f ]
git -C "$K/mid" rm -q --cached staged
rm "$K/mid/staged"
git -C "$K/mid" checkout -q -- f
# An ordinary submodule (not kept) is never touched, even when it moved on.
commit "$K/mid/plain" g "1" "plain: new"
git -C "$K/mid/plain" push -q origin main
plain_pin=$(pin "$K/mid" plain)
out=$(kb repos bump k/top/mid 2>&1)
check "bump: a submodule that is not kept is left alone" [ -z "$out" ] '&&' [ "$(pin "$K/mid" plain)" = "$plain_pin" ]
git -C "$K/mid/plain" reset -q --hard "$plain_pin"
# A member head that does not follow the recorded commit is refused.
leaf_pin=$(pin "$K/mid" leaf)
git -C "$K/mid/leaf" reset -q --hard HEAD~1
mid_before=$(head_of "$K/mid")
out=$(kb repos bump k/top/mid 2>&1)
code=$?
check "bump: a head that does not follow the recorded commit is refused (3)" [ "$code" -eq 3 ] '&&' \
  [ "$out" = "k/top/mid: leaf: not recorded: its head does not follow the recorded commit" ] '&&' \
  [ "$(head_of "$K/mid")" = "$mid_before" ] '&&' [ "$(pin "$K/mid" leaf)" = "$leaf_pin" ]
git -C "$K/mid/leaf" reset -q --hard origin/main
# A group in the middle of a merge, or on no branch, and a member on no branch:
# skipped with a line, nothing committed.
leaf_commit d
mid_before=$(head_of "$K/mid")
head_of "$K/mid" >"$K/mid/.git/MERGE_HEAD"
out=$(kb repos bump k/top/mid 2>&1)
code=$?
rm "$K/mid/.git/MERGE_HEAD"
check "bump: a group in the middle of a merge is skipped" [ "$code" -eq 0 ] '&&' \
  [ "$out" = "k/top/mid: not bumped: it is in the middle of a merge" ] '&&' [ "$(head_of "$K/mid")" = "$mid_before" ]
git -C "$K/mid" switch -q --detach
out=$(kb repos bump k/top/mid 2>&1)
git -C "$K/mid" switch -q main
check "bump: a group on no branch is skipped" [ "$out" = "k/top/mid: not bumped: it is not on a branch" ] '&&' \
  [ "$(head_of "$K/mid")" = "$mid_before" ]
git -C "$K/mid/leaf" switch -q --detach
out=$(kb repos bump k/top/mid 2>&1)
git -C "$K/mid/leaf" switch -q main
check "bump: a member on no branch is not recorded" [ "$out" = "k/top/mid: leaf: not recorded: it is not on a branch" ]
# A second machine's clone of the whole tree, made now, for the two-machine
# case at the end.
B=$root/kb/k/top
git clone -q "$root/k-top.git" "$B"
git clone -q "$root/k-mid.git" "$B/mid"
git clone -q "$root/k-leaf.git" "$B/mid/leaf"
git clone -q "$root/k-plain.git" "$B/mid/plain"
# Off without configuration (the package built with no arguments, as this
# check uses it; the dots.repos.bump option is on by default): no bump.
leaf_commit e unpushed
mid_before=$(head_of "$K/mid")
out=$(kb repos push k/top 2>&1)
check "bump: off without configuration, push records nothing" has "k/top/mid/leaf: main: pushed 1" '&&' \
  not grep -q "recorded" <<<"$out"
check "bump: ...and the group stays as it was" [ "$(head_of "$K/mid")" = "$mid_before" ]
leaf_commit f unpushed
out=$(REPOS_BUMP=true kb repos push --no-bump k/top 2>&1)
check "bump: --no-bump overrides REPOS_BUMP" [ "$(head_of "$K/mid")" = "$mid_before" ] '&&' not grep -q "recorded" <<<"$out"
# The whole way, in one push: leaf goes up, mid records it and goes up, top
# records mid and goes up, in that order.
leaf_commit g unpushed
out=$(kb repos push --bump k/top 2>&1)
code=$?
printf '%s\n' "$out" | sed 's/^/      /'
at() { grep -n -x -- "$1" <<<"$out" | head -n 1 | cut -d: -f1; }
l_pushed="k/top/mid/leaf: main: pushed 1"
m_rec="k/top/mid: recorded leaf at $(short_of "$K/mid/leaf")"
t_rec="k/top: recorded mid at $(short_of "$K/mid")"
check "bump: push --bump, exit 0, every level recorded and pushed" [ "$code" -eq 0 ] '&&' \
  has "$l_pushed" '&&' has "$m_rec" '&&' has "k/top/mid: main: pushed 1" '&&' has "$t_rec" '&&' has "k/top: main: pushed 1"
check "bump: ...in order: leaf pushed, mid records, mid pushed, top records, top pushed" \
  [ "$(at "$l_pushed")" -lt "$(at "$m_rec")" ] '&&' [ "$(at "$m_rec")" -lt "$(at "k/top/mid: main: pushed 1")" ] '&&' \
  [ "$(at "k/top/mid: main: pushed 1")" -lt "$(at "$t_rec")" ] '&&' [ "$(at "$t_rec")" -lt "$(at "k/top: main: pushed 1")" ]
check "bump: ...and each remote records the next one's pushed head" \
  [ "$(remote_pin mid leaf)" = "$(git --git-dir="$root/k-leaf.git" rev-parse main)" ] '&&' \
  [ "$(remote_pin top mid)" = "$(git --git-dir="$root/k-mid.git" rev-parse main)" ]
out=$(kb repos push --bump k/top 2>&1)
check "bump: a second push has nothing to do" not grep -q "recorded" <<<"$out" '&&' has "k/top: nothing to push"
# REPOS_BUMP and the config file turn it on as well.
leaf_commit h unpushed
out=$(REPOS_BUMP=true kb repos push k/top/mid 2>&1)
check "bump: REPOS_BUMP=true turns it on" has "k/top/mid: recorded leaf at $(short_of "$K/mid/leaf")"
printf '{"root":"%s","owners":["k"],"nested":["k/top"],"bump":true}\n' "$g" >"$root/bump-config.json"
out=$(REPOS_CONFIG=$root/bump-config.json repos push k/top 2>&1)
check "bump: the config file turns it on" has "k/top: recorded mid at $(short_of "$K/mid")" '&&' has "k/top: main: pushed 1"
# leaf's own push is refused (its remote has a conflicting commit): nothing
# above it records it, and neither remote above it changes.
git -C "$root/seed-k-leaf" pull -q --no-rebase 2>/dev/null
commit "$root/seed-k-leaf" k "remote" "leaf: remote"
git -C "$root/seed-k-leaf" push -q origin main
leaf_commit local unpushed
top_before=$(git --git-dir="$root/k-top.git" rev-parse main)
mid_before=$(git --git-dir="$root/k-mid.git" rev-parse main)
out=$(kb repos push --bump k/top 2>&1)
code=$?
printf '%s\n' "$out" | sed 's/^/      /'
check "bump: a member whose push is refused is not recorded above it" [ "$code" -eq 3 ] '&&' \
  has "k/top/mid/leaf: main: not pushed: diverged from origin/main, and merging it conflicts in 1 file(s)" '&&' \
  has "k/top/mid: leaf: not recorded: its head is not on a remote yet" '&&' has "k/top/mid: nothing to push" '&&' \
  has "k/top: nothing to push"
check "bump: ...and no remote above it changed" [ "$(git --git-dir="$root/k-top.git" rev-parse main)" = "$top_before" ] '&&' \
  [ "$(git --git-dir="$root/k-mid.git" rev-parse main)" = "$mid_before" ]
git -C "$K/mid/leaf" reset -q --hard origin/main
kb repos push --bump k/top >/dev/null 2>&1
# Two machines carrying leaf. B's clone was made earlier and has not pulled mid
# or top since. B pulls leaf, commits on top of it and pushes: its groups'
# records diverge from the remotes', and the merge keeps the newer pin.
git -C "$B/mid/leaf" pull -q --ff-only
commit "$B/mid/leaf" k "from B" "leaf: from B"
out=$(REPOS_ROOT=$root/kb kb repos push --bump k/top 2>&1)
code=$?
printf '%s\n' "$out" | sed 's/^/      /'
check "bump: another machine's push, diverged groups merged, exit 0" [ "$code" -eq 0 ] '&&' \
  has "k/top/mid/leaf: main: pushed 1" '&&' has "k/top/mid: recorded leaf at $(short_of "$B/mid/leaf")" '&&' \
  has "k/top/mid: main: merged origin/main, pushed 2" '&&' has "k/top: main: merged origin/main, pushed 2"
check "bump: ...each remote records the newest pushed head" \
  [ "$(remote_pin mid leaf)" = "$(head_of "$B/mid/leaf")" ] '&&' \
  [ "$(remote_pin top mid)" = "$(git --git-dir="$root/k-mid.git" rev-parse main)" ]

# `where` finds a repository by its origin's last two parts; `--only` takes
# exactly the named repositories (IDs or directories), deepest first.
rk=$(basename "$root")
out=$(kb repos where "$rk/k-leaf")
check "where: the ID and directory of the clone whose origin it is" [ "$out" = "k/top/mid/leaf"$'\t'"$K/mid/leaf" ]
out=$(kb repos where "${rk^^}/K-LEAF")
check "where: in any case (GitHub's names ignore it)" [ "$out" = "k/top/mid/leaf"$'\t'"$K/mid/leaf" ]
kb repos where "$rk/nothing" >/dev/null 2>&1
check "where: none found is exit 2" [ $? -eq 2 ]
out=$(kb repos fetch --only "$K/mid" 2>&1)
check "fetch --only: just the one named, by its directory" [ "$out" = "k/top/mid: fetched" ]
# A fresh tree for it, the one above having diverged on purpose.
O=$root/only/k/top
git clone -q "$root/k-top.git" "$O"
git clone -q "$root/k-mid.git" "$O/mid"
git clone -q "$root/k-leaf.git" "$O/mid/leaf"
ko() { REPOS_ROOT=$root/only REPOS_OWNERS='["k"]' REPOS_NESTED='["k/top"]' "$@"; }
commit "$O/mid/leaf" o "1" "leaf: only"
commit "$O" o "1" "top: only"
commit "$O/mid" o "1" "mid: only"
out=$(ko repos push --bump --only "$O" k/top/mid/leaf 2>&1)
code=$?
check "push --only: the named ones, deepest first, nothing in between" [ "$code" -eq 0 ] '&&' \
  [ "$(grep -c . <<<"$out")" = 3 ] '&&' [ "$(head -n 1 <<<"$out")" = "k/top/mid/leaf: main: pushed 1" ] '&&' \
  has "k/top: mid: not recorded: its head is not on a remote yet" '&&' \
  has "k/top: main: pushed 1" '&&' [ "$(git -C "$O/mid" rev-list --count origin/main..main)" = 1 ]
kb repos push --only >/dev/null 2>&1
check "push --only with nothing named is usage (64)" [ $? -eq 64 ]
kb repos fetch --only "$root/nowhere" >/dev/null 2>&1
check "a directory that is not a repository is exit 2" [ $? -eq 2 ]

# --- a repository git cannot read is not "clean": `dirty` is null and `error` says
# why (a corrupt index; a superproject with a submodule whose gitfile points
# nowhere, where `git status` exits 128 and `git submodule foreach` lists none of
# its submodules). The ones git reads are as they were; the table says `! git
# failed`; branch-switch refuses it, naming the reason.
git config --global protocol.file.allow always
ku() { REPOS_ROOT=$root/unreadable REPOS_OWNERS='["u"]' REPOS_NESTED_OWNERS='["u"]' REPOS_EXCLUDE='[]' REPOS_INTEGRATION='{}' "$@"; }
U=$root/unreadable/u
mkdir -p "$U"
git init -q "$U/ok"
commit "$U/ok" f 1 "ok: one"
git init -q "$U/corrupt"
commit "$U/corrupt" f 1 "corrupt: one"
git -C "$U/corrupt" switch -q -c topic
git -C "$U/corrupt" switch -q main
printf 'not an index at all\n' >"$U/corrupt/.git/index"
git init -q "$root/unreadable-sub"
commit "$root/unreadable-sub" f 1 "sub: one"
git init -q "$U/sup"
commit "$U/sup" f 1 "sup: one"
git -C "$U/sup" submodule add -q "$root/unreadable-sub" artifacts 2>/dev/null
git -C "$U/sup" commit -q -m "sup: a submodule"
json=$(ku repos --json)
check "unreadable: a clean repository has an error of null" is u/ok .dirty 0 '&&' is u/ok .error null
check "unreadable: a corrupt index is dirty null, with git's own first line as the error" is u/corrupt .dirty null '&&' \
  jq -e '.repos[] | select(.id == "u/corrupt") | .error | test("index")' <<<"$json"
check "unreadable: a healthy superproject with its submodule is clean, and lists it" is u/sup .dirty 0 '&&' is u/sup .error null '&&' listed u/sup/artifacts
printf 'gitdir: /gone/before/u/sup/.git/modules/artifacts\n' >"$U/sup/artifacts/.git"
json=$(ku repos --json)
check "unreadable: a submodule whose gitfile points nowhere makes its superproject dirty null (it was 0, clean)" json_ok '&&' is u/sup .dirty null '&&' \
  jq -e '.repos[] | select(.id == "u/sup") | .error | test("artifacts")' <<<"$json" '&&' not listed u/sup/artifacts
out=$(ku repos)
check "unreadable: the table says so, and still says clean of the one git reads" hasre '^u/corrupt +.*! git failed: ' '&&' hasre '^u/sup +.*! git failed: ' '&&' hasre '^u/ok +.* clean'
out=$(ku repos branch-switch u/corrupt topic 2>&1)
code=$?
check "unreadable: branch-switch refuses it, naming the reason (exit 3)" [ "$code" -eq 3 ] '&&' hasre '^u/corrupt: git cannot read it: ' '&&' [ "$(git -C "$U/corrupt" symbolic-ref --short HEAD)" = main ]
json=$(REPOS_GIT_TIMEOUT=0.001 ku repos --json)
check "unreadable: git that does not answer in time is dirty null too, the time said" is u/ok .dirty null '&&' is u/ok .error "git did not answer within 0.001 seconds"
json=$(ku repos --json)
check "unreadable: and with time enough it is clean again" is u/ok .dirty 0 '&&' is u/ok .error null
out=$(ku repos branch-switch u/ok main 2>&1)
check "unreadable: a repository git reads is switched as before" [ "$?" -eq 0 ]

repos nonsense >/dev/null 2>&1
check "unknown command is usage (64)" [ $? -eq 64 ]

echo
if [ "$fails" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$fails check(s) failed"
  exit 1
fi
