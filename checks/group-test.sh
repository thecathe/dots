#!/usr/bin/env bash
# Behaviour of group against real repositories: a group `grp` (members a, b, c,
# and d whose remote does not exist), where a is a group itself (member x). The
# work clone is a plain `git clone`, so no member is checked out and none is
# selected. Run by checks/group.nix (group, git and jq on PATH); run by hand the
# same way.
set -u

root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
export HOME=$root/home GIT_CONFIG_NOSYSTEM=1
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
  fails=$((fails + 1))
}
# check NAME CONDITION...: conditions are joined by an argument '&&' (quoted:
# an unquoted && ends check's own command), and every one must hold.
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
# jqf EXPR: a value of the last status ($json)
jqf() { jq -r "$1" <<<"$json"; }
commit() { # commit DIR FILE CONTENT MESSAGE
  printf '%s\n' "$3" >"$1/$2"
  git -C "$1" add "$2"
  git -C "$1" commit -q -m "$4"
}
# A remote with one commit.
remote() { # remote NAME
  git init -q --bare "$root/r-$1.git"
  git clone -q "$root/r-$1.git" "$root/seed-$1" 2>/dev/null
  commit "$root/seed-$1" f "1" "one"
  git -C "$root/seed-$1" push -q origin main
}
# kept GROUPDIR NAME: record a member the way latex-papers does.
kept() {
  git -C "$1" config -f .gitmodules "submodule.$2.ignore" all
  git -C "$1" config -f .gitmodules "submodule.$2.update" none
}

for n in x b c; do remote "$n"; done
# a is a group of its own: its member x.
git init -q --bare "$root/r-a.git"
git clone -q "$root/r-a.git" "$root/seed-a" 2>/dev/null
commit "$root/seed-a" f "1" "one"
git -C "$root/seed-a" submodule add -q "$root/r-x.git" x
kept "$root/seed-a" x
git -C "$root/seed-a" add -A
git -C "$root/seed-a" commit -q -m "group: x"
git -C "$root/seed-a" push -q origin main
# The group: a and c are kept like ordinary clones, b is not (no update = none),
# d points at a remote that does not exist.
git init -q --bare "$root/r-grp.git"
git clone -q "$root/r-grp.git" "$root/seed-grp" 2>/dev/null
commit "$root/seed-grp" README "a group" "start"
for n in a b c; do git -C "$root/seed-grp" submodule add -q "$root/r-$n.git" "$n"; done
git -C "$root/seed-grp" submodule add -q "$root/r-nothing.git" d 2>/dev/null ||
  {
    # git refuses to add a url it cannot reach: write the entry by hand.
    mkdir -p "$root/seed-grp/d"
    git -C "$root/seed-grp" config -f .gitmodules submodule.d.path d
    git -C "$root/seed-grp" config -f .gitmodules submodule.d.url "$root/r-nothing.git"
    git -C "$root/seed-grp" update-index --add --cacheinfo "160000,$(git -C "$root/seed-x" rev-parse HEAD),d" 2>/dev/null ||
      git -C "$root/seed-grp" update-index --add --cacheinfo "160000,$(git -C "$root/seed-b" rev-parse HEAD),d"
  }
kept "$root/seed-grp" a
kept "$root/seed-grp" c
kept "$root/seed-grp" d
git -C "$root/seed-grp" add -A
git -C "$root/seed-grp" commit -q -m "group: a b c d"
git -C "$root/seed-grp" push -q origin main

fresh() { # fresh NAME: a new work clone of the group, no member checked out
  git clone -q "$root/r-grp.git" "$root/$1" 2>/dev/null
}
fresh w
W=$root/w
cd "$W" || exit 1

# --- status of a fresh clone: nothing selected, nothing here.
json=$(group --json)
check "status: the members, by path" [ "$(jqf '.members | map(.path) | join(",")')" = "a,b,c,d" ]
check "status: none is selected or here" [ "$(jqf '.members | map(select(.selected or .present)) | length')" = 0 ] '&&' \
  [ "$(jqf '.members | map(.state) | unique | join(",")')" = off ]
