#!/usr/bin/env bash
# Behaviour of what `group move` and `group doctor --fix` rewrite in the
# directories of dots.group.rewrite (GROUP_REWRITE), in the layout of
# ~/workspaces, under a throwaway $HOME: VS Code workspace folders (relative to
# their file, a comment kept, no trailing newline kept), the manifest's repos
# keys and `untracked` (JSON, rewritten as text), and the nvim session tree (a
# folder per place, absolute paths of any user inside). A prefix follows, a
# sibling with the same start does not, the worktree that moved with the clone
# is a pair of its own, `-n` writes nothing and shows the diff, and a rewrite is
# refused, changing nothing, while a file it touches has uncommitted changes,
# the places it would make already exist, or the repository cannot take a
# commit. A repository moved by hand is mended by `doctor --fix` from the
# manifest (key, url, the one clone with that origin), whatever its new name.
# Run by checks/group.nix (group, repos, git and jq on PATH); run by hand the
# same way, with `group` the script under test.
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
has() { grep -qxF -- "$1" <<<"$out"; }  # has LINE: exactly that line in the last output
hasf() { grep -qF -- "$1" <<<"$out"; }  # hasf TEXT: the last output holds the text
hasre() { grep -qE -- "$1" <<<"$out"; } # hasre REGEX: a line of it matches
holds() { grep -qF -- "$2" "$1"; }         # holds FILE TEXT: the file holds the text
json_ok() { jq -e '.findings | type == "array"' <<<"$json" >/dev/null; }
body_has() { git -C "$1" log -1 --format=%b | grep -qxF -- "$2"; } # body_has DIR LINE
count() { git -C "$1" rev-list --count HEAD; }
subject() { git -C "$1" log -1 --format=%s; }
clean() { [ -z "$(git -C "$1" status --porcelain)" ]; }
touched() { git -C "$1" diff-tree -r --name-only --no-commit-id HEAD~1 HEAD | paste -sd, -; }
no_newline_at_end() { [ -n "$(tail -c1 "$1")" ]; } # `$(...)` drops a newline: not empty = no newline
commit() { # commit DIR FILE CONTENT MESSAGE
  printf '%s\n' "$3" >"$1/$2"
  git -C "$1" add "$2"
  git -C "$1" commit -q -m "$4"
}
T=$'\t'
R=$root/remotes
mkdir -p "$R"
remote() { # remote NAME: a bare repository with one commit
  git init -q --bare "$R/$1.git"
  git clone -q "$R/$1.git" "$root/seed-$1" 2>/dev/null
  commit "$root/seed-$1" f 1 one
  git -C "$root/seed-$1" push -q origin main
}

# The tree: git/o/<name> under the home, `repos` reading it; a store that is a
# scratch repository (never empty), so that nothing but scratch is ever written.
O=$HOME/git/o
mkdir -p "$O"
export REPOS_ROOT=$HOME/git REPOS_OWNERS='["o"]' REPOS_NESTED_OWNERS='["o"]'
store=$root/store
git init -q "$store"
git -C "$store" commit -q --allow-empty -m start
export GROUP_STORE=$store GROUP_STORE_FILE='{host}/groups.conf' GROUP_HOST=lap
export GROUP_REPOS_ROOT=$HOME/git GROUP_REPOS=repos GROUP_CLAUDE_DIR=$root/claude GROUP_REGISTRY=""
for n in alpha alphax beta gamma delta eps zeta theta; do remote "$n"; done
for n in alpha alphax beta gamma eps zeta theta; do git clone -q "$R/$n.git" "$O/$n"; done
mv "$O/alphax" "$O/alpha-x"
# Folders the workspaces name inside the clones: they must exist, or doctor says so.
mkdir -p "$O/alpha/lib/modes" "$O/gamma/src"
git -C "$O/alpha" worktree add -q -b wb "$O/alpha-wb"
group new "$O/grp" >/dev/null

