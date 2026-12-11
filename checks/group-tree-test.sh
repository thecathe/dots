#!/usr/bin/env bash
# Behaviour of group's tree verbs against real repositories: new, add (a clone
# moved in with its worktree beside it, a url, a local-only clone, a reference,
# an ordinary submodule kept from now on), remove, drop, move, publish (with a
# stand-in for gh), and push/pull/fetch of a whole group through repos,
# references included. Run by checks/group.nix (group, repos, git and jq on
# PATH); run by hand the same way.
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
has() { grep -qx -- "$1" <<<"$out"; }    # has LINE: the last output ($out) has that line
hasre() { grep -qE -- "$1" <<<"$out"; } # hasre REGEX: a line of it matches
jqf() { jq -r "$1" <<<"$json"; }
commit() { # commit DIR FILE CONTENT MESSAGE
  printf '%s\n' "$3" >"$1/$2"
  git -C "$1" add "$2"
  git -C "$1" commit -q -m "$4"
}
R=$root/remotes
mkdir -p "$R"
remote() { # remote NAME: a bare remote with one commit
  git init -q --bare "$R/$1.git"
  git clone -q "$R/$1.git" "$root/seed-$1" 2>/dev/null
  commit "$root/seed-$1" f "1" "one"
  git -C "$root/seed-$1" push -q origin main
}
subject() { git -C "$1" log -1 --format=%s; }
count() { git -C "$1" rev-list --count HEAD; }
gm() { git -C "$1" config -f .gitmodules --get "$2" 2>/dev/null; }
clean() { [ -z "$(git -C "$1" status --porcelain)" ]; }
touched() { git -C "$1" diff-tree -r --name-only --no-commit-id --ignore-submodules=none HEAD~1 HEAD | paste -sd, -; }
in_index() { git -C "$1" ls-files --stage -- "$2" | grep -q .; }
# A stand-in for gh: `repo create OWNER/NAME --private|--public --source DIR
# --remote origin` makes a bare repository and the remote; `api user` says o.
mkdir -p "$root/bin"
cat >"$root/bin/gh" <<EOF
#!$(command -v bash)
echo "\$*" >>"$root/gh.log"
case \$1/\$2 in
  api/user) echo o ;;
  repo/create)
    name=\${3#*/} src=\$6
    git init -q --bare "$R/\$name.git" && git -C "\$src" remote add origin "$R/\$name.git"
    ;;
  repo/rename)
    # rename NEW -R OWNER/OLD --yes
    [ -d "$R/\${5#*/}.git" ] && [ ! -e "$R/\$3.git" ] && mv "$R/\${5#*/}.git" "$R/\$3.git"
    ;;
  *) exit 1 ;;
esac
EOF
chmod +x "$root/bin/gh"
export GROUP_GH=$root/bin/gh

# The root `repos` reads: <root>/o/<name>; every group of o's followed.
G0=$root/git/o
mkdir -p "$G0"
export REPOS_ROOT=$root/git REPOS_NESTED_OWNERS='["o"]' REPOS_OWNERS='["o"]'
for n in a b c w x; do remote "$n"; done
for n in a b c; do git clone -q "$R/$n.git" "$G0/$n"; done
git -C "$G0/c" worktree add -q -b wb "$G0/c-wb"
git init -q "$G0/loner"
commit "$G0/loner" f "1" "loner: one"

# --- new
out=$(group new "$G0/g")
G=$G0/g
check "new: an empty group, committed" [ $? -eq 0 ] '&&' [ -d "$G/.git" ] '&&' [ -f "$G/.gitmodules" ] '&&' [ -f "$G/README.md" ] '&&' \
  [ "$(subject "$G")" = "feat: start the g group" ] '&&' clean "$G" '&&' [ "$(git -C "$G" symbolic-ref --short HEAD)" = main ]
check "new: says what comes next" hasre "^next: group publish ~?.*/g makes its GitHub repository"
out=$(group new "$G")
check "new: again, a group already, nothing new" has "$G: a group already" '&&' [ "$(count "$G")" = 1 ]
out=$(group new "$G0/a/sub" 2>&1)
check "new: inside a repository that is not a group is refused" [ $? -eq 1 ] '&&' hasre "inside .*/a, which is not a group" '&&' [ ! -e "$G0/a/sub" ]
cd "$G" || exit 1

# --- add, dry run first
out=$(group add -n "$G0/a")
check "add -n: says what it would do" hasre "^would move .*/o/a to .*/o/g/a$" '&&' hasre "^would commit in .*: chore\(group\): add a$"
check "add -n: ...and does nothing" [ -d "$G0/a/.git" ] '&&' [ ! -e "$G/a" ] '&&' [ "$(count "$G")" = 1 ] '&&' clean "$G"

# --- add a clone from elsewhere: moved in, registered, committed, selected
out=$(group add "$G0/a")
check "add: moves the clone in, exit 0" [ $? -eq 0 ] '&&' [ ! -e "$G0/a" ] '&&' [ -d "$G/a/.git" ] '&&' \
  [ "$(git -C "$G/a" symbolic-ref --short HEAD)" = main ]
check "add: registered, kept like a clone, on its branch" [ "$(gm "$G" submodule.a.url)" = "$R/a.git" ] '&&' \
  [ "$(gm "$G" submodule.a.ignore)" = all ] '&&' [ "$(gm "$G" submodule.a.update)" = none ] '&&' [ "$(gm "$G" submodule.a.branch)" = main ]
check "add: one commit of .gitmodules and the member, and nothing left over" [ "$(subject "$G")" = "chore(group): add a" ] '&&' \
  [ "$(touched "$G")" = ".gitmodules,a" ] '&&' clean "$G"
check "add: selected here" [ "$(git -C "$G" config submodule.a.active)" = true ]
out=$(group add "$G/a")
check "add: again, a member already" has "a: a member already, kept like a clone" '&&' [ "$(count "$G")" = 2 ]

# --- a clone with a worktree beside it: both come in, and still find each other
out=$(group add "$G0/c")
check "add: its worktree beside it comes along" [ -d "$G/c/.git" ] '&&' [ -f "$G/c-wb/.git" ] '&&' [ ! -e "$G0/c-wb" ] '&&' \
  [ "$(git -C "$G/c-wb" symbolic-ref --short HEAD)" = wb ] '&&' \
  [ "$(git -C "$G/c" worktree list --porcelain | awk '/^worktree / { print $2 }' | tail -n 1)" = "$G/c-wb" ]
check "add: ...hidden in the group's info/exclude, so the group stays clean" grep -qx "/c-wb/" "$G/.git/info/exclude" '&&' clean "$G"

# --- a url: cloned in
out=$(group add "$R/b.git" b2)
check "add url: cloned in place and registered" [ -d "$G/b2/.git" ] '&&' [ "$(gm "$G" submodule.b2.url)" = "$R/b.git" ] '&&' \
  [ "$(subject "$G")" = "chore(group): add b2" ] '&&' clean "$G"

