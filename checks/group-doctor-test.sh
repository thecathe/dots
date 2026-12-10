#!/usr/bin/env bash
# Behaviour of `group doctor` against real repositories under a throwaway
# $HOME: another host's layout in the store (a group at another place here, one
# not cloned, a local-only one, one under a missing one, a member the other host
# carries), this host's own stale record, a member moved by hand, Claude Code
# folders (gone, and renamed already), the mentions files (a gone repository in
# each spelling of the home directory, a file a repository no longer has, a VS
# Code folder, a manifest key, a repos ID) and the registry. Run by
# checks/group.nix (group, repos, git and jq on PATH); run by hand the same way.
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
  [ -z "${out:-}" ] || sed 's/^/        | /' <<<"$out"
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
has() { grep -qxF -- "$1" <<<"$out"; }        # has LINE: exactly that line in the last output
hasre() { grep -qE -- "$1" <<<"$out"; }       # hasre REGEX: a line of it matches
kinds() { jq -r '[.findings[].kind] | join(",")' <<<"$json"; }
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
for n in grp m other; do remote "$n"; done
# grp is a group: its member m, kept like a clone.
git -C "$root/seed-grp" submodule add -q "$R/m.git" m 2>/dev/null
git -C "$root/seed-grp" config -f .gitmodules submodule.m.ignore all
git -C "$root/seed-grp" config -f .gitmodules submodule.m.update none
git -C "$root/seed-grp" add -A
git -C "$root/seed-grp" commit -q -m "group: m"
git -C "$root/seed-grp" push -q origin main

# This host is lap; the store holds lap's file and desk's.
G=$HOME/git/o
mkdir -p "$G"
store=$root/store
git init -q "$store"
git -C "$store" commit -q --allow-empty -m start
export REPOS_ROOT=$HOME/git REPOS_OWNERS='["o"]' REPOS_NESTED_OWNERS='["o"]'
export GROUP_STORE=$store GROUP_STORE_FILE='{host}/groups.conf' GROUP_HOST=lap
export GROUP_REPOS_ROOT=$HOME/git GROUP_REPOS=repos
export GROUP_CLAUDE_DIR=$root/claude GROUP_MENTIONS="" GROUP_REGISTRY=""
mkdir -p "$store/desk"
cat >"$store/desk/groups.conf" <<'EOF'
[group "remotes/grp"]
	path = git/o/grp
	carry = m
[group "path:git/o/loc"]
	path = git/o/loc
[group "remotes/gone"]
	path = git/o/gone
[group "remotes/inner"]
	path = git/o/gone/inner
EOF

# --- nothing here yet but an empty tree: what desk has is all missing.
json=$(group doctor --json --only layout)
code=$?
check "layout: findings are exit 1, in JSON with this host's name" [ "$code" -eq 1 ] '&&' [ "$(jq -r .host <<<"$json")" = lap ]
out=$(jq -r '.findings[] | "\(.place)|\(.what)|\(.hint)"' <<<"$json")
check "layout: a group another host has, not cloned here" \
  has "~/git/o/grp|desk has remotes/grp here; it is not cloned on this host|git clone (its url) ~/git/o/grp && group -C ~/git/o/grp sync -r"
check "layout: a local-only group there cannot come here" \
  has "~/git/o/loc|desk has a local-only group here (no remote), which cannot come here|group publish ~/git/o/loc, on desk"
check "layout: a group under a missing one is not said again" hasre '^~/git/o/gone\|' '&&' not hasre '^~/git/o/gone/inner'

# --- grp cloned at another place: move it there.
git clone -q "$R/grp.git" "$G/old-grp"
json=$(group doctor --json --only layout)
out=$(jq -r '.findings[] | "\(.place)|\(.what)|\(.hint)"' <<<"$json")
check "layout: the group is here at another place, moved there" \
  has "~/git/o/grp|desk has remotes/grp here; this host has it at ~/git/o/old-grp|group move ~/git/o/old-grp ~/git/o/grp"
mv "$G/old-grp" "$G/grp"