# --- the workspaces repository, as ~/workspaces is laid out.
W=$HOME/workspaces
mkdir -p "$W/vscode" "$W/nvim/git/o/alpha/sub" "$W/nvim/git/o/alpha-x" "$W/nvim/git/o/beta" "$W/nvim/git/o/gamma"
git init -q "$W"
# a.code-workspace: tab-indented, a comment, no newline at the end.
printf '{\n\t// the folders below are alpha'"'"'s; alpha-x is another repository\n\t"folders": [\n\t\t{"path": "../../git/o/alpha"},\n\t\t{"path": "../../git/o/alpha/lib/modes"},\n\t\t{"path": "../../git/o/alpha-wb"},\n\t\t{"path": "../../git/o/alpha-x"},\n\t\t{"path": "../../git/o/beta"}\n\t],\n\t"settings": {}\n}' >"$W/vscode/a.code-workspace"
printf '{\n  "folders": [{"path": "../../git/o/beta"}]\n}\n' >"$W/vscode/b.code-workspace"
printf '{\n  "folders": [{"path": "../../git/o/gamma/src"}, {"path": "../../git/o/zeta"}, {"path": "../../git/o/theta"}]\n}\n' >"$W/vscode/c.code-workspace"
cat >"$W/vscode/manifest.json" <<EOF
{
  "profiles": {"a": "x"},
  "repos": {
    "git/o/alpha": "$R/alpha.git",
    "git/o/alpha/sub": "$R/never-sub.git",
    "git/o/alpha-x": "$R/alphax.git",
    "git/o/beta": "$R/beta.git",
    "git/o/gamma": "$R/gamma.git",
    "git/o/delta": "$R/delta.git",
    "git/o/zeta": "$R/zeta.git",
    "git/o/theta": "$R/theta.git"
  },
  "untracked": ["git/o/alpha/scratch", "git/o/other"]
}
EOF
# nvim sessions: one line of JSON each, a folder per place, the home of whichever
# host saved them (two users here, neither this one).
sess() { printf '{"cwd":"/home/tester/%s","buffers":[{"name":"/home/tester/%s/x.ml"},{"name":"/home/zed/%s/y.ml"}]}\n' "$2" "$2" "$2" >"$W/nvim/$1/$3"; }
pad=$(printf 'p%.0s' $(seq 1 500))
printf '{"cwd":"/home/tester/git/o/alpha","buffers":[{"name":"/home/tester/git/o/alpha/lib/x.ml"},{"name":"/home/zed/git/o/alpha/y.ml"},{"name":"/home/tester/git/o/alpha-x/z.ml"},{"name":"/home/tester/git/o/beta/b.ml"}],"pad":"%s"}\n' "$pad" >"$W/nvim/git/o/alpha/s1.json"
sess git/o/alpha/sub git/o/alpha/sub s2.json
sess git/o/alpha-x git/o/alpha-x s4.json
sess git/o/beta git/o/beta s3.json
sess git/o/gamma git/o/gamma g.json
git -C "$W" add -A
git -C "$W" commit -q -m "workspaces"
export GROUP_REWRITE=$W GROUP_MENTIONS=$W
a=$W/vscode/a.code-workspace
m=$W/vscode/manifest.json
cp "$W/vscode/b.code-workspace" "$root/b.before"
cp "$W/nvim/git/o/beta/s3.json" "$root/s3.before"
cp "$W/nvim/git/o/alpha-x/s4.json" "$root/s4.before"
lines_before=$(wc -l <"$m")
n0=$(count "$W")

# --- alpha into a group: the first real use, -n first.
out=$(group move -n "$O/alpha" "$O/grp/alpha" 2>&1)
check "move -n: moves nothing, rewrites nothing" [ -d "$O/alpha/.git" ] '&&' clean "$W" '&&' [ "$(count "$W")" = "$n0" ] '&&' \
  [ -d "$W/nvim/git/o/alpha" ] '&&' holds "$m" '"git/o/alpha":'
check "move -n: says what would be rewritten, and shows the diff" hasre '^would rewrite in .*/workspaces:$' '&&' hasre '^  vscode/a.code-workspace: 3 place' '&&' \
  hasf "    -${T}${T}{\"path\": \"../../git/o/alpha\"}," '&&' hasf "    +${T}${T}{\"path\": \"../../git/o/grp/alpha\"}," '&&' \
  hasre '^  nvim/git/o/alpha/s1.json -> nvim/git/o/grp/alpha/s1.json: 3 place' '&&' hasre 'would commit in .*workspaces: chore\(group\): 2 places moved'