# --- a clone with no remote: refused without --local, local-only with it
out=$(group add "$G0/loner" 2>&1)
check "add: a clone with no remote is refused, pointing at --local" [ $? -eq 1 ] '&&' hasre "has no remote: --local" '&&' [ -d "$G0/loner" ]
out=$(group add --local "$G0/loner")
check "add --local: moved in, a local-only entry, hidden, committed" [ -d "$G/loner/.git" ] '&&' [ "$(gm "$G" local.loner.path)" = loner ] '&&' \
  grep -qx "/loner/" "$G/.gitignore" '&&' [ "$(subject "$G")" = "chore(group): add loner (local only)" ] '&&' \
  [ "$(touched "$G")" = ".gitignore,.gitmodules" ] '&&' clean "$G" '&&' not in_index "$G" loner
json=$(group --json)
check "status: a local-only member" [ "$(jqf '.members[] | select(.name == "loner") | [.kind, .state, .head, .pin] | map(tostring) | join(",")')" = "local,here, local only,main,null" ]
out=$(group select loner 2>&1)
check "select: a local-only member is refused, said" [ $? -eq 1 ] '&&' hasre "loner is a local-only member"

# --- an ordinary submodule, kept like a clone from now on
git -C "$G" submodule add -q "$R/w.git" plain 2>/dev/null
git -C "$G" commit -q -m "plain"
check "keep: (git's own layout: absorbed)" [ -f "$G/plain/.git" ]
out=$(group add plain)
check "keep: an ordinary submodule is kept like a clone" [ "$(gm "$G" submodule.plain.ignore)" = all ] '&&' [ "$(gm "$G" submodule.plain.update)" = none ] '&&' \
  [ "$(subject "$G")" = "chore(group): keep plain like a clone" ]
check "keep: ...given its own .git, on its branch" [ -d "$G/plain/.git" ] '&&' [ "$(git -C "$G/plain" symbolic-ref --short HEAD)" = main ] '&&' \
  [ -z "$(git -C "$G/plain" config --get core.worktree)" ] '&&' [ "$(git -C "$G/plain" rev-parse --show-toplevel)" = "$G/plain" ]

# --- a reference, in another group
group new "$G0/h" >/dev/null
H=$G0/h
out=$(group -C "$H" add --reference "$G0/b")
check "reference: recorded by url, committed" [ "$(gm "$H" reference.b.url)" = "$R/b.git" ] '&&' \
  [ "$(subject "$H")" = "chore(group): refer to b (remotes/b)" ] '&&' clean "$H"
json=$(group -C "$H" --json)
check "reference: status finds its clone here, through repos where" \
  [ "$(jqf '.members[] | select(.name == "b") | [.kind, .key, .home, .present] | map(tostring) | join(",")')" = "reference,remotes/b,$G0/b,true" ]
out=$(group -C "$H")
check "reference: ...and the table says where" hasre "^  b +reference .*-> remotes/b at ~/|^  b +reference .*-> remotes/b at /"
out=$(group -C "$H" add --reference "$G0/b")
check "reference: again, already" has "$H: b already refers to remotes/b"
out=$(group -C "$H" add --reference someone/thing)
check "reference: OWNER/NAME is on GitHub" [ "$(gm "$H" reference.thing.url)" = "https://github.com/someone/thing" ]
json=$(group -C "$H" --json)
check "reference: one not cloned here says so" [ "$(jqf '.members[] | select(.name == "thing") | [.home, .state] | map(tostring) | join(",")')" = "null,reference, not here" ]
out=$(group -C "$H" select b 2>&1)
check "select: a reference is refused, said" [ $? -eq 1 ] '&&' hasre "b is a reference: select it in the group it lives in"
out=$(group -C "$H" remove thing)
check "remove: a reference" [ -z "$(gm "$H" reference.thing.url)" ] '&&' [ "$(subject "$H")" = "chore(group): stop referring to thing" ]

# --- remove
n=$(count "$G")
out=$(group remove a 2>&1)
check "remove: a member here needs --to or --drop" [ $? -eq 1 ] '&&' hasre "a is checked out here: --to DIR" '&&' [ "$(count "$G")" = "$n" ]
out=$(group remove -n a --to "$G0/a")
check "remove -n: says, does nothing" hasre "^would move .*/g/a to .*/o/a$" '&&' [ -d "$G/a/.git" ] '&&' [ "$(count "$G")" = "$n" ]
out=$(group remove a --to "$G0/a")
check "remove --to: the clone moves out, intact" [ -d "$G0/a/.git" ] '&&' [ ! -e "$G/a" ] '&&' [ "$(git -C "$G0/a" symbolic-ref --short HEAD)" = main ]
check "remove --to: out of .gitmodules and the index, one commit" [ -z "$(gm "$G" submodule.a.url)" ] '&&' not in_index "$G" a '&&' \
  [ "$(subject "$G")" = "chore(group): remove a" ] '&&' [ "$(touched "$G")" = ".gitmodules,a" ] '&&' clean "$G" '&&' \
  [ -z "$(git -C "$G" config --get submodule.a.active)" ]
commit "$G/b2" x "1" "b2: unpushed"
out=$(group remove b2 --drop 2>&1)
check "remove --drop: refused while something is on no remote" [ $? -eq 1 ] '&&' hasre "b2: not deleted: 1 commit\(s\) on no remote branch" '&&' [ -d "$G/b2/.git" ]
git -C "$G/b2" push -q origin main
out=$(group remove b2 --drop)
check "remove --drop: deleted once all of it is on a remote" [ ! -e "$G/b2" ] '&&' [ -z "$(gm "$G" submodule.b2.url)" ] '&&' clean "$G"
out=$(group remove loner --drop 2>&1)
check "remove --drop: a local-only member is never deleted" [ $? -eq 1 ] '&&' hasre "local only: it is on no remote" '&&' [ -d "$G/loner/.git" ]
out=$(group remove c --to "$G0/c")
check "remove --to: its worktree goes back beside it, and the exclude line goes" [ -d "$G0/c/.git" ] '&&' [ -f "$G0/c-wb/.git" ] '&&' \
  [ ! -e "$G/c-wb" ] '&&' [ "$(git -C "$G0/c-wb" symbolic-ref --short HEAD)" = wb ] '&&' not grep -qx "/c-wb/" "$G/.git/info/exclude" '&&' clean "$G"
out=$(group remove nosuch 2>&1)
check "remove: an unknown entry is exit 2" [ $? -eq 2 ]