# --- grp at the right place, m not carried here: desk carries it.
json=$(group doctor --json --only layout)
out=$(jq -r '.findings[] | "\(.kind)|\(.place)|\(.what)"' <<<"$json")
check "carry: the other host carries a member this one does not" has "carry|~/git/o/grp|desk carries m in remotes/grp, this host does not" '&&' \
  not hasre '^layout\|~/git/o/grp\|'

# --- the same repository, its name spelt in another case (GitHub ignores case):
# the same group, and the spelling is said, with the url that matches.
git -C "$G/grp" remote set-url origin "$R/GRP.git"
json=$(group doctor --json --only layout)
out=$(jq -r '.findings[] | "\(.kind)|\(.place)|\(.what)|\(.hint)"' <<<"$json")
check "layout: another case is the same repository, and the spelling is said" \
  has "layout|~/git/o/grp|its origin spells remotes/GRP, and desk's store remotes/grp|git -C ~/git/o/grp remote set-url origin $R/grp.git" '&&' \
  has "carry|~/git/o/grp|desk carries m in remotes/grp, this host does not|group -C ~/git/o/grp select m && group -C ~/git/o/grp sync"
mv "$G/grp" "$G/grp-elsewhere"
out=$(group doctor --only layout)
check "layout: ...and a clone at another place is found in any case" has "  → group move ~/git/o/grp-elsewhere ~/git/o/grp"
mv "$G/grp-elsewhere" "$G/grp"
git -C "$G/grp" remote set-url origin "$R/grp.git"

# --- member: m selected here, cloned by hand at another place.
git -C "$G/grp" config submodule.m.active true
git clone -q "$R/m.git" "$G/m-by-hand"
out=$(group doctor --only members)
check "member: not at its path, its clone elsewhere, with the move" \
  has "member  ~/git/o/grp/m" '&&' has "  not here, but remotes/m is cloned at ~/git/o/m-by-hand" '&&' has "  → group move ~/git/o/m-by-hand ~/git/o/grp/m"
# The move doctor names: onto the member's own path (the empty folder git
# leaves), the clone takes its place and is selected; the group is not changed.
git -C "$G/grp" config --unset submodule.m.active
before=$(git -C "$G/grp" rev-parse HEAD)
out=$(group move -n "$G/m-by-hand" "$G/grp/m")
check "move onto a member's path -n: says it, does nothing" hasre "^would select m in ~/git/o/grp \(it is here now\)$" '&&' [ -d "$G/m-by-hand/.git" ]
out=$(group move "$G/m-by-hand" "$G/grp/m" 2>&1)
check "move onto a member's path: the clone is the member, selected, no commit" [ $? -eq 0 ] '&&' [ -d "$G/grp/m/.git" ] '&&' \
  [ ! -e "$G/m-by-hand" ] '&&' [ "$(git -C "$G/grp" config submodule.m.active)" = true ] '&&' \
  [ "$(git -C "$G/grp" rev-parse HEAD)" = "$before" ] '&&' [ -z "$(git -C "$G/grp" status --porcelain)" ]
out=$(group doctor --only members)
check "member: at its path, nothing" [ $? -eq 0 ] '&&' has "nothing out of place"
# Another repository onto that path is refused (the entry is taken).
mv "$G/grp/m" "$G/m-back"
mkdir "$G/grp/m"
git clone -q "$R/other.git" "$G/not-m"
out=$(group move "$G/not-m" "$G/grp/m" 2>&1)
check "move onto a member's path: another repository is refused" [ $? -eq 1 ] '&&' hasre "already has an entry" '&&' [ -d "$G/not-m/.git" ]
rm -rf "$G/not-m"
rmdir "$G/grp/m"
mv "$G/m-back" "$G/grp/m"
git -C "$G/grp/m" remote set-url origin "$R/other.git"
out=$(group doctor --only members)
check "member: its path holds another repository" has "member  ~/git/o/grp/m" '&&' has "  the group records remotes/m here, and remotes/other is here"
git -C "$G/grp/m" remote set-url origin "$R/m.git"