check "move -n: an nvim session (one long line) is counted, not shown whole" has '    3 x git/o/alpha -> git/o/grp/alpha'
check "move -n: ...and the long line is cut in the list of what still names the place (mentions)" not hasf "$pad"

out=$(group move "$O/alpha" "$O/grp/alpha" 2>&1)
rc=$?
check "move: exit 0, the clone and its worktree moved" [ "$rc" -eq 0 ] '&&' [ -d "$O/grp/alpha/.git" ] '&&' [ -d "$O/grp/alpha-wb" ]
check "move: one commit in the workspaces repository, of those paths alone, and nothing left over" [ "$(count "$W")" = $((n0 + 1)) ] '&&' clean "$W" '&&' \
  [ "$(subject "$W")" = "chore(group): 2 places moved" ] '&&' body_has "$W" 'git/o/alpha -> git/o/grp/alpha' '&&' \
  [ "$(touched "$W")" = "nvim/git/o/alpha/s1.json,nvim/git/o/alpha/sub/s2.json,nvim/git/o/grp/alpha/s1.json,nvim/git/o/grp/alpha/sub/s2.json,vscode/a.code-workspace,vscode/manifest.json" ]
check "workspace: the folder, a path under it, and the worktree's folder follow" holds "$a" '"path": "../../git/o/grp/alpha"}' '&&' \
  holds "$a" '"path": "../../git/o/grp/alpha/lib/modes"}' '&&' holds "$a" '"path": "../../git/o/grp/alpha-wb"}'
check "workspace: the boundary: alpha-x and beta stay" holds "$a" '"path": "../../git/o/alpha-x"}' '&&' holds "$a" '"path": "../../git/o/beta"}'
check "workspace: a comment and the missing newline at the end are kept" holds "$a" "// the folders below are alpha's; alpha-x is another repository" '&&' no_newline_at_end "$a"
check "workspace: a file that names nothing is untouched" cmp -s "$W/vscode/b.code-workspace" "$root/b.before"
check "manifest: the key, a key under it and an untracked entry follow; a sibling does not" \
  [ "$(jq -r '.repos["git/o/grp/alpha"]' "$m")" = "$R/alpha.git" ] '&&' [ "$(jq -r '.repos["git/o/grp/alpha/sub"]' "$m")" = "$R/never-sub.git" ] '&&' \
  [ "$(jq -r '.repos["git/o/alpha-x"]' "$m")" = "$R/alphax.git" ] '&&' [ "$(jq -r '.untracked | join(",")' "$m")" = "git/o/grp/alpha/scratch,git/o/other" ] '&&' \
  [ "$(jq -r '.repos | has("git/o/alpha")' "$m")" = false ]
check "manifest: still JSON, and its layout is kept" jq empty "$m" '&&' holds "$m" '    "git/o/grp/alpha": "' '&&' [ "$(wc -l <"$m")" -eq "$lines_before" ]
s=$W/nvim/git/o/grp/alpha/s1.json
check "nvim: the folder moved with the place, a folder under it too, the old one is gone" [ -f "$s" ] '&&' [ -f "$W/nvim/git/o/grp/alpha/sub/s2.json" ] '&&' \
  [ ! -e "$W/nvim/git/o/alpha" ] '&&' [ -d "$W/nvim/git/o/alpha-x" ]
check "nvim: absolute paths follow, for either user, and the user is kept" holds "$s" '"cwd":"/home/tester/git/o/grp/alpha"' '&&' holds "$s" '/home/tester/git/o/grp/alpha/lib/x.ml' '&&' \
  holds "$s" '/home/zed/git/o/grp/alpha/y.ml' '&&' holds "$W/nvim/git/o/grp/alpha/sub/s2.json" '/home/tester/git/o/grp/alpha/sub/x.ml'
check "nvim: a sibling and another place stay" holds "$s" '/home/tester/git/o/alpha-x/z.ml' '&&' holds "$s" '/home/tester/git/o/beta/b.ml' '&&' \
  cmp -s "$W/nvim/git/o/alpha-x/s4.json" "$root/s4.before" '&&' cmp -s "$W/nvim/git/o/beta/s3.json" "$root/s3.before"
check "move: reports it" has "rewrite in ~/workspaces:" '&&' hasre '^  vscode/manifest.json: 3 place'
out=$(group doctor --fix 2>&1)
check "doctor --fix: nothing left to mend, and no commit" hasre 'names a place that is gone' '&&' [ "$(count "$W")" = $((n0 + 1)) ]