# --- move: in, between groups, out; a local-only one stays local-only
printf 'the old place: %s\n' "$G0/a" >"$root/notes.txt"
out=$(GROUP_MENTIONS=$root/notes.txt GROUP_REPOS_ROOT=$root/git group move -n "$G0/a" "$G/a")
check "move -n: does nothing" [ -d "$G0/a/.git" ] '&&' [ ! -e "$G/a" ] '&&' hasre "^would move "
out=$(GROUP_MENTIONS=$root/notes.txt GROUP_REPOS_ROOT=$root/git group move "$G0/a" "$G")
check "move: into a group (DEST a directory: under it), a member" [ -d "$G/a/.git" ] '&&' [ "$(gm "$G" submodule.a.url)" = "$R/a.git" ] '&&' \
  [ "$(subject "$G")" = "chore(group): add a" ] '&&' clean "$G"
check "move: says the repos ID and what still names the old place" has "repos ID: o/a -> o/g/a" '&&' hasre "notes.txt:1:the old place: "
gn=$(count "$G")
hn=$(count "$H")
# What prose still names the old place is counted (current-state text apart from history),
# and a `rebuild` alias that names it is said, with the command to type by hand once.
mkdir -p "$root/pr"
printf '# Notes\n\nThe clone is at `%s`.\n\n## Moved (2026-12-01)\n\nIt was at `%s`.\n' "$G/a" "$G/a" >"$root/pr/index.md"
printf -- '- 2026-11-09: it was at %s\n- on 2026-11-10, again %s\n' "$G/a" "$G/a" >"$root/pr/log.md"
printf 'a script, not prose: %s\n' "$G/a" >"$root/pr/run.sh"
cat >"$root/zshrc" <<EOF
alias -- ll='ls $G/a'
alias -- rebuild='(cd $G0/other && build --override-input a $G/a --flag);
printf "Press Enter...";
read -r _
'
alias -- rebuild-pinned='(cd $G0/other && switch);
read -r _
'
EOF
out=$(GROUP_PROSE=$root/pr GROUP_ZSHRC=$root/zshrc GROUP_REPOS_ROOT=$root/git group move -n --color=never "$G/a" "$H/a")
check "move: the pages that still name the old place are counted, current-state text apart from dated history" \
  has "prose  $G/a" '&&' has "  named by 2 pages: 1 line in current-state text, 3 in dated history" '&&' has "    $root/pr/index.md:3" '&&' \
  not hasre 'log.md|run.sh' '&&' hasre '^  → group doctor --prose lists '
check "move: a rebuild alias that names it is said, with the command to type by hand, the new place in it" \
  has "rebuild  $root/zshrc" '&&' has "  the alias rebuild names $G/a" '&&' has "    (cd $G0/other && build --override-input a $H/a --flag)" '&&' \
  not hasre 'alias (rebuild-pinned|ll)' '&&' [ -d "$G/a/.git" ]
out=$(GROUP_PROSE="" GROUP_ZSHRC=$root/nothing GROUP_REPOS_ROOT=$root/git group move -n --color=never "$G/a" "$H/a")
check "move: with no prose configured and no shell file, neither is said" not hasre '^(prose|rebuild)  '
out=$(group move "$G/a" "$H/a")
check "move: between groups, one commit in each" [ -d "$H/a/.git" ] '&&' [ ! -e "$G/a" ] '&&' [ "$(count "$G")" = $((gn + 1)) ] '&&' \
  [ "$(count "$H")" = $((hn + 1)) ] '&&' [ "$(subject "$G")" = "chore(group): remove a" ] '&&' [ "$(subject "$H")" = "chore(group): add a" ] '&&' \
  clean "$G" '&&' clean "$H"
out=$(group move "$G/loner" "$H/loner")
check "move: a local-only member stays local-only" [ "$(gm "$H" local.loner.path)" = loner ] '&&' [ -z "$(gm "$G" local.loner.path)" ] '&&' \
  grep -qx "/loner/" "$H/.gitignore" '&&' [ ! -e "$G/.gitignore" ] '&&' clean "$G" '&&' clean "$H"
out=$(group move "$H/a" "$G0/a")
check "move: out of every group" [ -d "$G0/a/.git" ] '&&' [ -z "$(gm "$H" submodule.a.url)" ] '&&' clean "$H"
out=$(group move "$G0/c-wb" "$G" 2>&1)
check "move: a worktree is refused" [ $? -eq 1 ] '&&' hasre "linked worktree"

# --- new inside a group, then publish: a local-only member becomes a member
out=$(group new "$G/sub")
check "new in a group: a local-only member of it" [ "$(gm "$G" local.sub.path)" = sub ] '&&' clean "$G"
out=$(group publish -n "$G/sub")
check "publish -n: says, does nothing" hasre "^would create the GitHub repository o/sub \(private\)" '&&' [ ! -e "$R/sub.git" ]
out=$(group publish "$G/sub")
check "publish: private by default, the owner from gh, pushed" grep -q "repo create o/sub --private --source $G/sub --remote origin" "$root/gh.log" '&&' \
  [ "$(git --git-dir="$R/sub.git" rev-parse main)" = "$(git -C "$G/sub" rev-parse HEAD)" ] '&&' \
  [ "$(git -C "$G/sub" rev-parse --abbrev-ref '@{u}')" = origin/main ]
check "publish: the local-only member is now a member" [ -z "$(gm "$G" local.sub.path)" ] '&&' [ "$(gm "$G" submodule.sub.url)" = "$R/sub.git" ] '&&' \
  [ "$(subject "$G")" = "chore(group): sub is a member now (it has a remote)" ] '&&' clean "$G"
out=$(group publish "$G/sub" 2>&1)
check "publish: again, a remote already" [ $? -eq 1 ] '&&' hasre "has a remote already"

# --- push, pull, fetch of a whole group, references included
group publish "$G" >/dev/null
group publish "$H" >/dev/null
group -C "$H" add "$R/x.git" hw >/dev/null
git -C "$H" push -q
group add --reference "$H/hw" >/dev/null # g refers to hw, which lives in h
group -C "$H" add --reference "$G" >/dev/null # and h to g
group add --reference "$H" >/dev/null       # and g to h: a loop
git -C "$G" push -q
git -C "$H" push -q
out=$(group push -n)
check "push -n: the group, what is under it, the reference's clone and its group, deepest first" \
  [ "$(grep -c '^  ' <<<"$out")" = 5 ] '&&' hasre "^  .*/g/plain$" '&&' hasre "^  .*/g/sub$" '&&' hasre "^  .*/h/hw$" '&&' \
  hasre "^  .*/o/h$" '&&' [ "$(tail -n 2 <<<"$out" | grep -c '/o/[gh]$')" = 2 ]
commit "$H/hw" y "1" "hw: new"
out=$(REPOS_BUMP=true group push 2>&1)
check "push: the reference's clone is pushed, and its group records it and is pushed" [ $? -eq 0 ] '&&' \
  has "o/h/hw: main: pushed 1" '&&' hasre "^o/h: recorded hw at " '&&' \
  [ "$(git --git-dir="$R/h.git" ls-tree main hw | awk '{ print $3 }')" = "$(git -C "$H/hw" rev-parse HEAD)" ]