# --- parents: a clone two groups record. `outer` holds x at sub/x and sub as a
# local-only member; sub, made a group over it, holds x as well (what
# `new --adopt sub` used to leave behind). `add` in sub makes outer let it go.
git init -q -b main "$G/outer"
git -C "$G/outer" submodule add -q "$R/other.git" sub/x 2>/dev/null
git -C "$G/outer" config -f .gitmodules submodule.sub/x.ignore all
git -C "$G/outer" config -f .gitmodules submodule.sub/x.update none
git -C "$G/outer" config -f .gitmodules local.sub.path sub
printf '/sub/\n' >"$G/outer/.gitignore"
git -C "$G/outer" add -A
git -C "$G/outer" commit -q -m outer
git init -q -b main "$G/outer/sub"
git -C "$G/outer/sub" submodule add -q "$R/other.git" x 2>/dev/null
git -C "$G/outer/sub" config -f .gitmodules submodule.x.ignore all
git -C "$G/outer/sub" config -f .gitmodules submodule.x.update none
git -C "$G/outer/sub" add -A
git -C "$G/outer/sub" commit -q -m sub
json=$(group doctor --json --only parents)
out=$(jq -r '.findings[] | "\(.kind)|\(.place)|\(.what)|\(.hint)"' <<<"$json")
check "parents: a clone two groups record, both said, the inner one's add as the way" [ "$(kinds)" = parents ] '&&' \
  has "parents|~/git/o/outer/sub/x|~/git/o/outer holds it as sub/x; ~/git/o/outer/sub holds it as x|group -C ~/git/o/outer/sub add ~/git/o/outer/sub/x"
group -C "$G/outer/sub" add "$G/outer/sub/x" >/dev/null
out=$(group doctor --only parents)
check "parents: after that add, nothing, and outer's index no longer holds x" [ $? -eq 0 ] '&&' has "nothing out of place" '&&' \
  [ -z "$(git -C "$G/outer" ls-files -- sub/)" ] '&&' [ -z "$(git -C "$G/outer" status --porcelain)" ]
rm -rf "$G/outer"

# --- this host's own record names a place the group has left.
group -C "$G/grp" record >/dev/null
check "store: record writes this host's places" [ "$(git config -f "$store/lap/groups.conf" --get group.remotes/grp.path)" = git/o/grp ]
mv "$G/grp" "$G/grp-moved"
json=$(group doctor --json --only layout)
out=$(jq -r '.findings[] | "\(.place)|\(.what)|\(.hint)"' <<<"$json")
check "layout: this host's store names a place where the group no longer is" \
  has "~/git/o/grp|this host's store says remotes/grp is here; it is at ~/git/o/grp-moved|group -C ~/git/o/grp-moved record"
mv "$G/grp-moved" "$G/grp"

# --- one place, two names: desk's store names the group remotes/grp, this clone's origin
# says remotes/old-grp (the section of this host's own file is that too). Without a
# rename in the store's history only the two names are said; with it, which is newer,
# and for this host's side the command that follows; from the other side, who has to.
own=$store/lap/groups.conf
git config -f "$own" --rename-section group.remotes/grp group.remotes/old-grp
git config -f "$own" group.remotes/elsewhere.path git/o/elsewhere
git config -f "$own" --add group.remotes/elsewhere.carry x
git -C "$G/grp" remote set-url origin "$R/old-grp.git"
layouts() { jq -r '.findings[] | select(.kind == "layout" and .place == "~/git/o/grp") | "\(.what)|\(.hint)"' <<<"$json"; }
json=$(group doctor --json --only layout)
out=$(layouts)
check "renamed: two names for one place and no rename in the store's history: the two names, no command" \
  has "desk has remotes/grp here; this host has remotes/old-grp|null"
git -C "$store" commit -q --allow-empty -m "chore(groups): desk: remotes/old-grp is remotes/grp now"
json=$(group doctor --json --only layout)
out=$(layouts)
check "renamed: the store's history says it was renamed there: the direction, and the command that follows" \
  has "desk has remotes/grp here; this host has remotes/old-grp, which was renamed to remotes/grp (the store's history says so)|git -C ~/git/o/grp remote set-url origin $R/grp.git && group -C ~/git/o/grp record"