# --- a file with uncommitted changes: the move happens, the rewrite is refused whole.
printf '\n' >>"$a"
n1=$(count "$W")
out=$(group move "$O/beta" "$O/grp/beta" 2>&1)
rc=$?
check "dirty: the move is done and exits 1; the rewrite says why and that nothing changed" [ "$rc" -eq 1 ] '&&' [ -d "$O/grp/beta/.git" ] '&&' \
  hasre '^not rewritten in .*/workspaces' '&&' has '  vscode/a.code-workspace has uncommitted changes' '&&' hasre 'nothing was changed' '&&' hasre '^the move itself is done'
check "dirty: no file was changed, no commit, and the uncommitted edit is still there" [ "$(count "$W")" = "$n1" ] '&&' holds "$m" '"git/o/beta":' '&&' \
  [ -f "$W/nvim/git/o/beta/s3.json" ] '&&' cmp -s "$W/vscode/b.code-workspace" "$root/b.before" '&&' [ "$(git -C "$W" status --porcelain)" = " M vscode/a.code-workspace" ]
out=$(group doctor --fix -n 2>&1)
check "doctor --fix -n: the same refusal, found from the manifest (beta moved)" [ $? -eq 1 ] '&&' has '  vscode/a.code-workspace has uncommitted changes'
git -C "$W" commit -q -am "an edit of the author"
n2=$(count "$W")
out=$(group doctor --fix -n 2>&1)
rc=$?
check "doctor --fix -n: says what it would mend, from the manifest, and writes nothing" [ "$rc" -eq 0 ] '&&' hasre '^would rewrite in .*/workspaces:$' '&&' \
  hasre '^  vscode/manifest.json: 1 place' '&&' hasre '^  nvim/git/o/beta/s3.json -> nvim/git/o/grp/beta/s3.json: 3 place' '&&' has '(-n: nothing was changed, and there is no report)' '&&' \
  [ "$(count "$W")" = "$n2" ] '&&' clean "$W" '&&' holds "$m" '"git/o/beta":'
out=$(group doctor --fix --only mentions 2>&1)
rc=$?
check "doctor --fix: mends it in one commit, and the report after is clean" [ "$rc" -eq 0 ] '&&' [ "$(count "$W")" = $((n2 + 1)) ] '&&' clean "$W" '&&' \
  [ "$(subject "$W")" = "chore(group): git/o/beta is at git/o/grp/beta now" ] '&&' has 'nothing out of place' '&&' holds "$m" '"git/o/grp/beta":' '&&' \
  holds "$W/vscode/b.code-workspace" '"path": "../../git/o/grp/beta"' '&&' holds "$a" '"path": "../../git/o/grp/beta"' '&&' [ -f "$W/nvim/git/o/grp/beta/s3.json" ] '&&' \
  [ ! -e "$W/nvim/git/o/beta" ]

# --- switched off, then mended: GROUP_REWRITE= leaves the files alone.
n3=$(count "$W")
out=$(GROUP_REWRITE="" group move "$O/zeta" "$O/zeta2" 2>&1)
check "off: no directory named, nothing printed about it, nothing changed" [ $? -eq 0 ] '&&' not hasf 'rewrite' '&&' [ "$(count "$W")" = "$n3" ] '&&' clean "$W" '&&' holds "$m" '"git/o/zeta":'
out=$(group doctor --fix --only mentions 2>&1)
check "doctor --fix: a move made while it was off is mended" [ "$(subject "$W")" = "chore(group): git/o/zeta is at git/o/zeta2 now" ] '&&' holds "$m" '"git/o/zeta2":' '&&' \
  holds "$W/vscode/c.code-workspace" '"path": "../../git/o/zeta2"'

# --- a hand move to another name: the pair comes from the manifest (key, url, the clone with that origin).
mv "$O/gamma" "$O/gamma-renamed"
json=$(group doctor --fix --json --only mentions 2>"$root/err")
rc=$?
check "doctor --fix --json: stdout is the report alone, and clean" json_ok '&&' [ "$rc" -eq 0 ]
out=$(cat "$root/err")
check "doctor --fix: a repository moved by hand and renamed: its key, folders under it and its nvim folder follow" holds "$m" '"git/o/gamma-renamed":' '&&' \
  holds "$W/vscode/c.code-workspace" '"path": "../../git/o/gamma-renamed/src"' '&&' [ -f "$W/nvim/git/o/gamma-renamed/g.json" ] '&&' [ ! -e "$W/nvim/git/o/gamma" ] '&&' \
  hasre '^rewrite in .*/workspaces:$' '&&' clean "$W"