out=$(group fetch 2>&1)
check "fetch: every one once" [ "$(grep -c ': fetched$' <<<"$out")" = 5 ]
out=$(group -C "$H" pull 2>&1)
check "pull: from the other group, the loop ends" [ $? -eq 0 ] '&&' hasre "^o/g: " '&&' hasre "^o/h/hw: "

# --- drop
out=$(group drop plain)
check "drop: deselected, the checkout deleted (all of it on a remote)" [ "$(git -C "$G" config submodule.plain.active)" = false ] '&&' \
  [ -d "$G/plain" ] '&&' [ -z "$(ls -A "$G/plain")" ] '&&' clean "$G"
out=$(group drop loner 2>&1)
check "drop: only a member with a remote" [ $? -eq 2 ] '&&' [ -d "$H/loner/.git" ]

# --- new --adopt: a directory that holds clones already becomes a group of them
A=$G0/res
mkdir -p "$A/docs" "$A/sub"
git clone -q "$R/c.git" "$A/r1"
git -C "$A/r1" worktree add -q -b r1wb "$A/r1-wb"
git init -q "$A/mine"
commit "$A/mine" f "1" "mine: one"
echo "notes" >"$A/docs/n.txt"
git clone -q "$R/b.git" "$A/sub/deep"
echo "# my own readme" >"$A/README.md"
out=$(group new "$A" 2>&1)
check "new: a directory that is not empty needs --adopt" [ $? -eq 1 ] '&&' hasre "is not empty: --adopt" '&&' [ ! -e "$A/.git" ]
out=$(group new -n --adopt "$A")
check "new -n --adopt: says what it would add, changes nothing" [ ! -e "$A/.git" ] '&&' hasre "^would add r1 as a member, in place$" '&&' \
  hasre "^would add mine as a local-only member" '&&' hasre "^would hide the worktree /r1-wb/"
out=$(group new --adopt "$A")
check "new --adopt: each clone added in place, by its kind" [ $? -eq 0 ] '&&' [ "$(gm "$A" submodule.r1.url)" = "$R/c.git" ] '&&' \
  [ "$(gm "$A" submodule.r1.ignore)" = all ] '&&' [ "$(gm "$A" local.mine.path)" = mine ] '&&' [ -d "$A/r1/.git" ] '&&' [ -d "$A/mine/.git" ]
check "new --adopt: the author's README is left alone, the worktree hidden and still working" [ "$(cat "$A/README.md")" = "# my own readme" ] '&&' \
  grep -qx "/r1-wb/" "$A/.git/info/exclude" '&&' [ "$(git -C "$A/r1-wb" symbolic-ref --short HEAD)" = r1wb ]
check "new --adopt: what is not a repository is said and left" hasre "^docs/: not a repository: left as it is" '&&' \
  hasre "^sub/: not a repository, but it holds some: group new .*/sub --adopt" '&&' \
  [ "$(git -C "$A" status --porcelain | LC_ALL=C sort | paste -sd, -)" = "?? README.md,?? docs/,?? sub/" ]
out=$(group new --adopt "$A/sub")
check "new --adopt inside a group: a local-only member of it, with its own clones" [ "$(gm "$A" local.sub.path)" = sub ] '&&' \
  [ "$(gm "$A/sub" submodule.deep.url)" = "$R/b.git" ] '&&' [ "$(git -C "$A" status --porcelain | LC_ALL=C sort | paste -sd, -)" = "?? README.md,?? docs/" ]
out=$(group new "$G0/a" 2>&1)
check "new: a repository that is not a group is refused" [ $? -eq 1 ] '&&' hasre "is a repository that is not a group"

# --- a folder made a group over clones its parent holds as members: the author's
# `projects/forester` (2026-12-08). `move` into a folder inside a group records
# the clone in that group at fol/fa; `new --adopt fol` then used to leave each
# clone with two parents, and `publish` stopped at git submodule add AFTER it had
# created the GitHub repository. Now the clones go to the new group, the parent
# lets them go, and publish works.
PR=$G0/proj
group new "$PR" >/dev/null
for n in fa fb fc fd; do
  remote "$n"
  git clone -q "$R/$n.git" "$G0/$n"
done
git -C "$G0/fa" worktree add -q -b fawb "$G0/fa-wb"
mkdir -p "$PR/fol"
group move "$G0/fa" "$PR/fol/fa" >/dev/null
group move "$G0/fb" "$PR/fol/fb" >/dev/null
check "adopt over held: (setup) the parent records both at fol/..., the worktree beside fa" [ "$(gm "$PR" 'submodule.fol/fa.path')" = fol/fa ] '&&' \
  in_index "$PR" fol/fb '&&' [ -f "$PR/fol/fa-wb/.git" ] '&&' grep -qx "/fol/fa-wb/" "$PR/.git/info/exclude"
pn=$(count "$PR")
out=$(group new -n --adopt "$PR/fol")
check "adopt over held -n: says it, does nothing" [ $? -eq 0 ] '&&' hasre "^would add fa as a member, in place, and take it out of .*proj" '&&' \
  [ ! -e "$PR/fol/.git" ] '&&' [ "$(count "$PR")" = "$pn" ] '&&' clean "$PR" '&&' in_index "$PR" fol/fa
out=$(group new --adopt "$PR/fol" 2>&1)
check "adopt over held: exit 0, the folder a group of both, a local-only member of the parent" [ $? -eq 0 ] '&&' \
  [ "$(gm "$PR/fol" submodule.fa.url)" = "$R/fa.git" ] '&&' [ "$(gm "$PR/fol" submodule.fb.url)" = "$R/fb.git" ] '&&' \
  [ "$(gm "$PR" local.fol.path)" = fol ]
check "adopt over held: the parent no longer records them: index, .gitmodules, git's own copy" not in_index "$PR" fol/fa '&&' not in_index "$PR" fol/fb '&&' \
  [ -z "$(gm "$PR" 'submodule.fol/fa.path')" ] '&&' [ -z "$(gm "$PR" 'submodule.fol/fb.path')" ] '&&' \
  [ -z "$(git -C "$PR" config --get 'submodule.fol/fa.active')" ] '&&' [ -z "$(git -C "$PR" ls-files -- fol/)" ]
check "adopt over held: one commit per clone in the parent, of those paths alone, and the parent is clean" \
  [ "$(count "$PR")" = $((pn + 3)) ] '&&' [ "$(subject "$PR")" = "chore(group): fol/fb is in the group fol now" ] '&&' \
  [ "$(touched "$PR")" = ".gitmodules,fol/fb" ] '&&' clean "$PR"