git -C "$G/grp" remote set-url origin "$R/grp.git"
out=$(group -C "$G/grp" record)
check "renamed: record, after the new origin, replaces the section the group had under its old name" \
  has "remotes/grp: replaces the section remotes/old-grp (the same place)" '&&' \
  [ "$(git config -f "$own" --get group.remotes/grp.path)" = git/o/grp ] '&&' \
  [ -z "$(git config -f "$own" --get-regexp '^group[.]remotes/old-grp[.]')" ] '&&' \
  [ "$(git config -f "$own" --get group.remotes/elsewhere.path)" = git/o/elsewhere ]
git config -f "$own" --remove-section group.remotes/elsewhere
json=$(group doctor --json --only layout)
out=$(layouts)
check "renamed: followed, nothing is said of that place any more" [ -z "$out" ]
git config -f "$store/desk/groups.conf" --rename-section group.remotes/grp group.remotes/old-grp
json=$(group doctor --json --only layout)
out=$(layouts)
check "renamed: the other way round, the other host has not followed the rename yet, and it is told so" \
  has "desk has remotes/old-grp here, which is the name this was renamed from; desk has not followed the rename to remotes/grp yet|group doctor, on desk"
git config -f "$store/desk/groups.conf" --rename-section group.remotes/old-grp group.other/grp
git -C "$store" commit -q --allow-empty -m "chore(groups): desk: remotes/grp is other/grp now"
json=$(group doctor --json --only layout)
out=$(layouts)
check "renamed: another owner is no rename, whatever the history says: the two names, no command" has "desk has other/grp here; this host has remotes/grp|null"
git config -f "$store/desk/groups.conf" --rename-section group.other/grp group.remotes/grp

# --- Claude Code: a folder kept for a place that is gone, and one renamed already.
cl=$GROUP_CLAUDE_DIR/projects
mkdir -p "$cl/-old" "$cl/$(sed 's/[^A-Za-z0-9]/-/g' <<<"$G/grp")"
printf '{"type":"user","cwd":"%s"}\n' "$HOME/old/place/grp" >"$cl/-old/s.jsonl"
printf '{"type":"user","cwd":"%s"}\n' "$HOME/old/place/grp" >"$cl/$(sed 's/[^A-Za-z0-9]/-/g' <<<"$G/grp")/s.jsonl"
mkdir -p "$cl/-alive"
printf '{"type":"user","cwd":"%s"}\n' "$G/grp" >"$cl/-alive/s.jsonl"
json=$(group doctor --json --only claude)
check "claude: one finding, the folder whose place is gone" [ "$(kinds)" = claude ] '&&' \
  [ "$(jq -r '.findings[0].place' <<<"$json")" = "$cl/-old" ] '&&' \
  [ "$(jq -r '.findings[0].what' <<<"$json")" = "kept for ~/old/place/grp, which is gone; ~/git/o/grp has its name" ]
check "claude: the clone's own folder exists, so it is to merge" \
  [ "$(jq -r '.findings[0].hint' <<<"$json")" = "group doctor --fix --merge-claude (a session was started at the new place, so $cl/$(sed 's/[^A-Za-z0-9]/-/g' <<<"$G/grp") exists already: this merges the old folder into it; with -n it says first what would move)" ]
out=$(jq -r '.findings[].place' <<<"$json")

# --- mentions: places named in config files.
mdir=$root/mentions
mkdir -p "$mdir/vscode"
cat >"$mdir/home.nix" <<'EOF'
  a = "${config.home.homeDirectory}/git/o/gone-repo/x";
  b = "~/git/o/grp/no-such-file";
  c = "$HOME/git/o/grp";
  d = "~/git/o/${name}";
  e = the ID `o/grp/nope` and `o/grp/m` and `someone/else/x`.
  f = "~/git/o/example-of-a-wrong-path"; `o/grp/example` <!-- group doctor: ignore -->