check "status: kept as an ordinary clone is read from .gitmodules" \
  [ "$(jqf '.members | map(.kept | tostring) | join(",")')" = "true,false,true,true" ]
check "status: the url" [ "$(jqf '.members[0].url')" = "$root/r-a.git" ]
out=$(group)
check "status: the table names the group and its head" [ "$(head -n 1 <<<"$out")" = "$W  (main)" ]
check "status: a member not kept as a clone says so" grep -q "^  b .*not kept as a clone" <<<"$out"
check "status: -C names the group" [ "$(group -C "$W" --json | jq -r '.path')" = "$W" ]

# --- select, sync.
out=$(group select b)
check "select: says what comes next" has "b: selected; group sync clones it"
check "select: git's own key is set" [ "$(git config submodule.b.active)" = true ]
json=$(group --json)
check "select: the state is 'to clone'" [ "$(jqf '.members[] | select(.path == "b") | .state')" = "to clone" ]
out=$(group sync)
code=$?
check "sync: clones it, exit 0" [ "$code" -eq 0 ] '&&' has "b: cloned on main"
check "sync: in place, its .git a directory" [ -d "$W/b/.git" ]
check "sync: on its branch, with its upstream" \
  [ "$(git -C "$W/b" rev-parse --abbrev-ref --symbolic-full-name '@{u}')" = origin/main ]
check "sync: initialised (git's url is recorded)" [ -n "$(git config --get submodule.b.url)" ]
check "sync: only the selected one" [ ! -e "$W/c/.git" ] '&&' [ ! -e "$W/a/.git" ]
out=$(group sync)
check "sync: again, nothing to do, silent, exit 0" [ $? -eq 0 ] '&&' [ -z "$out" ]
json=$(group --json)
check "status: now here, clean, with its upstream" \
  [ "$(jqf '.members[] | select(.path == "b") | [.state, .head, .dirty, .ahead, .behind] | map(tostring) | join(",")')" = "here,main,0,0,0" ]

# --- deselect deletes nothing.
out=$(group deselect b)
check "deselect: says the checkout stays" has "b: not selected; its checkout is still there (nothing is deleted)"
check "deselect: the checkout is untouched" [ -d "$W/b/.git" ] '&&' [ -f "$W/b/f" ]
json=$(group --json)
check "deselect: the state says so" [ "$(jqf '.members[] | select(.path == "b") | .state')" = "here, not selected" ]
check "deselect: an explicit false beats the url init recorded" [ "$(git config submodule.b.url)" != "" ] '&&' \
  [ "$(jqf '.members[] | select(.path == "b") | .selected')" = false ]
out=$(group sync)
check "sync: says a checkout is here but not selected" grep -q "^b: here but not selected" <<<"$out"

# --- a detached member goes back on its branch.
group select b >/dev/null
git -C "$W/b" checkout -q --detach
json=$(group --json)
check "status: detached" [ "$(jqf '.members[] | select(.path == "b") | .detached')" = true ] '&&' \
  grep -q "detached" <<<"$(group)"
out=$(group sync)
check "sync: puts it back on its branch" has "b: was detached, now on main" '&&' \
  [ "$(git -C "$W/b" symbolic-ref --short HEAD)" = main ]

# --- a group inside a group.
group select a/x >/dev/null 2>&1
check "select through a member that is not here is exit 2" [ $? -eq 2 ]
out=$(group select a/x 2>&1)
check "select: ...and says why" grep -q "a is not checked out" <<<"$out"
group select a >/dev/null
group sync >/dev/null
check "sync: clones a group, in place" [ -d "$W/a/.git" ]
json=$(group --json)
check "status: a member that is a group says so, unopened" \
  [ "$(jqf '.members[] | select(.path == "a") | [.group, (.members == null)] | map(tostring) | join(",")')" = "true,true" ]