check "adopt over held: the clones and the worktree are untouched, the old exclude line gone" [ -d "$PR/fol/fa/.git" ] '&&' [ -d "$PR/fol/fb/.git" ] '&&' \
  [ "$(git -C "$PR/fol/fa-wb" symbolic-ref --short HEAD)" = fawb ] '&&' not grep -qx "/fol/fa-wb/" "$PR/.git/info/exclude" '&&' \
  grep -qx "/fa-wb/" "$PR/fol/.git/info/exclude" '&&' [ "$(git -C "$PR/fol/fa" rev-parse --show-superproject-working-tree)" = "$PR/fol" ]
out=$(group doctor --only parents --color=never 2>&1)
check "adopt over held: doctor sees no clone with two parents" [ $? -eq 0 ] '&&' has "nothing out of place"
out=$(group publish -n "$PR/fol" 2>&1)
check "adopt over held: publish -n is fine now" [ $? -eq 0 ] '&&' hasre "^would create the GitHub repository o/fol"
out=$(group publish "$PR/fol" 2>&1)
check "adopt over held: publish works, the folder a member of its parent (the original failure)" [ $? -eq 0 ] '&&' \
  [ "$(gm "$PR" submodule.fol.url)" = "$R/fol.git" ] '&&' [ -z "$(gm "$PR" local.fol.path)" ] '&&' \
  [ "$(git -C "$PR" ls-files --stage -- fol | awk '{ print $1 }')" = 160000 ] '&&' clean "$PR" '&&' not hasre "already exists in the index"
# The old route's end state, made by hand: `old` a group holding fc and a
# local-only member of the parent, which still holds fc at old/fc. Publish
# refuses BEFORE it creates anything on GitHub, and says the way, which works.
mkdir -p "$PR/old"
group move "$G0/fc" "$PR/old/fc" >/dev/null
git -C "$PR/old" init -q -b main
git -C "$PR/old" submodule add -q "$R/fc.git" fc 2>/dev/null
git -C "$PR/old" config -f .gitmodules submodule.fc.ignore all
git -C "$PR/old" config -f .gitmodules submodule.fc.update none
git -C "$PR/old" add -A
git -C "$PR/old" commit -q -m start
git -C "$PR" config -f .gitmodules local.old.path old
printf '/old/\n' >>"$PR/.gitignore"
git -C "$PR" add .gitmodules .gitignore
git -C "$PR" commit -q -m "by hand: old is a local-only member"
: >"$root/gh.log"
out=$(group publish -n "$PR/old" 2>&1)
check "publish -n: the parent holds a path below it, refused, the way said" [ $? -eq 1 ] '&&' hasre "records 1 path below old in its index \(old/fc\)" '&&' \
  hasre "group -C .*/proj/old add .*/proj/old/fc"
out=$(group publish "$PR/old" 2>&1)
check "publish: refused before anything is created" [ $? -eq 1 ] '&&' [ ! -s "$root/gh.log" ] '&&' [ ! -e "$R/old.git" ] '&&' \
  [ -z "$(git -C "$PR/old" config --get remote.origin.url)" ] '&&' [ -z "$(gm "$PR" submodule.old.url)" ]
out=$(group doctor --only parents --color=never 2>&1)
check "doctor: a clone two groups record, said, with the command that lets the parent go" [ $? -eq 1 ] '&&' hasre "^parents  /.*/proj/old/fc$" '&&' \
  hasre "/proj holds it as old/fc" '&&' hasre "/proj/old holds it as fc" '&&' hasre "→ group -C .*/proj/old add .*/proj/old/fc"
out=$(group -C "$PR/old" add "$PR/old/fc" 2>&1)
check "add: a clone a group above holds is let go by it, whatever the order" [ $? -eq 0 ] '&&' not in_index "$PR" old/fc '&&' \
  [ -z "$(gm "$PR" 'submodule.old/fc.path')" ] '&&' [ "$(subject "$PR")" = "chore(group): old/fc is in the group old now" ] '&&' clean "$PR" '&&' \
  [ "$(gm "$PR/old" submodule.fc.url)" = "$R/fc.git" ]
n=$(count "$PR")
out=$(group -C "$PR/old" add "$PR/old/fc" 2>&1)
check "add: again, nothing more to do" [ $? -eq 0 ] '&&' has "fc: a member already, kept like a clone" '&&' [ "$(count "$PR")" = "$n" ]
out=$(group publish "$PR/old" 2>&1)
check "publish: then it works" [ $? -eq 0 ] '&&' [ "$(gm "$PR" submodule.old.url)" = "$R/old.git" ] '&&' clean "$PR"
# A parent with something staged is not asked to commit it along.
mkdir -p "$PR/stg"
group move "$G0/fd" "$PR/stg/fd" >/dev/null
echo staged >"$PR/stg-note"
git -C "$PR" add stg-note
pn=$(count "$PR")
out=$(group new --adopt "$PR/stg" 2>&1)
check "adopt over held: a parent with staged changes is refused, before the group is made" [ $? -eq 1 ] '&&' hasre "staged changes" '&&' \
  [ ! -e "$PR/stg/.git" ] '&&' [ "$(count "$PR")" = "$pn" ] '&&' in_index "$PR" stg/fd
git -C "$PR" reset -q -- stg-note
rm -f "$PR/stg-note"
# What the parent holds deeper down is said first: innermost first.
mkdir -p "$PR/deeper/sub"
git clone -q "$R/fa.git" "$G0/fe"
group move "$G0/fe" "$PR/deeper/sub/fe" >/dev/null
out=$(group new --adopt "$PR/deeper" 2>&1)
check "adopt over held: an entry deeper down: innermost first, nothing made" [ $? -eq 1 ] '&&' hasre "holds deeper/sub/fe, below deeper: make deeper/sub a group first" '&&' \
  [ ! -e "$PR/deeper/.git" ]
out=$(group new --adopt "$PR/deeper/sub" 2>&1)
check "adopt over held: ...which takes it over" [ $? -eq 0 ] '&&' [ "$(gm "$PR/deeper/sub" submodule.fe.url)" = "$R/fa.git" ] '&&' not in_index "$PR" deeper/sub/fe '&&' \
  [ "$(gm "$PR" local.deeper/sub.path)" = deeper/sub ]
out=$(group new --adopt "$PR/deeper" 2>&1)
check "adopt over held: ...then the folder above takes that group over, as a local-only member" [ $? -eq 0 ] '&&' [ "$(gm "$PR/deeper" local.sub.path)" = sub ] '&&' \
  [ -z "$(gm "$PR" local.deeper/sub.path)" ] '&&' [ "$(gm "$PR" local.deeper.path)" = deeper ] '&&' clean "$PR"