EOF
cat >"$mdir/vscode/w.code-workspace" <<'EOF'
{ "folders": [
    { "path": "../../home/git/o/grp" },
    { "path": "../../home/git/o/nowhere" },
    { "path": "../../home/git/o/never/sub" },
    { "path": "../../home/git/o/m-old" },
    { "path": "../../home/git/o/ignored" } // group doctor: ignore
] }
EOF
printf '{"repos": {"git/o/m-old": "%s", "git/o/never": "%s"}}\n' "$R/m.git" "$R/never.git" >"$mdir/manifest.json"
# The workspace's manifest, beside it: code-workspace clones `never` on demand.
cp "$mdir/manifest.json" "$mdir/vscode/manifest.json"
export GROUP_MENTIONS=$mdir
json=$(group doctor --json --only mentions)
out=$(jq -r '.findings[] | "\(.place)|\(.what)"' <<<"$json")
check "mention: a gone repository named through the Nix home directory" has "$mdir/home.nix:1|~/git/o/gone-repo/x does not exist"
check "mention: a file a repository here no longer has is not drift" not hasre 'no-such-file'
check "mention: a place that exists, or a templated one, is nothing" not hasre 'home.nix:3\|' '&&' not hasre 'home.nix:4\|'
check "mention: a repos ID of three parts that names nothing" has "$mdir/home.nix:5|the repos ID o/grp/nope names no repository here" '&&' \
  not hasre 'o/grp/m names' '&&' not hasre 'someone/else'
check "mention: a VS Code folder, relative to its file" has "$mdir/vscode/w.code-workspace:3|the folder ~/git/o/nowhere does not exist" '&&' \
  not hasre 'w.code-workspace:2'
check "mention: a manifest key whose repository is cloned elsewhere, not one never cloned" \
  has "$mdir/manifest.json|the repos key git/o/m-old does not exist; remotes/m is at ~/git/o/grp/m" '&&' not hasre '^[^|]*manifest.json\|.*never'
check "mention: a workspace folder in a manifest key cloned nowhere here is nothing (cloned when opened)" \
  not hasre 'w.code-workspace:4'
check "mention: a workspace folder in a manifest key whose repository is cloned elsewhere is still drift" \
  has "$mdir/vscode/w.code-workspace:5|the folder ~/git/o/m-old does not exist"
check "mention: a line that says group doctor: ignore is skipped, in any kind of file" \
  not hasre 'home.nix:6' '&&' not hasre 'w.code-workspace:6'
export GROUP_MENTIONS=""

# --- mentions: a manifest url that names another repository than the clone at its key has.
m2=$root/mentions2
mkdir -p "$m2/vscode"
printf '{"repos": {"git/o/grp": "%s", "git/o/grp/m": "%s.git", "git/o": "%s"}}\n' "$R/old-grp.git" "$R/M" "$R/whatever.git" >"$m2/vscode/manifest.json"
export GROUP_MENTIONS=$m2
json=$(group doctor --json --only mentions)
out=$(jq -r '.findings[] | "\(.place)|\(.what)|\(.hint)"' <<<"$json")
check "manifest url: a key whose clone has another origin than the url says, said once, with the url to write" \
  [ "$(jq '.findings | length' <<<"$json")" -eq 1 ] '&&' \
  has "$m2/vscode/manifest.json|the repos key git/o/grp has the url of remotes/old-grp; the clone there has origin remotes/grp|change the url to $R/grp.git"
check "manifest url: another case of the same name is the same repository, and a place that is no clone is nothing" \
  not hasre 'git/o/grp/m' '&&' not hasre 'repos key git/o '
json=$(GROUP_REWRITE=$m2 group doctor --json --only mentions)
out=$(jq -r '.findings[] | "\(.hint)"' <<<"$json")
check "manifest url: in a directory doctor --fix rewrites, the hint is that command" has "group doctor --fix (writes $R/grp.git)"
export GROUP_MENTIONS=""

# --- prose: the text of dots.group.prose. A path whose repository is gone from there and
# cloned elsewhere under the same name (m is at ~/git/o/grp/m), in text meant to be true
# now. What is history by the page's structure is left alone.
pr=$root/prose
mkdir -p "$pr/dir" "$pr/my notes/a/memory" "$pr/my notes/b/memory"
printf 'The clone of m is at `~/git/o/m`, as the first page of a project says.\n' >"$pr/dir/index.md"
cat >"$pr/dir/page.md" <<'EOF'
# Page

