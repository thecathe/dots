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
# hasre REGEX: whether a line of the last output matches
hasre() { grep -qE -- "$1" <<<"$out"; }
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

# --- a member git cannot read is not "clean": dirty is null and error says why
# (the same as `repos`); nor is it detached.
printf 'not an index at all\n' >"$W/b/.git/index"
json=$(group --json)
check "status: a member with a corrupt index is dirty null, with git's first line as the error" \
  [ "$(jqf '.members[] | select(.path == "b") | .dirty')" = null ] '&&' \
  [ "$(jqf '.members[] | select(.path == "b") | (.error | test("index"))')" = true ] '&&' [ "$(jqf '.members[] | select(.path == "b") | .detached')" = false ]
out=$(group)
check "status: ...and the table says so, not clean" hasre '^  b .*! git failed: ' '&&' not hasre '^  b .* clean'
check "status: ...a member that is not here has error null" [ "$(jqf '.members[] | select(.path == "c") | .error')" = null ]
rm -f "$W/b/.git/index"
git -C "$W/b" reset -q
json=$(group --json)
check "status: its index mended, it is clean again, error null" [ "$(jqf '.members[] | select(.path == "b") | [.dirty, .error] | map(tostring) | join(",")')" = "0,null" ]
cp "$W/b/.git/HEAD" "$root/b-HEAD"
printf 'garbage\n' >"$W/b/.git/HEAD"
json=$(group --json)
check "status: a member git cannot open at all (git then reads the group above) has no head or counts of the group's, is not detached, and says why" \
  [ "$(jqf '.members[] | select(.path == "b") | [.head, .detached, .dirty, .ahead, .behind] | map(tostring) | join(",")')" = "?,false,null,null,null" ] '&&' \
  [ "$(jqf '.members[] | select(.path == "b") | .error | length > 0')" = true ]
out=$(group)
check "status: ...and its table row does not call it detached" hasre '^  b .*! git failed: ' '&&' not hasre '^  b .*detached'
cp "$root/b-HEAD" "$W/b/.git/HEAD"
json=$(group --json)
check "status: HEAD put back, it is as it was" [ "$(jqf '.members[] | select(.path == "b") | [.head, .dirty] | map(tostring) | join(",")')" = "main,0" ]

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

# --- the store: what each host carries, in a repository of its own. A group is
# named there by the owner and name in its origin's url: the last two parts, so
# `<root's name>/r-grp` here, and `<root's name>/r-a` for a.
store=$root/store
git init -q "$store"
git -C "$store" commit -q --allow-empty -m "start"
key=$(basename "$root")/r-grp
akey=$(basename "$root")/r-a
carried() { git config -f "$store/hosts/$1.conf" --get-all "group.$2.carry" 2>/dev/null | paste -sd, -; }
subject() { git -C "$store" log -1 --format=%s; }
export GROUP_STORE=$store GROUP_HOST=alpha

fresh s1
out=$(group -C "$root/s1" select b)
check "store: select writes this host's file" [ "$(carried alpha "$key")" = b ] '&&' has "b: selected; group sync clones it"
check "store: ...and commits it, alone" [ "$(subject)" = "chore(groups): alpha: carry b in $key" ] '&&' [ -z "$(git -C "$store" status --porcelain)" ]
group -C "$root/s1" select a >/dev/null
check "store: a second name is a second line and a second commit" [ "$(carried alpha "$key")" = "b,a" ] '&&' \
  [ "$(git -C "$store" rev-list --count HEAD)" = 3 ]
group -C "$root/s1" deselect b >/dev/null
check "store: deselect takes the name out and commits" [ "$(carried alpha "$key")" = a ] '&&' [ "$(subject)" = "chore(groups): alpha: drop b in $key" ]
group -C "$root/s1" deselect a >/dev/null
check "store: the last name leaves the section with where the group is" [ -z "$(carried alpha "$key")" ] '&&' \
  [ "$(git config -f "$store/hosts/alpha.conf" --get "group.$key.path")" = "$root/s1" ]
group -C "$root/s1" select a >/dev/null
# Something else staged in the store is not swept into the commit.
echo x >"$store/other.txt"
git -C "$store" add other.txt
group -C "$root/s1" select b >/dev/null
check "store: the commit holds this host's file only" [ "$(git -C "$store" show --name-only --format= HEAD)" = hosts/alpha.conf ] '&&' \
  [ "$(git -C "$store" diff --cached --name-only)" = other.txt ]
group -C "$root/s1" deselect b >/dev/null
git -C "$store" rm -q -f other.txt
git -C "$store" commit -q -m "drop the stray file"