# A destination in no group is said: a plain move, and repos will not list it.
export GROUP_REPOS_ROOT=$root/git
mkdir -p "$G0/loose"
git clone -q "$R/w.git" "$G0/lw"
out=$(group move "$G0/lw" "$G0/loose/lw")
check "move: into a folder that is no group says so, and the way" [ $? -eq 0 ] '&&' [ -d "$G0/loose/lw/.git" ] '&&' \
  hasre "^note: .*/o/loose/lw is in no group, so this was a plain move" '&&' hasre "repos" '&&' hasre "group new --adopt .*/o/loose"
out=$(group move "$G0/loose/lw" "$G0/lw")
check "move: out to owner/name under the repos root is quiet (repos lists it)" [ $? -eq 0 ] '&&' not hasre "^note: "
unset GROUP_REPOS_ROOT

# --- the slips of a first real use: a folder for a group, a name for a url, a
# destination holding only empty folders, and store keys that are paths
mkdir -p "$G/folder"
out=$(group -C "$G/folder" add plain 2>&1)
check "a folder inside a group is not taken for the group" [ $? -eq 2 ] '&&' hasre "is a folder in the group .*, not a group" '&&' [ ! -e "$G/folder/plain" ]
out=$(group add nosuchthing 2>&1)
check "add: a bare name that is no entry, clone or url is refused, nothing cloned" [ $? -eq 2 ] '&&' \
  hasre "has no entry called nosuchthing, and it is no clone or url" '&&' [ ! -e "$G/nosuchthing" ]
mkdir -p "$G0/hollow/left/over"
git clone -q "$R/a.git" "$G0/a2"
out=$(group move "$G0/a2" "$G0/hollow")
check "move: a destination of empty folders is taken as empty, not moved under" [ -d "$G0/hollow/.git" ] '&&' [ ! -e "$G0/hollow/a2" ] '&&' \
  [ ! -e "$G0/hollow/left" ] '&&' hasre "^remove the empty folders in "
mkdir -p "$G0/full"
echo x >"$G0/full/file"
out=$(group move "$G0/hollow" "$G0/full")
check "move: a destination with a file in it still means under it" [ -d "$G0/full/hollow/.git" ] '&&' [ -f "$G0/full/file" ]
# A store, and a group known by its path (no remote): a move and a publish follow it.
ks=$root/kstore
git init -q "$ks"
git -C "$ks" commit -q --allow-empty -m start
export GROUP_STORE=$ks GROUP_HOST=k
group new "$G0/pk" >/dev/null
git clone -q "$R/b.git" "$G0/pk/m"
group -C "$G0/pk" add "$G0/pk/m" >/dev/null
group new "$G0/pk/inner" >/dev/null
git clone -q "$R/c.git" "$G0/pk/inner/n"
group -C "$G0/pk/inner" add "$G0/pk/inner/n" >/dev/null
sections() { git config -f "$ks/hosts/k.conf" --get-regexp '^group\..*\.carry$' | sed -E 's/^group\.(.*)\.carry (.*)$/\1=\2/' | LC_ALL=C sort | paste -sd' ' -; }
check "store: groups with no remote are keyed by path" [ "$(sections)" = "path:$G0/pk/inner=n path:$G0/pk=m" ]
# Where each group lives, as each section records it (`path`).
paths() { git config -f "$ks/hosts/k.conf" --get-regexp '^group\..*\.path$' | sed -E 's/^group\.(.*)\.path (.*)$/\1=\2/' | LC_ALL=C sort | paste -sd' ' -; }
check "store: each section says where its group is" [ "$(paths)" = "path:$G0/pk/inner=$G0/pk/inner path:$G0/pk=$G0/pk" ]
out=$(group move "$G0/pk" "$G0/pk2")
check "move: the store's path keys follow, the group's and those under it" [ "$(sections)" = "path:$G0/pk2/inner=n path:$G0/pk2=m" ] '&&' \
  [ "$(git -C "$ks" log -1 --skip 1 --format=%s)" = "chore(groups): k: path:$G0/pk is path:$G0/pk2 now" ]
check "move: ...and so does where each is" [ "$(paths)" = "path:$G0/pk2/inner=$G0/pk2/inner path:$G0/pk2=$G0/pk2" ] '&&' \
  [ "$(git -C "$ks" log -1 --format=%s)" = "chore(groups): k: what was at $G0/pk is at $G0/pk2" ] '&&' \
  [ -z "$(git -C "$ks" status --porcelain)" ]
out=$(group publish "$G0/pk2")
check "publish: the store's key becomes owner/name" [ "$(sections)" = "path:$G0/pk2/inner=n remotes/pk2=m" ] '&&' \
  [ "$(GROUP_HOST=k group -C "$G0/pk2" --json | jq -r '.store.drift | (.notRecorded + .notSelected) | length')" = 0 ]
check "publish: ...where it is stays" [ "$(git config -f "$ks/hosts/k.conf" --get group.remotes/pk2.path)" = "$G0/pk2" ]
out=$(group -C "$G0/pk2" hosts)
check "hosts: where the group is on each host" hasre "^  k +$G0/pk2 +m\$"
# A group is published under the prefix (dots.group.publishPrefix); inner is
# a local-only member of pk2 and becomes a member under that name.
out=$(GROUP_PUBLISH_PREFIX=group- group publish "$G0/pk2/inner")
check "publish: a group's repository gets the prefix" [ -d "$R/group-inner.git" ] '&&' [ ! -e "$R/inner.git" ] '&&' \
  [ "$(gm "$G0/pk2" submodule.inner.url)" = "$R/group-inner.git" ] '&&' [ "$(sections)" = "remotes/group-inner=n remotes/pk2=inner remotes/pk2=m" ]
# rename: the GitHub repository, the origin, the url the group records (committed,
# git's copy synced), this host's store section; what still names it, listed.
printf '%s\n' 'see `remotes/group-inner` here' 'path = Documents/git/remotes/group-inner' 'the ID remotes/group-inner/m' \
  'url = https://github.com/remotes/group-inner.git' >"$root/mention.txt"
before=$(count "$G0/pk2")
out=$(GROUP_MENTIONS=$root/mention.txt group rename -n "$G0/pk2/inner" group-in)
check "rename -n: says each step, does nothing" hasre "^would rename the GitHub repository remotes/group-inner to remotes/group-in$" '&&' \
  hasre "^would commit in .*: chore\(group\): inner is remotes/group-in now$" '&&' hasre "^would rename the store's section remotes/group-inner to remotes/group-in$" '&&' \
  [ -d "$R/group-inner.git" ] '&&' [ "$(count "$G0/pk2")" = "$before" ] '&&' [ "$(git -C "$G0/pk2/inner" remote get-url origin)" = "$R/group-inner.git" ]