Current: the clone is at `~/git/o/m`.
A finished worktree `~/git/o/m-wt/x`, and a place gone for good `~/git/o/gone-for-good/y`.
A file the repository here has no more: `~/git/o/grp/no-such-file.md`.

## Plan (2026-12-03)

History: the clone was at `~/git/o/m`.

### Under it

Still history: `~/git/o/m`.

## Other

- 2026-11-09: it was at `~/git/o/m`,
  and on the next line `~/git/o/m`.
- a current item at `~/git/o/m`.
On 2026-11-25 it was at `~/git/o/m`.
It is at `~/git/o/m` (since 2026-11-25).
| 2026-12-01 | `~/git/o/m` |
| a row | `~/git/o/m` |

```sh
# a comment 2026-12-01, not a heading
cd ~/git/o/m
```

After the fence, said to be history: `~/git/o/m`. <!-- group doctor: ignore -->
Two spellings of one place: ~/git/o/m and `$HOME/git/o/m`.
EOF
printf 'a script, not text: ~/git/o/m\n' >"$pr/dir/run.sh"
printf -- '---\nname: x\n# a yaml comment 2026-12-01\ndescription: the clone is at ~/git/o/m\n---\nBody.\n' >"$pr/my notes/a/memory/x.md"
printf 'In another memory folder: ~/git/o/m.\n' >"$pr/my notes/b/memory/index.md"
export GROUP_PROSE="$pr/dir"$'\n'"$pr/my notes/*/memory"
json=$(group doctor --json)
check "prose: not read unless asked" [ "$(jq '[.findings[].kind] | index("prose")' <<<"$json")" = null ]
json=$(group doctor --json --only prose)
out=$(jq -r '.findings[] | "\(.kind)|\(.place)|\(.what)|\(.hint)"' <<<"$json")
places=$(jq -r '.findings[].place' <<<"$json" | sed "s#^$pr/##" | paste -sd' ' -)
check "prose: only text meant to be true now, index pages first" \
  [ "$places" = "dir/index.md:1 my notes/b/memory/index.md:1 dir/page.md:3 dir/page.md:19 dir/page.md:21 dir/page.md:23 dir/page.md:27 dir/page.md:31 my notes/a/memory/x.md:4" ]
check "prose: the place that is gone, and the clone that has its name" \
  has "prose|$pr/dir/index.md:1|~/git/o/m does not exist; ~/git/o/grp/m has its name|null"
check "prose: a history by its structure is skipped: a dated heading, what is under it, a dated item and what carries on from it" \
  not hasre 'page.md:(9|13|17|18)\|'
check "prose: ...a date before the place on the line, a dated table row" not hasre 'page.md:(20|22)\|'
check "prose: ...a date after the place is not history, and a heading inside a fence is no heading" hasre 'page.md:21\|' '&&' hasre 'page.md:27\|'
check "prose: a worktree, a place gone for good, a file a repository lacks, a line that says group doctor: ignore" \
  not hasre 'page.md:(4|5|30)\|'
check "prose: one place spelt two ways on a line is said once" [ "$(grep -c 'page.md:31|' <<<"$out")" -eq 1 ]
check "prose: front matter is read as text (a # in it is no heading), and a script is not prose" hasre 'x.md:4\|' '&&' not hasre 'run.sh'
json=$(group doctor --json --prose --only mentions)
check "prose: --prose adds it to what --only names" [ "$(jq '[.findings[].kind] | index("prose")' <<<"$json")" != null ]
out=$(group doctor --color=never --only prose)
check "prose: for a person, a block each, and a line that says what to do with them" has "prose  $pr/dir/index.md:1" '&&' has "  ~/git/o/m does not exist" '&&' \
  has "9 findings: 9 prose" '&&' has 'prose is only listed: edit the line, or end it with `group doctor: ignore` when it is history'
out=$(GROUP_PROSE="" group doctor --only prose)
check "prose: nothing configured, nothing read" [ $? -eq 0 ] '&&' has "nothing out of place"
export GROUP_PROSE=""