# Another host has a file of its own, and writing it leaves the first alone.
fresh s3
alpha_sum=$(md5sum <"$store/hosts/alpha.conf")
GROUP_HOST=beta group -C "$root/s3" select c >/dev/null
check "store: another host writes only its own file" [ "$(carried beta "$key")" = c ] '&&' \
  [ "$(md5sum <"$store/hosts/alpha.conf")" = "$alpha_sum" ] '&&' [ "$(subject)" = "chore(groups): beta: carry c in $key" ]

# A new clone on alpha gets alpha's choice back.
fresh s2
json=$(group -C "$root/s2" --json)
check "store: a new clone is told what the file lists and it has not selected" \
  [ "$(jqf '.store.recorded | join(",")')" = a ] '&&' [ "$(jqf '.store.drift.notSelected | join(",")')" = a ] '&&' \
  [ "$(jqf '.host')" = alpha ] '&&' [ "$(jqf '.storePath')" = "$store" ]
out=$(group -C "$root/s2")
check "store: the table says so" hasre "^store $store, host alpha$" '&&' hasre "^differs from the store: recorded, not selected: a;"
out=$(group -C "$root/s2" sync)
check "store sync: selects what the file says, and clones it" has "a: selected (as the store says)" '&&' has "a: cloned on main" '&&' \
  [ -d "$root/s2/a/.git" ] '&&' [ ! -e "$root/s2/b/.git" ] '&&' [ ! -e "$root/s2/c/.git" ]
json=$(group -C "$root/s2" --json)
check "store sync: afterwards nothing differs" [ "$(jqf '.store.drift | (.notRecorded + .notSelected) | length')" = 0 ]

# The file wins at sync; record adopts git's state instead.
git -C "$root/s2" config submodule.c.active true
json=$(group -C "$root/s2" --json)
check "store: a selection made by hand shows as not recorded" [ "$(jqf '.store.drift.notRecorded | join(",")')" = c ]
out=$(group -C "$root/s2" sync)
check "store sync: the file wins" has "c: not selected (as the store says)" '&&' [ "$(git -C "$root/s2" config submodule.c.active)" = false ]
git -C "$root/s2" config submodule.c.active true
out=$(group -C "$root/s2" record)
check "record: writes what is selected, and commits" has "$key: carries a" '&&' has "$key: carries c" '&&' \
  [ "$(carried alpha "$key" | tr , '\n' | sort | paste -sd, -)" = "a,c" ] '&&' [ "$(subject)" = "chore(groups): alpha: record $key" ]

# What each host carries.
out=$(group -C "$root/s2" hosts)
check "hosts: what each host carries in this group, and where" hasre "^  alpha +$root/s2 +a c\$" '&&' hasre "^  beta +\S+ +c\$"

# A name in the file that is not a member is named.
git config -f "$store/hosts/alpha.conf" --add "group.$key.carry" ghost
out=$(group -C "$root/s2" sync)
check "store sync: a name that is not a member is named" has "$key: the store lists ghost, which is not a member"
git -C "$store" checkout -q -- hosts/alpha.conf

# Through a group inside a group: select records in the inner group's own section,
# and a new clone gets the whole tree back with sync -r.
group -C "$root/s2" select a/x >/dev/null
check "store: a member of an inner group goes under that group" [ "$(carried alpha "$akey")" = x ] '&&' [ "$(carried alpha "$key" | tr , '\n' | sort | paste -sd, -)" = "a,c" ]
fresh s4
out=$(group -C "$root/s4" sync -r)
check "store sync -r: a new clone gets the tree back" has "a: selected (as the store says)" '&&' has "a/x: selected (as the store says)" '&&' \
  [ -d "$root/s4/a/.git" ] '&&' [ -d "$root/s4/a/x/.git" ]
out=$(group -C "$root/s4" record -r)
check "record -r: the groups under it too" has "$akey: carries x" '&&' has "$key: carries a"

# A host with no file is left as git has it.
fresh s5
git -C "$root/s5" config submodule.b.active true
out=$(GROUP_HOST=gamma group -C "$root/s5" sync)
check "store: a host with nothing recorded is left as git has it" has "b: cloned on main" '&&' [ -d "$root/s5/b/.git" ]

# A store that is not a git repository is only written to; none is an error where one is needed.
mkdir -p "$root/plainstore"
fresh s6
out=$(GROUP_STORE=$root/plainstore group -C "$root/s6" select b 2>&1)
check "store: a plain directory is written, with no commit and no error" [ $? -eq 0 ] '&&' [ -f "$root/plainstore/hosts/alpha.conf" ]
unset GROUP_STORE
group -C "$root/s6" record >/dev/null 2>&1
check "record without a store is exit 1" [ $? -eq 1 ]
group -C "$root/s6" hosts >/dev/null 2>&1
check "hosts without a store is exit 1" [ $? -eq 1 ]
out=$(GROUP_STORE=$root/plainstore/empty group -C "$root/s6" hosts)
check "hosts with nothing recorded says so" hasre "no host has recorded anything"
unset GROUP_HOST