out=$(GROUP_MENTIONS=$root/mention.txt group -C "$G0/pk2/inner" rename group-in)
check "rename: GitHub, origin, the group's .gitmodules and git's copy" [ $? -eq 0 ] '&&' [ -d "$R/group-in.git" ] '&&' \
  [ "$(git -C "$G0/pk2/inner" remote get-url origin)" = "$R/group-in.git" ] '&&' [ "$(gm "$G0/pk2" submodule.inner.url)" = "$R/group-in.git" ] '&&' \
  [ "$(git -C "$G0/pk2" config submodule.inner.url)" = "$R/group-in.git" ] '&&' [ "$(subject "$G0/pk2")" = "chore(group): inner is remotes/group-in now" ] '&&' clean "$G0/pk2"
check "rename: ...the store follows, and what still names it is listed" [ "$(sections)" = "remotes/group-in=n remotes/pk2=inner remotes/pk2=m" ] '&&' \
  has "these still name remotes/group-inner (update them):" '&&' hasre "^  $root/mention.txt:1:" '&&' \
  hasre "^  $root/mention.txt:4:" '&&' not hasre "mention.txt:2:" '&&' not hasre "mention.txt:3:"
out=$(group -C "$G0/pk2/inner" rename group-in 2>&1)
check "rename: to the name it has is refused" [ $? -eq 1 ] '&&' hasre "called remotes/group-in already"
out=$(group -C "$G0/pk2/inner" rename o/x 2>&1)
check "rename: a name with an owner is usage" [ $? -eq 64 ]
# A publish whose push was refused leaves the repository created and the origin
# set, and nothing else; run again, it pushes, renames the store's section and
# makes the member.
group new "$G0/pk2/late" >/dev/null
git init -q --bare "$R/late.git"
git -C "$G0/pk2/late" remote add origin "$R/late.git"
out=$(group publish "$G0/pk2/late")
check "publish, resumed: pushed, the store's key follows, a member now" [ $? -eq 0 ] '&&' has "$G0/pk2/late: published already" '&&' \
  [ "$(git --git-dir="$R/late.git" rev-parse main)" = "$(git -C "$G0/pk2/late" rev-parse HEAD)" ] '&&' \
  [ "$(git config -f "$ks/hosts/k.conf" --get group.remotes/late.path)" = "$G0/pk2/late" ] '&&' \
  [ -z "$(git config -f "$ks/hosts/k.conf" --get "group.path:$G0/pk2/late.path")" ] '&&' [ "$(gm "$G0/pk2" submodule.late.url)" = "$R/late.git" ]
unset GROUP_STORE GROUP_HOST

# --- publish writes a group's entry in the devlog's registry (GROUP_REGISTRY),
# committed alone there. Refused, before anything is created, while the devlog
# cannot take it.
D=$root/devlog
git init -q "$D"
cat >"$D/registry.toml" <<'EOF'
# The registry.
[defaults]
owners = ["o"]

# --- the author's own repositories ---

[repos."o/existing"]
devlog = false

# --- someone else's repository ---

[repos."x/other"]
push = true
EOF
git -C "$D" add registry.toml
git -C "$D" commit -q -m "registry"
echo untouched >"$D/notes.txt"
echo staged >"$D/staged.txt"
git -C "$D" add staged.txt
export GROUP_REGISTRY=$D/registry.toml
rline() { grep -n -- "$1" "${2:-$D/registry.toml}" | head -n 1 | cut -d: -f1; } # the line of the first match
entry() { sed -n "\\#^\[repos\.\"$1\"\]#,\\#^\]#p" "${2:-$D/registry.toml}"; } # the lines of an entry
entry_has() { entry "$1" "${3:-}" | grep -qF -- "$2"; }                      # entry_has KEY TEXT [FILE]
ghn() { grep -c "^repo create" "$root/gh.log"; } # the repositories gh was asked to create
group new "$G0/rg1" >/dev/null
head0=$(git -C "$D" rev-parse HEAD)
out=$(group publish -n "$G0/rg1")
check "registry: publish -n says what it would add, and writes nothing" hasre '^would add \[repos\."o/rg1"\] to .*/devlog/registry.toml, and commit it there$' '&&' \
  [ "$(git -C "$D" rev-parse HEAD)" = "$head0" ] '&&' not grep -q rg1 "$D/registry.toml" '&&' [ ! -e "$R/rg1.git" ]
chmod 640 "$D/registry.toml"
out=$(group publish "$G0/rg1")
check "registry: publish adds the entry, before the next kind's divider" [ $? -eq 0 ] '&&' hasre '^added \[repos\."remotes/rg1"\] to ' '&&' \
  [ "$(rline '^\[repos\."remotes/rg1"\]')" -gt "$(rline 'o/existing')" ] '&&' \
  [ "$(rline '^\[repos\."remotes/rg1"\]')" -lt "$(rline '^# --- someone else')" ] '&&' [ -n "$(rline '^\[repos\."x/other"\]')" ]
check "registry: ...devlog = false and the standard note" [ "$(entry remotes/rg1 | sed -n 1p)" = '[repos."remotes/rg1"]' ] '&&' [ "$(entry remotes/rg1 | sed -n 2p)" = 'devlog = false' ] '&&' \
  [ "$(entry remotes/rg1 | sed -n 3p)" = 'notes = [' ] '&&' entry_has remotes/rg1 'never `git submodule update` or `git submodule add` by hand' '&&' \
  [ "$(entry remotes/rg1 | tail -n 1)" = ']' ] '&&' [ "$(sed -n "$(($(rline '^\[repos\."remotes/rg1"\]') - 1))p" "$D/registry.toml")" = '# Added by `group publish`; edit freely.' ]
check "registry: ...written in place, the file keeps its mode" [ "$(stat -c %a "$D/registry.toml")" = 640 ]
check "registry: ...committed alone, adding lines only" [ "$(git -C "$D" log -1 --format=%s)" = 'chore(registry): add remotes/rg1 (group publish)' ] '&&' \
  [ "$(git -C "$D" show --name-only --format= HEAD)" = registry.toml ] '&&' [ "$(git -C "$D" diff --numstat HEAD~1 HEAD | cut -f2)" = 0 ] '&&' \
  [ "$(git -C "$D" status --porcelain | paste -sd, -)" = "A  staged.txt,?? notes.txt" ]
# An entry that exists (in another case) is not added again.
git -C "$D" commit -q -m "staged" -- staged.txt
printf '\n[repos."Remotes/RG2"]\ndevlog = false\n' >>"$D/registry.toml"
git -C "$D" commit -q -am "an entry in another case"
group new "$G0/rg2" >/dev/null
head1=$(git -C "$D" rev-parse HEAD)
out=$(group publish "$G0/rg2")
check "registry: an entry there already, in any case, is not added again" [ $? -eq 0 ] '&&' hasre 'registry.toml: has an entry for remotes/rg2 already$' '&&' \
  [ "$(git -C "$D" rev-parse HEAD)" = "$head1" ] '&&' [ "$(grep -ci '^\[repos\."remotes/rg2"\]' "$D/registry.toml")" = 1 ]