check "status: ...in the table too" grep -q "a group (-r to open)" <<<"$(group)"
json=$(group --json -r)
check "status -r: its members, off" \
  [ "$(jqf '.members[] | select(.path == "a") | .members | map("\(.path):\(.state)") | join(",")')" = "x:off" ]
check "status -r: indented in the table" grep -q "^    x " <<<"$(group -r)"
out=$(group select a/x)
check "select: reaches a member through its group" has "a/x: selected; group sync clones it" '&&' \
  [ "$(git -C "$W/a" config submodule.x.active)" = true ] '&&' [ -z "$(git config submodule.x.active)" ]
out=$(group sync)
check "sync: without -r leaves a's members alone" [ ! -e "$W/a/x/.git" ]
out=$(group sync -r)
check "sync -r: clones the member of a group" has "a/x: cloned on main" '&&' [ -d "$W/a/x/.git" ]
json=$(group --json -r)
check "status -r: three levels, selected and here" \
  [ "$(jqf '.members[] | select(.path == "a") | .members[0] | [.state, .head] | join(",")')" = "here,main" ]

# --- a member that cannot be cloned, and one in the way.
group select d >/dev/null
out=$(group sync 2>&1)
code=$?
check "sync: a clone that fails is exit 1, named" [ "$code" -eq 1 ] '&&' grep -q "^d: not cloned (see git's message above)" <<<"$out"
check "sync: ...and leaves nothing half cloned" [ ! -e "$W/d/.git" ]
group deselect d >/dev/null
mkdir -p "$W/c"
echo mine >"$W/c/note"
group select c >/dev/null
out=$(group sync 2>&1)
code=$?
check "sync: a directory in the way is refused, exit 1" [ "$code" -eq 1 ] '&&' grep -q "^c: not cloned: .* exists and is not empty" <<<"$out" '&&' \
  [ "$(cat "$W/c/note")" = mine ]

# --- the other ways git counts a member as selected, in fresh clones.
fresh p
(
  cd "$root/p" || exit 1
  git config submodule.active c
  json=$(group --json)
  check "pathspec: submodule.active selects what it matches" \
    [ "$(jqf '.members | map(select(.selected) | .path) | join(",")')" = c ]
  git config submodule.b.active true
  json=$(group --json)
  check "pathspec: a member's own active is read before it" \
    [ "$(jqf '.members | map(select(.selected) | .path) | join(",")')" = "b,c" ]
  git config submodule.c.active false
  json=$(group --json)
  check "pathspec: ...and an explicit false beats a match" \
    [ "$(jqf '.members | map(select(.selected) | .path) | join(",")')" = b ]
  echo "$fails" >"$root/p.fails"
)
fails=$(cat "$root/p.fails")
fresh u
(
  cd "$root/u" || exit 1
  git submodule init -q -- c
  json=$(group --json)
  check "url: a member git initialised counts as selected" \
    [ "$(jqf '.members | map(select(.selected) | .path) | join(",")')" = c ]
  echo "$fails" >"$root/u.fails"
)
fails=$(cat "$root/u.fails")

# --- errors and usage.
cd "$root" || exit 1
git init -q plain
group -C "$root/plain" >/dev/null 2>&1
check "not a group is exit 2" [ $? -eq 2 ]
group -C "$root/nowhere" >/dev/null 2>&1
check "not a repository is exit 2" [ $? -eq 2 ]
out=$(group -C "$W" select nosuch 2>&1)
code=$?
check "an unknown member is exit 2, named" [ "$code" -eq 2 ] '&&' grep -q "no member of $W is called nosuch" <<<"$out"
group nonsense >/dev/null 2>&1
check "an unknown command is usage (64)" [ $? -eq 64 ]
group -C "$W" select >/dev/null 2>&1
check "select with no names is usage (64)" [ $? -eq 64 ]

echo
if [ "$fails" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$fails check(s) failed"
  exit 1
fi