# The file's place in the store is a pattern ({host}), as the hosts flake keeps
# it: <host>/groups.conf, next to each machine's own directory.
hstore=$root/hstore
git init -q "$hstore"
mkdir -p "$hstore/common"
commit "$hstore" common/x.nix "{}" "start"
export GROUP_STORE=$hstore GROUP_STORE_FILE='{host}/groups.conf'
fresh h1
GROUP_HOST=alpha group -C "$root/h1" select b >/dev/null
GROUP_HOST=beta group -C "$root/h1" select c >/dev/null
check "store file: written where the pattern says, one per host" \
  [ "$(git config -f "$hstore/alpha/groups.conf" --get-all "group.$key.carry")" = b ] '&&' \
  [ "$(git config -f "$hstore/beta/groups.conf" --get-all "group.$key.carry")" = c ] '&&' [ ! -e "$hstore/hosts" ]
check "store file: each committed alone" [ "$(git -C "$hstore" show --name-only --format= HEAD)" = beta/groups.conf ] '&&' \
  [ -z "$(git -C "$hstore" status --porcelain)" ]
out=$(GROUP_HOST=alpha group -C "$root/h1" hosts)
check "store file: hosts reads the host's name off each path" hasre "^  alpha +\S+ +b\$" '&&' hasre "^  beta +\S+ +c\$" '&&' not hasre "common"
# A store in the middle of something of its own is written, not committed.
git -C "$hstore" switch -q -c side
commit "$hstore" common/x.nix "{ a = 1; }" "side"
git -C "$hstore" switch -q main
commit "$hstore" common/x.nix "{ a = 2; }" "main"
git -C "$hstore" merge -q side >/dev/null 2>&1
n=$(git -C "$hstore" rev-list --count HEAD)
out=$(GROUP_HOST=alpha group -C "$root/h1" deselect b 2>&1)
check "store file: mid-merge, written but not committed, and said" [ $? -eq 0 ] '&&' \
  hasre "it is in the middle of an operation \(MERGE_HEAD\): alpha/groups.conf is written, not committed" '&&' \
  [ "$(git -C "$hstore" rev-list --count HEAD)" = "$n" ] '&&' \
  [ -z "$(git config -f "$hstore/alpha/groups.conf" --get-all "group.$key.carry")" ]
git -C "$hstore" checkout -q -- alpha/groups.conf
git -C "$hstore" merge --abort
git -C "$hstore" checkout -q --detach
out=$(GROUP_HOST=alpha group -C "$root/h1" deselect b 2>&1)
check "store file: on no branch, written but not committed, and said" hasre "it is on no branch: alpha/groups.conf is written, not committed" '&&' \
  [ "$(git -C "$hstore" rev-list --count HEAD)" = "$n" ]
git -C "$hstore" checkout -q -- alpha/groups.conf
git -C "$hstore" switch -q main
unset GROUP_STORE GROUP_STORE_FILE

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
# --- pins: what the group records for each kept member, against the member.
# A fresh clone carrying a (kept, checked out); c and d kept but not here; b not
# kept. A pin is the third field of `git ls-tree`.
fresh p
P=$root/p
group -C "$P" select a >/dev/null
group -C "$P" sync >/dev/null
pinf() { jq -r ".members[] | select(.path == \"$1\") | .pin | $2" <<<"$json"; }
short() { git -C "$1" rev-parse --short "${2:-HEAD}"; }
json=$(group -C "$P" --json)
check "pin: a member at its pin is current" [ "$(pinf a .state)" = current ] '&&' [ "$(pinf a .source)" = clone ] '&&' \
  [ "$(pinf a .recorded)" = "$(git -C "$P" ls-tree HEAD a | awk '{ print $3 }')" ]
check "pin: ...and the table says nothing of it" not grep -q "pin" <<<"$(group -C "$P")"
check "pin: a member not kept has none" [ "$(pinf b .)" = null ]
check "pin: one not here is not looked at without -a" [ "$(pinf c .state)" = null ] '&&' [ "$(pinf c .head)" = null ]
rec_a=$(short "$P" "HEAD:a")
commit "$P/a" g "1" "a: new"
json=$(group -C "$P" --json)
out=$(group -C "$P")
check "pin: a member moved on is stale, not pushed yet" [ "$(pinf a .state)" = stale ] '&&' [ "$(pinf a .pushed)" = false ] '&&' \
  hasre "^  a .*pin out of date \(recorded $rec_a, head $(short "$P/a"), not pushed yet\)"
git -C "$P/a" push -q origin main
out=$(group -C "$P")
check "pin: ...once pushed, says repos push records it" \
  hasre "^  a .*pin out of date \(recorded $rec_a, head $(short "$P/a"); repos push records it\)"