# --- a stale key with two clones is left alone, and said.
git clone -q "$R/delta.git" "$O/delta-1"
git clone -q "$R/delta.git" "$O/delta-2"
n4=$(count "$W")
out=$(group doctor --fix --only mentions 2>&1)
check "doctor --fix: a key with two clones is ambiguous: left alone, said, nothing changed" hasre '^left alone: git/o/delta is cloned 2 times here' '&&' [ "$(count "$W")" = "$n4" ] '&&' clean "$W"

# --- a repository that cannot take a commit.
git clone -q "$R/theta.git" "$O/theta-2"
rm -rf "$O/theta"
git -C "$W" checkout -q --detach
out=$(group doctor --fix --only mentions 2>&1)
rc=$?
check "busy: a repository on no branch is not rewritten, and the reason is said" [ "$rc" -eq 1 ] '&&' hasre 'it is on no branch: not rewritten' '&&' holds "$m" '"git/o/theta":'
git -C "$W" switch -q main
out=$(group doctor --fix --only mentions 2>&1)
check "busy: back on its branch, it is mended" [ "$(subject "$W")" = "chore(group): git/o/theta is at git/o/theta-2 now" ] '&&' holds "$m" '"git/o/theta-2":'

# --- not a repository.
mkdir -p "$root/plain/vscode"
printf '{"repos": {"git/o/old-beta": "%s"}}\n' "$R/beta.git" >"$root/plain/vscode/manifest.json"
cp "$root/plain/vscode/manifest.json" "$root/plain.before"
out=$(GROUP_REWRITE=$root/plain group doctor --fix --only mentions 2>&1)
check "a directory that is no repository is refused, and its files stay" hasre 'is not a repository: not rewritten' '&&' cmp -s "$root/plain/vscode/manifest.json" "$root/plain.before"

# --- a member moved out of its group goes by another route in `move` (remove, not a plain mv): the same rewrite.
out=$(group move "$O/grp/beta" "$O/beta-out" 2>&1)
rc=$?
check "move out of a group: the places follow there too, in one commit" [ "$rc" -eq 0 ] '&&' [ -d "$O/beta-out/.git" ] '&&' \
  [ "$(subject "$W")" = "chore(group): git/o/grp/beta is at git/o/beta-out now" ] '&&' holds "$m" '"git/o/beta-out":' '&&' \
  [ -f "$W/nvim/git/o/beta-out/s3.json" ] '&&' holds "$W/vscode/b.code-workspace" '"path": "../../git/o/beta-out"' '&&' clean "$W"

# --- a repository renamed on GitHub (here, elsewhere or by hand): the manifest's url follows the
# clone's origin, as text on that one line, in a commit of its own. A name that differs in case only
# is the same repository.
git -C "$O/gamma-renamed" remote set-url origin "$R/gamma2.git"
json=$(group doctor --json --only mentions)
out=$(jq -r '.findings[] | "\(.what)|\(.hint)"' <<<"$json")
check "manifest url: a key whose clone has another origin than the url is reported, with the command" \
  [ "$(jq '[.findings[] | select(.what | test("gamma-renamed"))] | length' <<<"$json")" -eq 1 ] '&&' \
  has "the repos key git/o/gamma-renamed has the url of remotes/gamma; the clone there has origin remotes/gamma2|group doctor --fix (writes $R/gamma2.git)"
n7=$(count "$W")
out=$(group doctor --fix -n --only mentions 2>&1)
rc=$?
check "manifest url: --fix -n says what it would write, shows the line, and writes nothing" [ "$rc" -eq 0 ] '&&' hasre '^would rewrite the urls in .*/workspaces/vscode/manifest.json:$' '&&' \
  has "  git/o/gamma-renamed: $R/gamma.git -> $R/gamma2.git" '&&' hasre '^    \+    "git/o/gamma-renamed": ' '&&' [ "$(count "$W")" = "$n7" ] '&&' clean "$W"