# A devlog that cannot take the commit refuses before the GitHub repository is made.
group new "$G0/rg3" >/dev/null
git -C "$D" checkout -q --detach
n=$(ghn)
out=$(group publish "$G0/rg3" 2>&1)
check "registry: a devlog on no branch refuses, nothing created, --no-registry named" [ $? -eq 1 ] '&&' hasre 'devlog: it is on no branch, so an entry cannot be committed there' '&&' \
  hasre "--no-registry" '&&' [ "$(ghn)" = "$n" ] '&&' [ ! -e "$R/rg3.git" ] '&&' [ -z "$(git -C "$G0/rg3" config --get remote.origin.url)" ]
out=$(group publish -n "$G0/rg3" 2>&1)
check "registry: publish -n refuses the same" [ $? -eq 1 ] '&&' hasre 'it is on no branch' '&&' [ "$(ghn)" = "$n" ]
git -C "$D" switch -q main
echo '# an edit' >>"$D/registry.toml"
out=$(group publish "$G0/rg3" 2>&1)
check "registry: changes in registry.toml not committed refuse too" [ $? -eq 1 ] '&&' hasre 'registry.toml has changes that are not committed' '&&' [ "$(ghn)" = "$n" ] '&&' [ ! -e "$R/rg3.git" ]
git -C "$D" commit -q -am "the edit"
out=$(group publish "$G0/rg3")
check "registry: once the devlog can take it, it works" [ $? -eq 0 ] '&&' [ -d "$R/rg3.git" ] '&&' [ -n "$(entry remotes/rg3)" ] '&&' [ "$(git -C "$D" status --porcelain registry.toml)" = "" ]
# --no-registry, a repository that is no group, and no registry named.
group new "$G0/rg4" >/dev/null
head2=$(git -C "$D" rev-parse HEAD)
out=$(group publish --no-registry "$G0/rg4")
check "registry: --no-registry leaves the entry out" [ $? -eq 0 ] '&&' [ -d "$R/rg4.git" ] '&&' [ -z "$(entry remotes/rg4)" ] '&&' [ "$(git -C "$D" rev-parse HEAD)" = "$head2" ] '&&' not hasre registry
git init -q "$G0/plain"
commit "$G0/plain" f 1 "plain: one"
out=$(group publish "$G0/plain")
check "registry: a repository that is no group gets no entry" [ $? -eq 0 ] '&&' [ -d "$R/plain.git" ] '&&' [ -z "$(entry remotes/plain)" ] '&&' [ "$(git -C "$D" rev-parse HEAD)" = "$head2" ] '&&' not hasre registry
group new "$G0/rg5" >/dev/null
out=$(GROUP_REGISTRY= group publish "$G0/rg5")
check "registry: none named, nothing said, nothing written" [ $? -eq 0 ] '&&' [ -d "$R/rg5.git" ] '&&' not hasre registry '&&' [ "$(git -C "$D" rev-parse HEAD)" = "$head2" ]
# A run again after an interruption (the repository is there, origin set) gets its entry too.
group new "$G0/rg6" >/dev/null
git init -q --bare "$R/rg6.git"
git -C "$G0/rg6" remote add origin "$R/rg6.git"
out=$(group publish "$G0/rg6")
check "registry: a publish run again after an interruption adds it" [ $? -eq 0 ] '&&' has "$G0/rg6: published already" '&&' [ -n "$(entry remotes/rg6)" ] '&&' \
  [ "$(git -C "$D" log -1 --format=%s)" = 'chore(registry): add remotes/rg6 (group publish)' ]
group new "$G0/rg9" >/dev/null
git init -q --bare "$R/rg9.git"
git -C "$G0/rg9" remote add origin "$R/rg9.git"
git -C "$D" checkout -q --detach
out=$(group publish "$G0/rg9" 2>&1)
check "registry: ...and is refused, nothing pushed, while the devlog cannot take it" [ $? -eq 1 ] '&&' hasre 'it is on no branch, so an entry cannot be committed there' '&&' \
  not git --git-dir="$R/rg9.git" rev-parse -q --verify main
git -C "$D" switch -q main
# A name that is no owner/name is not written.
group new "$G0/rg10" >/dev/null
head3=$(git -C "$D" rev-parse HEAD)
out=$(group publish --name "x y" "$G0/rg10" 2>&1)
check "registry: a name that is no owner/name is not written, said" [ $? -eq 1 ] '&&' hasre 'no entry added, remotes/x y is not an owner/name' '&&' [ "$(git -C "$D" rev-parse HEAD)" = "$head3" ]
# No divider in the registry: the entry goes at the end, after a blank line. A
# registry in no repository refuses.
D2=$root/devlog2
git init -q "$D2"
printf '%s\n' '[defaults]' 'owners = ["o"]' >"$D2/registry.toml"
git -C "$D2" add registry.toml
git -C "$D2" commit -q -m registry
group new "$G0/rg7" >/dev/null
out=$(GROUP_REGISTRY=$D2/registry.toml group publish "$G0/rg7")
check "registry: with no divider the entry goes at the end, after a blank line" [ $? -eq 0 ] '&&' [ "$(sed -n 3p "$D2/registry.toml")" = "" ] '&&' \
  [ "$(entry remotes/rg7 "$D2/registry.toml" | sed -n 1p)" = '[repos."remotes/rg7"]' ] '&&' [ "$(sed -n 4p "$D2/registry.toml")" = '# Added by `group publish`; edit freely.' ] '&&' \
  [ "$(tail -n 1 "$D2/registry.toml")" = ']' ] '&&' [ -z "$(git -C "$D2" status --porcelain)" ]
mkdir -p "$root/nogit"
printf '%s\n' '[defaults]' >"$root/nogit/registry.toml"
group new "$G0/rg8" >/dev/null
n=$(ghn)
out=$(GROUP_REGISTRY=$root/nogit/registry.toml group publish "$G0/rg8" 2>&1)
check "registry: a registry in no repository refuses, nothing created" [ $? -eq 1 ] '&&' hasre 'is in no git repository' '&&' [ "$(ghn)" = "$n" ] '&&' [ ! -e "$R/rg8.git" ]
unset GROUP_REGISTRY

# --- a group that cannot take a commit is not changed
git -C "$H" checkout -q --detach
n=$(count "$H")
out=$(group -C "$H" add --reference someone/else 2>&1)
check "a group on no branch is not changed" [ $? -eq 1 ] '&&' hasre "not changed: it is on no branch" '&&' [ "$(count "$H")" = "$n" ] '&&' \
  [ -z "$(gm "$H" reference.else.url)" ]
git -C "$H" switch -q main

echo
if [ "$fails" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$fails check(s) failed"
  exit 1
fi