check "pin: the group itself shows no change (kept like a clone)" [ -z "$(git -C "$P" status --porcelain)" ]
git -C "$P/a" reset -q --hard HEAD~2
json=$(group -C "$P" --json)
check "pin: a clone behind its pin says pull it" [ "$(pinf a .state)" = behind ] '&&' \
  grep -q "behind its pin $rec_a (pull it)" <<<"$(group -C "$P")"
commit "$P/a" h "1" "a: sideways"
json=$(group -C "$P" --json)
check "pin: a clone off to the side has diverged" [ "$(pinf a .state)" = diverged ] '&&' \
  grep -q "pin $rec_a and head $(short "$P/a") have diverged" <<<"$(group -C "$P")"
# -a asks the remotes of the members not here.
json=$(group -C "$P" --json -a)
check "pin -a: one not here, at its remote's head, is current" [ "$(pinf c .state)" = current ] '&&' [ "$(pinf c .source)" = remote ]
check "pin -a: an unreachable remote is unknown" [ "$(pinf d .state)" = unknown ] '&&' \
  grep -q "^  d .*pin [0-9a-f]\{7\}: remote not reached" <<<"$(group -C "$P" -a)"
check "pin: ...and without -a, nothing is said of it" not grep -q "remote not reached" <<<"$(group -C "$P")"
commit "$root/seed-c" g "2" "c: new"
git -C "$root/seed-c" push -q origin main
json=$(group -C "$P" --json -a)
check "pin -a: one whose remote moved on is stale" [ "$(pinf c .state)" = stale ] '&&' \
  [ "$(pinf c .head)" = "$(git -C "$root/seed-c" rev-parse HEAD)" ]
out=$(group -C "$P" -a)
check "pin -a: ...in the table" hasre "^  c .*pin out of date \(recorded [0-9a-f]{7}, remote $(short "$root/seed-c")\)"
check "pin -a: works as a bare flag too" grep -q "pin out of date" <<<"$(cd "$P" && group -a)"
# A url relative to the group (`../r-c.git`) is resolved against its origin.
git -C "$P" config -f .gitmodules submodule.c.url ../r-c.git
json=$(group -C "$P" --json -a)
check "pin -a: a relative url is resolved against the group's origin" [ "$(pinf c .state)" = stale ]
git -C "$P" checkout -q -- .gitmodules
# The branch in .gitmodules is the one asked for.
git -C "$root/seed-c" switch -q -c other
commit "$root/seed-c" o "1" "c: other"
git -C "$root/seed-c" push -q origin other
git -C "$P" config -f .gitmodules submodule.c.branch other
json=$(group -C "$P" --json -a)
check "pin -a: the member's branch is the one asked for" [ "$(pinf c .head)" = "$(git -C "$root/seed-c" rev-parse other)" ]
git -C "$P" checkout -q -- .gitmodules
git -C "$P/a" reset -q --hard origin/main
json=$(group -C "$P" --json -r)
check "pin: through -r, a nested member has its pin" [ "$(jq -r '.members[] | select(.path == "a") | .members[0].pin.recorded' <<<"$json")" != null ]

# --- a member whose own submodules are all ordinary ones (beam-bug-crawler and
# its archive/private) is a repository, not a group: -r does not open it, and
# neither status nor record treats its submodules as members carried here.
Q=$root/q
git init -q "$Q"
commit "$Q" README "q" "start"
git clone -q "$root/r-c.git" "$Q/m" 2>/dev/null
git -C "$Q/m" submodule add -q "$root/r-x.git" x 2>/dev/null
git -C "$Q/m" commit -q -m "m: x"
git -C "$Q" submodule add -q "$root/r-c.git" m 2>/dev/null
kept "$Q" m
git -C "$Q" add -A
git -C "$Q" commit -q -m "group: m"
qstore=$root/qstore
git init -q "$qstore"
git -C "$qstore" commit -q --allow-empty -m "start"
qg() { GROUP_STORE=$qstore GROUP_HOST=alpha group "$@" 2>&1; }
json=$(qg -C "$Q" --json -r)
check "plain: a member with ordinary submodules only is no group" \
  [ "$(jq -r '.members[0] | [.path, .group, .members, .store] | map(tostring) | join(",")' <<<"$json")" = "m,false,null,null" ]
out=$(qg -C "$Q" -r)
check "plain: ...the table neither opens it nor says it differs from the store" \
  hasre '^store ' '&&' hasre '^  m ' '&&' not hasre '^  m .*differs from the store|^ +x '
out=$(qg -C "$Q" record -r)
check "plain: ...record -r writes no section for it" not hasre 'r-c: carries x'
check "plain: a member kept like a clone still makes a group" [ "$(jq -r '.members[0].kept' <<<"$json")" = true ] '&&' \
  hasre ': carries m$'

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