# --- the rebuild helper: an alias (made at each switch, so a snapshot of the one before) that names a
# place that is gone and is cloned elsewhere under the same name is said, with the command to type once.
cat >"$HOME/.zshrc" <<EOF
alias -- ll='ls $HOME/git/o/m'
alias -- rebuild='(cd $HOME/git/o/grp && build --override-input m git+file://\$HOME/git/o/m --flag);
printf "Press Enter...";
read -r _
'
alias -- rebuild-pinned='(cd $HOME/git/o/grp && switch);
read -r _
'
EOF
json=$(group doctor --json --only rebuild)
out=$(jq -r '.findings[] | "\(.kind)|\(.place)|\(.what)|\(.hint)"' <<<"$json")
check "rebuild: an alias that names a place that is gone, the clone with its name, the command to type once" [ "$(kinds)" = rebuild ] '&&' \
  has "rebuild|~/.zshrc|the alias rebuild names ~/git/o/m, which is gone; ~/git/o/grp/m has its name; the alias is made at each switch, so the first rebuild after the fix is typed by hand, once|(cd $HOME/git/o/grp && build --override-input m git+file://"'$HOME'"/git/o/grp/m --flag)"
rm -f "$HOME/.zshrc"
out=$(group doctor --only rebuild)
check "rebuild: no shell file, nothing" [ $? -eq 0 ] '&&' has "nothing out of place"

# --- registry: a group with a remote and no entry.
reg=$root/registry.toml
printf '[repos."remotes/other"]\ndevlog = false\n' >"$reg"
out=$(GROUP_REGISTRY=$reg group doctor --only registry)
check "registry: a group with no entry" has "registry  ~/git/o/grp" '&&' has "  the group remotes/grp has no entry in $reg" '&&' \
  has "  → add [repos.\"remotes/grp\"] (devlog = false unless it has a folder of its own)" '&&' has "1 finding: 1 registry"
printf '[repos."remotes/grp"]\ndevlog = false\n' >>"$reg"
out=$(GROUP_REGISTRY=$reg group doctor --only registry)
check "registry: with its entry, nothing (a member that is no group needs none)" [ $? -eq 0 ] '&&' has "nothing out of place"

# --- all of it at once: what is left is desk's local-only and gone groups and the Claude folder.
json=$(group doctor --json)
check "all: every part runs; m is carried here now, so no carry finding" [ "$(kinds)" = "layout,layout,claude" ] '&&' \
  [ "$(jq -r '[.findings[].place] | join(",")' <<<"$json")" = "~/git/o/gone,~/git/o/loc,$GROUP_CLAUDE_DIR/projects/-old" ]

# --- the text for a person: a block per finding, clauses on lines of their own, a count.
out=$(group doctor --color=never)
check "text: kind and place, then each clause on its own line, the hint after an arrow" \
  has "claude  $GROUP_CLAUDE_DIR/projects/-old" '&&' has "  kept for ~/old/place/grp, which is gone" '&&' \
  has "  ~/git/o/grp has its name" '&&' hasre '^  → group doctor --fix --merge-claude '
check "text: a blank line between findings, and a count by kind at the end" \
  [ "$(grep -c '^$' <<<"$out")" -eq 3 ] '&&' [ "$(tail -n 1 <<<"$out")" = "3 findings: 1 claude, 2 layout" ]
piped=$(group doctor)
check "text: no colour when piped, nor with --color=never" not hasre $'\e' '&&' [ "$piped" = "$out" ]
out=$(group doctor --color=always)
check "text: --color=always colours the kind, the paths and the hint" hasre $'\e\\[1;34mclaude\e\\[0m' '&&' \
  hasre $'\e\\[36m~/old/place/grp\e\\[0m' '&&' hasre $'\e\\[32m→ '
out=$(group doctor --json --color=always)
check "text: --json is never coloured" not hasre $'\e'
rm -rf "$GROUP_CLAUDE_DIR" "$store/desk"
out=$(group doctor)
check "all: nothing left, exit 0" [ $? -eq 0 ] '&&' [ "$out" = "nothing out of place" ]
group doctor --bogus >/dev/null 2>&1
check "an unknown option is usage (64)" [ $? -eq 64 ]

echo
if [ "$fails" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$fails check(s) failed"
  exit 1
fi