echo >>"$m"
out=$(group doctor --fix --only mentions 2>&1)
rc=$?
check "manifest url: a manifest with uncommitted changes is refused, and left" [ "$rc" -eq 1 ] '&&' hasre 'not rewritten: .*/manifest.json has uncommitted changes' '&&' \
  [ "$(count "$W")" = "$n7" ] '&&' holds "$m" "\"git/o/gamma-renamed\": \"$R/gamma.git\""
git -C "$W" checkout -q -- vscode/manifest.json
out=$(group doctor --fix --only mentions 2>&1)
check "manifest url: --fix writes it, one commit of that file alone, no other line changed" [ "$(count "$W")" = $((n7 + 1)) ] '&&' \
  [ "$(subject "$W")" = "chore(group): 1 manifest url(s) follow the clones' origins" ] '&&' [ "$(touched "$W")" = vscode/manifest.json ] '&&' \
  holds "$m" "\"git/o/gamma-renamed\": \"$R/gamma2.git\"" '&&' [ "$(git -C "$W" diff --numstat HEAD~1 HEAD -- vscode/manifest.json | cut -f1,2)" = "$(printf '1\t1')" ] '&&' \
  body_has "$W" "git/o/gamma-renamed: $R/gamma.git -> $R/gamma2.git" '&&' clean "$W"
out=$(group doctor --fix --only mentions 2>&1)
check "manifest url: a second run has nothing to do" [ "$(count "$W")" = $((n7 + 1)) ] '&&' not hasre 'rewrite the urls'
git -C "$O/gamma-renamed" remote set-url origin "$R/GAMMA2.git"
json=$(group doctor --json --only mentions)
check "manifest url: a difference of case is not a rename" [ "$(jq '[.findings[] | select(.what | test("gamma-renamed"))] | length' <<<"$json")" -eq 0 ]
git -C "$O/gamma-renamed" remote set-url origin "$R/gamma2.git"

# --- the places it would make already exist: refused whole, whatever else was to follow.
# (1) an nvim file at the new place already
mv "$O/alpha-x" "$O/alpha-y"
mkdir -p "$W/nvim/git/o/alpha-y"
sess git/o/alpha-y git/o/alpha-y s4.json
git -C "$W" add -A
git -C "$W" commit -q -m "a session at the new place already"
n5=$(count "$W")
out=$(group doctor --fix --only mentions 2>&1)
rc=$?
check "exists: an nvim file at the new place is not overwritten: refused, nothing changed" [ "$rc" -eq 1 ] '&&' has '  nvim/git/o/alpha-y/s4.json exists already' '&&' \
  [ "$(count "$W")" = "$n5" ] '&&' clean "$W" '&&' cmp -s "$W/nvim/git/o/alpha-x/s4.json" "$root/s4.before" '&&' holds "$m" '"git/o/alpha-x":'
git -C "$W" rm -q "nvim/git/o/alpha-y/s4.json"
git -C "$W" commit -q -m "the author merged it by hand"
out=$(group doctor --fix --only mentions 2>&1)
check "exists: after the author clears it, it is mended" [ "$(subject "$W")" = "chore(group): git/o/alpha-x is at git/o/alpha-y now" ] '&&' [ -f "$W/nvim/git/o/alpha-y/s4.json" ] '&&' \
  holds "$m" '"git/o/alpha-y":'
# (2) a repos key at the new place already: two keys must not become one
git clone -q "$R/eps.git" "$O/eps-new"
rm -rf "$O/eps"
jq --arg u "$R/eps.git" '.repos["git/o/eps"] = $u | .repos["git/o/eps-new"] = $u' "$m" >"$root/m.json" && cp "$root/m.json" "$m"
git -C "$W" commit -q -am "eps keyed twice"
n6=$(count "$W")
out=$(group doctor --fix --only mentions 2>&1)
rc=$?
check "exists: a repos key that the rewrite would make two of is refused" [ "$rc" -eq 1 ] '&&' hasre 'would make one repos key of two: git/o/eps-new' '&&' [ "$(count "$W")" = "$n6" ] '&&' clean "$W"

echo
if [ "$fails" -eq 0 ]; then
  echo "all checks passed"
else
  echo "$fails check(s) failed"
  exit 1
fi
