#!/usr/bin/env bash
# repos: every git repository under one directory, at a glance, and the few
# safe things one does to them from a menu. Written for the DMS bar widget
# (features/dank/_home/plugins/dotsRepos), which runs `repos --json` when its
# popout opens; the table form is for a terminal.
#
#   repos                        one line per repository
#   repos --json                 the same as JSON ({root, generated, repos: [...]})
#   repos fetch [ID...]          git fetch --prune in the named repositories (all when none)
#   repos pull [ID...]           fast-forward each checked-out branch from its upstream (all when none)
#   repos push [--bump|--no-bump] [ID...]
#                                push every branch ahead of its upstream, merging cleanly first when diverged
#   repos bump [--dry-run] [ID...] record in each group the pushed head of each member kept like a clone
#   repos branch-delete ID NAME  delete a local branch, only if it is merged (git branch -d)
#   repos worktree-remove ID DIR remove a linked worktree, only if it is clean (git worktree remove)
#   repos worktree-prune ID      forget worktrees whose directory is gone
#   repos branch-publish ID NAME push a branch with no upstream and set it (git push -u)
#   repos branch-push ID NAME    push a branch to its upstream (never forced)
#   repos branch-pull ID NAME    fast-forward the checked-out branch from its upstream
#   repos branch-switch ID NAME  check a branch out, only with a clean tree
#   repos path ID                print the repository's directory
#   repos where OWNER/NAME...   the ID and directory of each listed repository whose origin is OWNER/NAME
#                                (the last two parts of its url), one "ID<TAB>DIR" line each
#   repos fetch|pull|push --only ID|DIR...
#                                exactly the named repositories, none of their nested ones; a
#                                push takes the deepest directory first (for `group`)
#
# A repository is `<root>/<owner>/<name>` with a `.git` directory. A directory
# whose `.git` is a file is a linked worktree: it is listed under the repository
# it belongs to, not as a repository of its own. ID is `<owner>/<name>`.
#
# Nested repositories: a repository named in `nested` (IDs) brings its
# submodules along. Each one checked out on this clone (its directory holds a
# repository; `git submodule foreach` visits it whether or not git has
# initialised it or counts it as active) is listed as a repository
# of its own, ID `<owner>/<name>/<path>`, right after its superproject, and a
# `fetch`, `pull` or `push` of the superproject, bare or named, covers them
# too. Submodules of submodules count too, at any depth (`<owner>/<name>/a/b`
# is b inside a inside <owner>/<name>); `parent` says which repository holds
# one, as git reports it. Which submodules a clone has checked out is the
# per-host choice; this only follows git's own state. A push takes every
# repository after all that is nested under it, and pushes each one with git's own guard
# (`--recurse-submodules=check`), so a commit never reaches its remote before
# the submodule commits it pins have reached theirs, at every level. A
# submodule's `.git` may be a file (git's absorbed layout) or a directory.
# A group's local-only members (`[local "NAME"] path = PATH` in its
# .gitmodules, the `group` CLI's member with no remote, which git itself never
# reads) count the same way when cloned here, at any depth, with the group as
# their `parent`; having no remote, a push or pull of one says so.
# `nestedOwners` is the same for every repository of the named owners, without
# naming each: for someone whose submodules are all their own work. It goes by
# the owner of the superproject's ID, not by where each submodule points, so a
# submodule of someone else's repository inside one of those is counted too.
#
# Pins of members kept like clones (`repos bump`, and `repos push` when `bump`
# is on). A group is a repository whose members are submodules kept like
# ordinary clones: `ignore = all` and `update = none` in its `.gitmodules`
# (the `group` CLI's layout). git shows no change when such a member moves on,
# so the commit the group records for it (its pin) stays where it was until
# something records the new one. `bump` does that, one commit per member
# ("chore: bump PATH to ABC1234", a commit of that path only, so whatever else
# is staged or changed in the group stays as it was), for each direct member
# that is checked out, on a branch, whose head is on a remote (an unpushed
# head is left for a later run), and whose head follows the recorded commit
# (never backwards: a head that does not is refused). It never fetches and
# never pushes. A group on no branch, or in the middle of a merge or a rebase,
# is skipped. Other submodules (a pin git shows as changed, committed with
# the owner's own work) are never touched.
#
# `repos bump` alone records one level: a group's own bump commit is not on a
# remote yet, so the group above it cannot record it. `repos push` with
# `bump` on does it all: it takes every repository after everything nested
# under it, so a member is pushed, then its group records it (after the
# group's fetch) and is pushed, then the group above records that, and so on
# outward. Lines: "ID: recorded PATH at ABC1234", "ID: would record PATH at
# ABC1234" (dry run), "ID: PATH: not recorded: why", "ID: not bumped: why".
# Only "its head does not follow the recorded commit" (and a failed commit)
# counts as refused (exit 3); the others are the normal state of unpushed work.
#
# Per repository: the branch (or the detached commit), the integration branch
# (REPOS_INTEGRATION, a JSON map of ID to branch; else main, else master, else
# the current branch), the upstream and how far ahead and behind it HEAD is,
# the number of changed paths (`null`, with the first line of what git said as
# `error`, when git could not read the repository: a gitfile that points
# nowhere, a corrupt index, a timeout; the table says `! git failed: ...`, and
# a count of 0 would have said "clean"), an operation in progress (merge, rebase, ...),
# when the last fetch was, every local branch (with whether it is merged into
# the integration branch, how many commits it has beyond it, and whether its
# upstream is gone), and every worktree. Nothing here talks to a remote except
# `fetch`, `pull`, `push` and the push and pull of a branch, which never prompt: a
# repository that needs credentials the environment lacks is reported as failed.
#
# Extra repositories: a repository that does not live at `<root>/<owner>/<name>`
# (a checkout directly under $HOME, say) is declared in `extra`, a map of the ID
# it is to have (`<owner>/<name>`, which is also what the owner filter and the
# menu's grouping read) to its directory. It is then an ordinary repository:
# listed, fetched, pulled, pushed, excluded and given an integration branch by
# that ID, and `nested` can name it. Its submodules, when nested, are
# `<owner>/<name>/<path>` as ever. An extra whose directory is not a repository
# on this machine is skipped, so one list can serve every host; an extra
# replaces a repository of the same ID under the root.
#
# Which repositories are listed: every one under the root, plus the extra ones,
# minus those named in `exclude` (IDs) and, when `owners` is not empty, those of
# any other owner. The
# same set is what a bare `fetch`, `pull` or `push` covers. A repository named explicitly to a
# subcommand (`path`, `branch-delete`, ...) is found whatever the filters say.
# `exclude` can name a nested repository too.
#
# Configuration: REPOS_CONFIG names a JSON file {root, integration, exclude,
# owners, nested, nestedOwners, extra, bump} (written by package.nix from the
# dots.repos options); REPOS_ROOT, REPOS_INTEGRATION and REPOS_EXTRA (JSON
# maps), REPOS_EXCLUDE, REPOS_OWNERS, REPOS_NESTED and REPOS_NESTED_OWNERS (JSON
# lists) and REPOS_BUMP (true or false) override its fields, and `push
# --bump`/`--no-bump` overrides both. Without either, the root is
# ~/Documents/git and a push does not bump (the dots.repos.bump option, on by
# default, writes `bump: true` into the file).
#
# Exit codes: 0 done, 2 a repository or branch was not found, 3 git refused
# (unmerged branch, dirty worktree, failed fetch, a pull that could not
# fast-forward, a push that was refused, a member whose head does not follow
# its recorded commit), 64 bad usage.

# writeShellApplication turns errexit and pipefail on; this script checks every
# git call itself (a repository in an odd state must still be listed), so off.
set +o errexit +o pipefail
set -u

# REPOS_DEFAULT_CONFIG is the file the package was built with; REPOS_CONFIG
# names another.
config=${REPOS_CONFIG:-${REPOS_DEFAULT_CONFIG:-}}
conf() { # conf JQ-EXPR DEFAULT: a field of the config file, or DEFAULT
  if [ -n "$config" ] && [ -r "$config" ]; then
    jq -c "$1 // $2" "$config"
  else
    echo "$2"
  fi
}
root=${REPOS_ROOT:-$(conf '.root' '""' | jq -r .)}
root=${root:-$HOME/Documents/git}
root=${root%/}
integration_map=${REPOS_INTEGRATION:-$(conf '.integration' '{}')}
exclude=${REPOS_EXCLUDE:-$(conf '.exclude' '[]')}
owners=${REPOS_OWNERS:-$(conf '.owners' '[]')}
nested=${REPOS_NESTED:-$(conf '.nested' '[]')}
nested_owners=${REPOS_NESTED_OWNERS:-$(conf '.nestedOwners' '[]')}
bump=${REPOS_BUMP:-$(conf '.bump' 'false')}
# ID -> directory of the extra repositories, a trailing slash dropped.
extra=$(jq -c 'map_values(rtrimstr("/"))' <<<"${REPOS_EXTRA:-$(conf '.extra' '{}')}")

usage() {
  cat >&2 <<'EOF'
usage: repos                        one line per repository
       repos --json                 the same as JSON
       repos fetch [ID...]          git fetch --prune (all repositories when none named)
       repos pull [ID...]           git pull --ff-only (all repositories when none named)
       repos push [--bump|--no-bump] [ID...]
                                    push each branch ahead of its upstream (merging first only when clean);
                                    with bump, each group records its members' pushed heads on the way
       repos bump [--dry-run] [ID...] record in each group the pushed head of each member kept like a clone
       repos branch-delete ID NAME  delete a merged local branch
       repos worktree-remove ID DIR remove a clean linked worktree
       repos worktree-prune ID      forget worktrees whose directory is gone
       repos branch-publish ID NAME push a branch with no upstream and set it (git push -u)
       repos branch-push ID NAME    push a branch to its upstream (never forced)
       repos branch-pull ID NAME    fast-forward the checked-out branch from its upstream
       repos branch-switch ID NAME  check a branch out, only with a clean tree
       repos path ID                print the repository's directory
       repos where OWNER/NAME...    "ID<TAB>DIR" of each listed repository whose origin is OWNER/NAME
       repos fetch|pull|push --only ID|DIR...  exactly these (a DIR starts with /), none of their nested ones
ID is <owner>/<name> under the root (REPOS_ROOT, default ~/Documents/git), or one
declared in `extra` for a repository elsewhere.
EOF
  exit 64
}

# Never block on a prompt: a fetch from a menu has no terminal to answer it.
export GIT_TERMINAL_PROMPT=0
export GIT_SSH_COMMAND=${GIT_SSH_COMMAND:-"ssh -o BatchMode=yes"}

# How long git may take to list the changed paths of one repository (REPOS_GIT_TIMEOUT,
# seconds; the checks make it short).
git_timeout=${REPOS_GIT_TIMEOUT:-20}
# dirty_count DIR: the changed paths of a worktree, as `git status` counts
# them: staged, changed in the worktree, unmerged, untracked (an untracked
# directory once). Not `git status --porcelain` itself: git compares sizes
# before it runs a clean filter, so it lists a file whose size differs from
# the index's even when its cleaned content is the same (dots' DMS
# settings.json: `git diff` is empty, `git status` says M until a `git add`),
# and the menu then hid the pull of a tree with nothing in it. `git diff`
# compares the cleaned content. `null` instead of a number when git itself
# failed (a gitfile that points nowhere, a corrupt index, the timeout): a count
# of 0 there said "clean" for a repository nothing could be said of.
dirty_count() {
  local d=$1 t rc=0
  t=$(mktemp) || {
    echo null
    return
  }
  {
    timeout "$git_timeout" git -C "$d" --no-optional-locks diff --name-only -z &&
      timeout "$git_timeout" git -C "$d" --no-optional-locks diff --cached --name-only -z &&
      timeout "$git_timeout" git -C "$d" --no-optional-locks ls-files -z --others --exclude-standard --directory --no-empty-directory
  } >"$t" 2>/dev/null || rc=$?
  if [ "$rc" -ne 0 ]; then echo null; else sort -zu <"$t" | tr -cd '\0' | wc -c; fi
  rm -f -- "$t"
}
# dirty_error DIR: why dirty_count said `null`: the first line of what git said (a
# timeout is said as such), for the repository `repos` could not read.
dirty_error() {
  local msg rc=0
  msg=$(timeout "$git_timeout" git -C "$1" --no-optional-locks status --porcelain 2>&1 >/dev/null) || rc=$?
  if [ "$rc" -eq 124 ]; then
    echo "git did not answer within $git_timeout seconds"
  elif [ -n "$msg" ]; then
    head -n 1 <<<"$msg" | sed -E 's/^(fatal|error): //'
  else
    echo "git could not list the changed paths"
  fi
}

# The directory of ID, or exit 2.
repo_dir() {
  local id=$1
  case $id in
    */*) ;;
    *)
      echo "repos: $id is not an owner/name" >&2
      exit 2
      ;;
  esac
  local dir found
  dir=$(id_dir "$id")
  case $id in
    */*/*) [ -e "$dir/.git" ] && found=1 ;; # a nested one: .git may be a file
    *) [ -d "$dir/.git" ] && found=1 ;;
  esac
  if [ -z "${found:-}" ]; then
    echo "repos: no repository at $dir" >&2
    exit 2
  fi
  printf '%s\n' "$dir"
}

# id_dir ID: the directory ID names, whether or not it exists: the declared one
# for an `extra` ID (or a submodule inside one), else under the root.
id_dir() {
  local d
  if [ "$extra" != "{}" ]; then
    d=$(jq -r -n --arg id "$1" --argjson x "$extra" '
      [$x | to_entries[] | select(. as $e | $id == $e.key or ($id | startswith($e.key + "/")))]
      | sort_by(.key | length) | last
      | if . == null then empty else . as $e | $e.value + ($id | ltrimstr($e.key)) end')
    if [ -n "$d" ]; then
      printf '%s\n' "$d"
      return
    fi
  fi
  printf '%s\n' "$root/$1"
}

# repo_id DIR: the ID of a repository directory: the declared one when it is an
# `extra` (or a submodule inside one), else its path under the root. The inverse
# of id_dir.
repo_id() {
  local id
  if [ "$extra" != "{}" ]; then
    id=$(jq -r -n --arg d "$1" --argjson x "$extra" '
      [$x | to_entries[] | select(. as $e | $d == $e.value or ($d | startswith($e.value + "/")))]
      | sort_by(.value | length) | last
      | if . == null then empty else . as $e | $e.key + ($d | ltrimstr($e.value)) end')
    if [ -n "$id" ]; then
      printf '%s\n' "$id"
      return
    fi
  fi
  printf '%s\n' "${1#"$root"/}"
}

# is_nested ID: whether ID is in `nested`, or its owner in `nestedOwners`.
is_nested() {
  [ "$nested" != "[]" ] || [ "$nested_owners" != "[]" ] || return 1 # the usual case: no jq per repository
  # The ID of a submodule at any depth starts with its repository's own
  # `<owner>/<name>`, which is what `nested` names; the owner is its first part.
  jq -n -e --arg id "$1" --argjson n "$nested" --argjson no "$nested_owners" \
    '($id | split("/")) as $p | (($n | index($p[:2] | join("/"))) != null) or (($no | index($p[0])) != null)' >/dev/null
}

# with_nested DIR: DIR, then, when it is nested (see is_nested), the directory
# of every repository nested under it, at any depth, that is not excluded (see
# nested_under). The listing is depth first, each one right before its own: a
# parent always precedes its descendants. Excluding a nested ID leaves out
# everything under it as well.
with_nested() {
  local dir=$1 id
  id=$(repo_id "$dir")
  printf '%s\n' "$dir"
  # No .gitmodules, nothing nested: spares git a question per repository, which
  # matters once a whole owner is nested.
  [ -f "$dir/.gitmodules" ] || return 0
  is_nested "$id" || return 0
  nested_under "$dir" "$id"
}

# local_paths DIR: the path of each local-only member in DIR's .gitmodules
# (`[local "NAME"] path = PATH`, written by the `group` CLI; git itself never
# reads that section).
local_paths() {
  git -C "$1" config -f .gitmodules --get-regexp '^local\..*\.path$' 2>/dev/null | sed -E 's/^local\..*\.path //'
}

# nested_under DIR ID: the directories of the repositories nested directly in
# the repository at DIR (listed as ID), each followed by those nested in it:
# every submodule checked out here (`git submodule foreach` visits it whether
# or not git has initialised it or counts it as active; its .git a directory
# or a file), and every local-only member of a group (`group add --local`),
# which no submodule command knows of, cloned here (its .git a directory). In
# path order; an excluded ID is left out with everything under it.
nested_under() {
  local dir=$1 id=$2 sub
  [ -f "$dir/.gitmodules" ] || return 0
  # $sm_path is set by `git submodule foreach`: the submodule's path in DIR.
  # shellcheck disable=SC2016
  {
    git -C "$dir" submodule foreach --quiet 'printf "%s\n" "$sm_path"' 2>/dev/null
    local_paths "$dir" | while IFS= read -r sub; do
      [ -d "$dir/$sub/.git" ] && printf '%s\n' "$sub"
    done
  } | LC_ALL=C sort -u | while IFS= read -r sub; do
    [ -n "$sub" ] || continue
    jq -n -e --arg id "$id/$sub" --argjson ex "$exclude" '$ex | index($id) == null' >/dev/null || continue
    printf '%s\n' "$dir/$sub"
    nested_under "$dir/$sub" "$id/$sub"
  done
}

# chosen_dirs [--only] [ID|DIR...]: into the array `dirs`, every listed
# repository (none named) or the named ones, each followed by its nested ones.
# A name that starts with `/` is a repository's directory, which need not be
# listed (it has a `.git`, a directory or a file). With `--only` (also set by
# the subcommand's own options), exactly the named ones, none of their nested
# ones: for `group`, which works out which repositories a group action covers.
# Exit 2 if a named one is not found.
only=false
chosen_dirs() {
  dirs=()
  while [ "${1:-}" = --only ]; do
    only=true
    shift
  done
  if [ $# -eq 0 ]; then
    [ "$only" = false ] || usage
    mapfile -t dirs < <(repo_dirs)
    return
  fi
  local id d
  for id in "$@"; do
    case $id in
      /*)
        d=${id%/}
        [ -e "$d/.git" ] || {
          echo "repos: no repository at $d" >&2
          exit 2
        }
        ;;
      *) d=$(repo_dir "$id") || exit 2 ;;
    esac
    if [ "$only" = true ]; then
      dirs+=("$d")
    else
      mapfile -t -O "${#dirs[@]}" dirs < <(with_nested "$d")
    fi
  done
}

# children_first: reorder `dirs` (as chosen_dirs leaves it, each superproject
# followed by all of its nested ones, depth first, a parent before its own
# children) so that every repository comes after everything nested under it.
# For push: a submodule's commits go up before the commits that pin them, at
# every level. Reversing a depth-first listing does exactly that; the order of
# unrelated repositories is kept. With `--only` the list is whatever was named,
# in no such order, so it goes deepest directory first instead: a repository
# nested in another is always deeper than it. Named twice, once.
children_first() {
  if [ "$only" = true ]; then
    mapfile -t dirs < <(printf '%s\n' "${dirs[@]}" | awk '!seen[$0]++ { n = gsub("/", "/"); print n "\t" NR "\t" $0 }' |
      sort -t $'\t' -k1,1nr -k2,2n | cut -f3-)
    return
  fi
  local ordered=() i=0 j k n=${#dirs[@]} parent
  while [ "$i" -lt "$n" ]; do
    parent=${dirs[i]}
    j=$((i + 1))
    while [ "$j" -lt "$n" ] && [[ ${dirs[j]} == "$parent"/* ]]; do
      j=$((j + 1))
    done
    for ((k = j - 1; k > i; k--)); do
      ordered+=("${dirs[k]}")
    done
    ordered+=("$parent")
    i=$j
  done
  dirs=("${ordered[@]}")
}

# kept_members DIR: "name<TAB>path" of each direct member of the repository at
# DIR that is kept like an ordinary clone (`ignore = all` and `update = none`
# in its .gitmodules) and checked out here.
kept_members() {
  local d=$1 name path
  [ -f "$d/.gitmodules" ] || return 0
  while IFS=$'\t' read -r name path; do
    [ "$(git -C "$d" config -f .gitmodules --get "submodule.$name.ignore")" = all ] || continue
    [ "$(git -C "$d" config -f .gitmodules --get "submodule.$name.update")" = none ] || continue
    [ -e "$d/$path/.git" ] && printf '%s\t%s\n' "$name" "$path"
  done < <(git -C "$d" config -f .gitmodules --get-regexp '^submodule\..*\.path$' 2>/dev/null |
    sed -E 's/^submodule\.(.*)\.path (.*)$/\1\t\2/')
}

# bump_group DIR ID DRY: record in the repository at DIR (listed as ID) the
# head of each kept member that has moved on, one path-limited commit per
# member (see the header); with DRY true only say what it would record. Sets
# bump_refused=1 when a member's head does not follow its recorded commit, or
# a commit failed. Never fetches, never pushes.
bump_group() {
  local d=$1 id=$2 dry=$3 name path rec head p why="" out
  local todo=()
  while IFS=$'\t' read -r name path; do
    rec=$(git -C "$d" ls-tree HEAD -- "$path" 2>/dev/null | awk '$2 == "commit" { print $3 }')
    [ -n "$rec" ] || continue # not recorded in a commit yet
    head=$(git -C "$d/$path" rev-parse -q --verify HEAD) || continue
    [ "$head" != "$rec" ] || continue
    if ! git -C "$d/$path" symbolic-ref -q HEAD >/dev/null; then
      echo "$id: $path: not recorded: it is not on a branch"
      continue
    fi
    if [ -z "$(git -C "$d/$path" branch -r --contains HEAD 2>/dev/null)" ]; then
      echo "$id: $path: not recorded: its head is not on a remote yet"
      continue
    fi
    if ! git -C "$d/$path" merge-base --is-ancestor "$rec" HEAD 2>/dev/null; then
      echo "$id: $path: not recorded: its head does not follow the recorded commit"
      bump_refused=1
      continue
    fi
    todo+=("$path")
  done < <(kept_members "$d")
  [ "${#todo[@]}" -gt 0 ] || return 0
  if ! git -C "$d" symbolic-ref -q HEAD >/dev/null; then
    why="it is not on a branch"
  else
    for p in MERGE_HEAD rebase-merge rebase-apply CHERRY_PICK_HEAD REVERT_HEAD; do
      [ -e "$(git -C "$d" rev-parse --path-format=absolute --git-path "$p")" ] || continue
      case $p in
        MERGE_HEAD) why="it is in the middle of a merge" ;;
        rebase-*) why="it is in the middle of a rebase" ;;
        CHERRY_PICK_HEAD) why="it is in the middle of a cherry-pick" ;;
        REVERT_HEAD) why="it is in the middle of a revert" ;;
      esac
      break
    done
  fi
  if [ -n "$why" ]; then
    echo "$id: not bumped: $why"
    return 0
  fi
  for path in "${todo[@]}"; do
    head=$(git -C "$d/$path" rev-parse --short HEAD)
    if [ "$dry" = true ]; then
      echo "$id: would record $path at $head"
    elif out=$(git -C "$d" commit -q -m "chore: bump $path to $head" -- "$path" 2>&1); then
      echo "$id: recorded $path at $head"
    else
      echo "$id: $path: not recorded: $(grep -m 1 . <<<"$out")"
      bump_refused=1
    fi
  done
}

# Every listed repository directory: those under the root, then the extra ones
# that exist here. Not excluded, and of an owner in `owners` when that list is
# not empty. An extra replaces a repository of the same ID under the root.
repo_dirs() {
  local gitdir
  for gitdir in "$root"/*/*/.git; do
    [ -d "$gitdir" ] || continue # a .git file is a linked worktree: listed by its repository
    local dir=${gitdir%/.git}
    local id=${dir#"$root"/}
    # One jq for the lists, so the cost per repository stays what it was.
    if ! jq -n -e --arg id "$id" --arg owner "${id%%/*}" --argjson ex "$exclude" --argjson ow "$owners" --argjson xt "$extra" \
      '($ex | index($id)) == null and ($ow | length == 0 or index($owner) != null) and ($xt | has($id) | not)' >/dev/null; then
      continue
    fi
    with_nested "$dir"
  done
  [ "$extra" != "{}" ] || return 0
  local xid xdir
  while IFS=$'\t' read -r xid xdir; do
    [ -d "$xdir/.git" ] || continue # not cloned on this host
    if ! jq -n -e --arg id "$xid" --arg owner "${xid%%/*}" --argjson ex "$exclude" --argjson ow "$owners" \
      '($ex | index($id)) == null and ($ow | length == 0 or index($owner) != null)' >/dev/null; then
      continue
    fi
    with_nested "$xdir"
  done < <(jq -r 'to_entries[] | [.key, .value] | @tsv' <<<"$extra")
}

# describe DIR: one JSON object on stdout.
describe() {
  local dir=$1
  local id
  id=$(repo_id "$dir")
  g() { git -C "$dir" --no-optional-locks "$@"; }

  # The repository this one is a submodule of, as its ID (empty for one that is
  # not). Asked of git, not read off the ID: a submodule's path may hold
  # slashes, and with submodules of submodules the ID alone cannot say where
  # the parent ends. One that is not a listed repository (a superproject outside
  # the root, say) does not count as a parent.
  local parent_id="" super
  super=$(g rev-parse --show-superproject-working-tree 2>/dev/null)
  # A local-only member is no submodule, so git knows no superproject: it is
  # the repository just above it whose .gitmodules has it as `[local]`. Only
  # asked of a nested ID (three parts or more): a repository at the top has none.
  if [ -z "$super" ] && [ "$id" != "${id#*/*/}" ]; then
    local up=${dir%/*}
    while [ -n "$up" ] && [ ! -e "$up/.git" ]; do up=${up%/*}; done
    if [ -n "$up" ] && [ -f "$up/.gitmodules" ] && local_paths "$up" | grep -qxF -- "${dir#"$up"/}"; then
      super=$up
    fi
  fi
  if [ -n "$super" ]; then
    parent_id=$(repo_id "$super")
    case $parent_id in /*) parent_id="" ;; esac
  fi

  local branch detached=false
  branch=$(g symbolic-ref --short -q HEAD) || {
    detached=true
    branch=$(g rev-parse --short HEAD 2>/dev/null || echo "?")
  }

  local integration
  integration=$(jq -r --arg id "$id" '.[$id] // empty' <<<"$integration_map")
  if [ -z "$integration" ]; then
    if g show-ref --verify -q refs/heads/main; then integration=main
    elif g show-ref --verify -q refs/heads/master; then integration=master
    else integration=$branch; fi
  fi

  local upstream remote ahead=null behind=null
  upstream=$(g rev-parse --abbrev-ref --symbolic-full-name '@{u}' 2>/dev/null || true)
  remote=$(g remote 2>/dev/null | head -n 1)
  if [ -n "$upstream" ]; then
    local counts
    counts=$(g rev-list --left-right --count "$upstream...HEAD" 2>/dev/null || echo "")
    if [ -n "$counts" ]; then
      behind=${counts%%[[:space:]]*}
      ahead=${counts##*[[:space:]]}
    fi
  fi

  local dirty error=""
  dirty=$(dirty_count "$dir")
  [ "$dirty" != null ] || error=$(dirty_error "$dir")

  # Paths inside .git, absolute: this runs from another directory.
  gitpath() { g rev-parse --path-format=absolute --git-path "$1"; }

  local fetched=null f
  f=$(gitpath FETCH_HEAD)
  [ -e "$f" ] && fetched=$(stat -c %Y "$f")

  local operation=null p
  for p in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD BISECT_LOG; do
    [ -e "$(gitpath "$p")" ] && operation=\"${p%%_*}\" && break
  done
  if [ "$operation" = null ]; then
    for p in rebase-merge rebase-apply; do
      [ -d "$(gitpath "$p")" ] && operation='"REBASE"' && break
    done
  fi
  operation=${operation,,}

  # Local branches: name, upstream, track ("[gone]" when the upstream is gone).
  local merged
  merged=$(g branch --format='%(refname:short)' --merged "$integration" 2>/dev/null || true)
  local branches
  branches=$(
    g for-each-ref refs/heads --format='%(refname:short)%09%(upstream:short)%09%(upstream:track)' |
      while IFS=$'\t' read -r name up track; do
        local n_ahead is_merged=false
        n_ahead=$(g rev-list --count "$integration..$name" 2>/dev/null || echo 0)
        # Against its own upstream, for push and pull; null without one (or gone).
        up_ahead=null
        up_behind=null
        if [ -n "$up" ] && uc=$(g rev-list --left-right --count "$up...$name" 2>/dev/null); then
          up_behind=${uc%%[[:space:]]*}
          up_ahead=${uc##*[[:space:]]}
        fi
        grep -qx -- "$name" <<<"$merged" && is_merged=true
        jq -n -c --arg name "$name" --arg up "$up" --arg track "$track" --argjson ahead "$n_ahead" \
          --argjson upAhead "$up_ahead" --argjson upBehind "$up_behind" \
          --argjson merged "$is_merged" --arg head "$branch" --arg integration "$integration" '{
            name: $name,
            upstream: (if $up == "" then null else $up end),
            gone: ($track | test("gone")),
            ahead: $ahead,
            aheadUpstream: $upAhead,
            behindUpstream: $upBehind,
            merged: $merged,
            head: ($name == $head),
            integration: ($name == $integration)
          }'
      done | jq -s '.'
  )

  # Worktrees, the main one first; a linked worktree's own changed paths too.
  # git always lists the main worktree first, but in a submodule with an
  # absorbed git directory it names that directory (.git/modules/...) as the
  # main worktree's path, so the first is taken as the main one, at DIR.
  local worktrees
  worktrees=$(
    g worktree list --porcelain | awk -v RS= -F'\n' '{
      path=""; br=""; det="false"; bare="false"
      for (i = 1; i <= NF; i++) {
        if ($i ~ /^worktree /) path = substr($i, 10)
        else if ($i ~ /^branch /) { br = substr($i, 8); sub(/^refs\/heads\//, "", br) }
        else if ($i == "detached") det = "true"
        else if ($i == "bare") bare = "true"
      }
      print NR "\t" path "\t" br "\t" det
    }' |
      while IFS=$'\t' read -r n path wbranch wdet; do
        local wdirty=null main=false
        if [ "$n" = 1 ]; then
          main=true
          path=$dir
        fi
        if [ "$main" = false ] && [ -d "$path" ]; then
          wdirty=$(dirty_count "$path")
        fi
        jq -n -c --arg path "$path" --arg branch "$wbranch" --argjson detached "$wdet" \
          --argjson main "$main" --argjson dirty "$wdirty" --argjson exists "$([ -d "$path" ] && echo true || echo false)" \
          '{path: $path, branch: (if $branch == "" then null else $branch end), detached: $detached, main: $main, dirty: $dirty, exists: $exists}'
      done | jq -s '.'
  )

  jq -n -c \
    --arg id "$id" --arg parent "$parent_id" --arg path "$dir" --arg branch "$branch" --argjson detached "$detached" \
    --arg integration "$integration" --arg upstream "$upstream" --arg remote "$remote" \
    --argjson ahead "$ahead" --argjson behind "$behind" --argjson dirty "$dirty" --arg error "$error" \
    --argjson fetched "$fetched" --argjson operation "$operation" \
    --argjson branches "$branches" --argjson worktrees "$worktrees" '{
      id: $id,
      owner: ($id | split("/")[0]),
      name: ($id | split("/")[1:] | join("/")),
      parent: (if $parent == "" then null else $parent end),
      path: $path,
      branch: $branch,
      detached: $detached,
      integration: $integration,
      upstream: (if $upstream == "" then null else $upstream end),
      remote: (if $remote == "" then null else $remote end),
      ahead: $ahead,
      behind: $behind,
      dirty: $dirty,
      error: (if $error == "" then null else $error end),
      operation: $operation,
      fetched: $fetched,
      branches: $branches,
      unmerged: ($branches | map(select(.merged | not)) | length),
      worktrees: $worktrees
    }'
}

status_json() {
  local tmp
  tmp=$(mktemp -d)
  trap 'rm -rf "$tmp"' RETURN
  local i=0 dir
  while IFS= read -r dir; do
    describe "$dir" >"$tmp/$i.json" &
    i=$((i + 1))
  done < <(repo_dirs)
  wait
  if [ "$i" -eq 0 ]; then
    jq -n --arg root "$root" '{root: $root, generated: now | floor, repos: []}'
  else
    jq -s --arg root "$root" '{root: $root, generated: (now | floor), repos: sort_by(.id)}' "$tmp"/*.json
  fi
}

status_table() {
  status_json | jq -r '
    def num: if . == null then "-" else tostring end;
    .repos[] |
    [ .id,
      (.branch + (if .detached then " (detached)" else "" end)),
      (if .upstream == null then "no upstream" else "+" + (.ahead|num) + " -" + (.behind|num) end),
      (if .error then "! git failed: " + .error elif .dirty > 0 then (.dirty|tostring) + " changed" else "clean" end),
      (if .unmerged > 0 then (.unmerged|tostring) + " unmerged" else "" end),
      (if (.worktrees|length) > 2 then ((.worktrees|length) - 1 | tostring) + " worktrees"
       elif (.worktrees|length) == 2 then "1 worktree" else "" end),
      (if .operation then "in " + .operation else "" end)
    ] | @tsv' | column -t -s $'\t'
}

cmd=${1:-}
case $cmd in
  "" | status) status_table ;;
  --json | json) status_json ;;
  fetch)
    shift
    failed=0
    chosen_dirs "$@"
    for dir in "${dirs[@]}"; do
      id=$(repo_id "$dir")
      if [ -z "$(git -C "$dir" remote)" ]; then
        echo "$id: no remote"
        continue
      fi
      # --no-recurse-submodules here and in every fetch and pull below: repos
      # visits each nested repository itself. Left to itself, git follows new
      # pins into the submodules, and from a submodule's submodule on it finds
      # only the absorbed layout: a member kept like a clone (its .git a
      # directory) at that depth fails the whole fetch ("Could not access
      # submodule").
      if out=$(timeout 60 git -C "$dir" fetch --prune --quiet --no-recurse-submodules 2>&1); then
        echo "$id: fetched"
      else
        echo "$id: failed: $(head -n 1 <<<"$out")"
        failed=1
      fi
    done
    [ "$failed" -eq 0 ] || exit 3
    ;;
  pull)
    # One line per repository, "ID: what happened": "pulled N", "up to date",
    # "not pulled: why" (the ones the menu marks), or "no remote", "no
    # upstream", "detached" (nothing to pull). Fast-forward only, never a
    # merge or a rebase; git itself decides whether local changes are in the
    # way (only those the pull would touch are). Exit 3 if any was not pulled.
    shift
    refused=0
    chosen_dirs "$@"
    for dir in "${dirs[@]}"; do
      id=$(repo_id "$dir")
      if [ -z "$(git -C "$dir" remote)" ]; then
        echo "$id: no remote"
        continue
      fi
      if ! git -C "$dir" symbolic-ref -q HEAD >/dev/null; then
        echo "$id: detached"
        continue
      fi
      if ! git -C "$dir" rev-parse -q --verify '@{u}' >/dev/null 2>&1; then
        echo "$id: no upstream"
        continue
      fi
      before=$(git -C "$dir" rev-parse HEAD)
      if out=$(timeout 120 git -C "$dir" pull --ff-only --quiet --no-recurse-submodules 2>&1); then
        n=$(git -C "$dir" rev-list --count "$before..HEAD")
        if [ "$n" -eq 0 ]; then echo "$id: up to date"; else echo "$id: pulled $n"; fi
      else
        case $out in
          *"would be overwritten"*) why="local changes are in the way" ;;
          *"Not possible to fast-forward"* | *"not possible to fast-forward"*) why="diverged from its upstream" ;;
          *) why=$(grep -m 1 -E '^(fatal|error): ' <<<"$out" | sed -E 's/^(fatal|error): //')
             [ -n "$why" ] || why=$(grep -m 1 . <<<"$out") ;;
        esac
        echo "$id: not pulled: ${why:-git exited with an error}"
        refused=1
      fi
    done
    [ "$refused" -eq 0 ] || exit 3
    ;;
  push)
    # Every local branch whose upstream is a branch of the same name on a
    # remote, and which has commits the upstream lacks. Never forced, so the
    # remote can never lose a commit: git refuses anything that is not a
    # fast-forward of what it has.
    #
    # A branch that has diverged (the remote has commits it lacks too) is
    # merged first, but only when the merge is clean, and without touching
    # any working tree until it is known to be: `git merge-tree --write-tree`
    # computes it in memory and exits 1 on any conflict (content,
    # modify/delete, rename), and then nothing changes. A clean merge is
    # committed (both parents kept, so no commit of either side is dropped)
    # and the branch moved to it by a fast-forward: `git merge --ff-only` in
    # the worktree that has it checked out (git refuses if a local change is
    # in the way), or `git branch -f` otherwise (git refuses a branch that a
    # worktree, a rebase or a bisect is using). Never `-X ours`/`-X theirs`,
    # which settle a conflict by dropping one side.
    #
    # One line per branch that had something to push, "ID: BRANCH: pushed N",
    # "ID: BRANCH: merged R/B, pushed N" or "ID: BRANCH: [merged R/B, ]not
    # pushed: why", and per repository "ID: nothing to push", "ID: no remote"
    # or "ID: not pushed: fetch failed: why". Exit 3 if any was not pushed.
    #
    # Nested repositories go before their superproject, and a superproject in
    # `nested` is pushed with `--recurse-submodules=check`: git refuses the
    # push if a commit in it pins a submodule commit that no remote of that
    # submodule has (say, the submodule's own push was just refused), so the
    # remote never gets a pin it cannot resolve. A clone set to
    # `push.recurseSubmodules=on-demand` keeps that instead: git then pushes
    # the submodule itself first, and refuses the same way if it cannot.
    #
    # With `bump` on (see the header), each repository first records the
    # members kept like clones that were pushed earlier in the same loop, and
    # that bump commit is then pushed with the rest.
    shift
    while [ $# -gt 0 ]; do
      case $1 in
        --bump) bump=true ;;
        --no-bump) bump=false ;;
        --only) only=true ;;
        --) shift && break ;;
        -*) usage ;;
        *) break ;;
      esac
      shift
    done
    refused=0
    chosen_dirs "$@"
    children_first
    first_error() { # the first error line of git's output
      local why
      why=$(grep -m 1 -E '^(fatal|error|remote): ' <<<"$1" | sed -E 's/^(fatal|error|remote): //')
      [ -n "$why" ] || why=$(grep -m 1 '\[rejected\]\|\[remote rejected\]' <<<"$1" | sed -E 's/^ *! *//')
      [ -n "$why" ] || why=$(grep -m 1 . <<<"$1")
      printf '%s' "${why:-git exited with an error}"
    }
    for dir in "${dirs[@]}"; do
      id=$(repo_id "$dir")
      if [ -z "$(git -C "$dir" remote)" ]; then
        echo "$id: no remote"
        continue
      fi
      # The remote's state now, not the last fetch's, to know what diverged.
      if ! out=$(timeout 60 git -C "$dir" fetch --all --prune --quiet --no-recurse-submodules 2>&1); then
        echo "$id: not pushed: fetch failed: $(first_error "$out")"
        refused=1
        continue
      fi
      # After the fetch, so that what is to be pushed is worked out with the
      # bump commits in it.
      if [ "$bump" = true ]; then
        bump_refused=0
        bump_group "$dir" "$id" false
        [ "$bump_refused" -eq 0 ] || refused=1
      fi
      any=0
      recurse=()
      if is_nested "$id" && [ "$(git -C "$dir" config push.recurseSubmodules)" != on-demand ]; then
        recurse=(--recurse-submodules=check)
      fi
      while IFS=$'\t' read -r b upref remote remoteref; do
        case $upref in refs/remotes/*) ;; *) continue ;; esac # no upstream, or a local one
        git -C "$dir" rev-parse -q --verify "$upref" >/dev/null || continue # gone
        up=${upref#refs/remotes/}
        ahead=$(git -C "$dir" rev-list --count "$upref..refs/heads/$b")
        [ "$ahead" -gt 0 ] || continue
        any=1
        if [ "$remoteref" != "refs/heads/$b" ]; then
          echo "$id: $b: not pushed: its upstream $up has another name (push it by hand)"
          refused=1
          continue
        fi
        merged=""
        behind=$(git -C "$dir" rev-list --count "refs/heads/$b..$upref")
        if [ "$behind" -gt 0 ]; then
          old=$(git -C "$dir" rev-parse "refs/heads/$b")
          theirs=$(git -C "$dir" rev-parse "$upref")
          out=$(git -C "$dir" merge-tree --write-tree --name-only --no-messages "$old" "$theirs" 2>&1)
          case $? in
            0) ;;
            1)
              n=$(tail -n +2 <<<"$out" | grep -c .)
              echo "$id: $b: not pushed: diverged from $up, and merging it conflicts in $n file(s)"
              refused=1
              continue
              ;;
            *)
              echo "$id: $b: not pushed: the merge failed: $(first_error "$out")"
              refused=1
              continue
              ;;
          esac
          tree=$(head -n 1 <<<"$out")
          if ! commit=$(git -C "$dir" commit-tree "$tree" -p "$old" -p "$theirs" \
            -m "Merge remote-tracking branch '$up' into $b" 2>&1); then
            echo "$id: $b: not pushed: the merge commit failed: $(first_error "$commit")"
            refused=1
            continue
          fi
          # The worktree that has the branch checked out, if any.
          wt=$(git -C "$dir" worktree list --porcelain | awk -v ref="refs/heads/$b" '
            /^worktree / { path = substr($0, 10) }
            $0 == "branch " ref { print path; exit }')
          if [ -n "$wt" ]; then
            out=$(git -C "$wt" merge --ff-only --quiet "$commit" 2>&1)
          else
            out=$(git -C "$dir" branch -f -- "$b" "$commit" 2>&1)
          fi
          # shellcheck disable=SC2181 # the status of whichever ran
          if [ $? -ne 0 ]; then
            case $out in
              *"would be overwritten"*) why="local changes are in the way" ;;
              *) why=$(first_error "$out") ;;
            esac
            echo "$id: $b: not pushed: diverged from $up; it merges cleanly, but $why"
            refused=1
            continue
          fi
          merged="merged $up, "
          ahead=$(git -C "$dir" rev-list --count "$upref..refs/heads/$b")
        fi
        if out=$(timeout 120 git -C "$dir" push --quiet "${recurse[@]}" "$remote" "refs/heads/$b:$remoteref" 2>&1); then
          echo "$id: $b: ${merged}pushed $ahead"
        else
          case $out in
            *"found on any remote"*)
              subs=$(awk '/found on any remote/ { on = 1; next } on && /^  [^ ]/ { sub(/^ +/, ""); printf "%s%s", sep, $0; sep = ", " } on && /^$/ { exit }' <<<"$out")
              why="it pins commits of ${subs:-a submodule} that are on no remote (push those first)"
              ;;
            *) why=$(first_error "$out") ;;
          esac
          echo "$id: $b: ${merged}not pushed: $why"
          refused=1
        fi
      done < <(git -C "$dir" for-each-ref refs/heads \
        --format='%(refname:short)%09%(upstream)%09%(upstream:remotename)%09%(upstream:remoteref)')
      [ "$any" -eq 1 ] || echo "$id: nothing to push"
    done
    [ "$refused" -eq 0 ] || exit 3
    ;;
  bump)
    # See the header: one level of recording per group, children first.
    shift
    dry=false
    while [ $# -gt 0 ]; do
      case $1 in
        -n | --dry-run) dry=true ;;
        --only) only=true ;;
        --) shift && break ;;
        -*) usage ;;
        *) break ;;
      esac
      shift
    done
    bump_refused=0
    chosen_dirs "$@"
    children_first
    for dir in "${dirs[@]}"; do
      bump_group "$dir" "$(repo_id "$dir")" "$dry"
    done
    [ "$bump_refused" -eq 0 ] || exit 3
    ;;
  branch-delete)
    [ $# -eq 3 ] || usage
    dir=$(repo_dir "$2")
    git -C "$dir" branch -d -- "$3" 2>&1 || exit 3
    ;;
  worktree-remove)
    [ $# -eq 3 ] || usage
    dir=$(repo_dir "$2")
    git -C "$dir" worktree remove -- "$3" 2>&1 || exit 3
    ;;
  branch-publish)
    [ $# -eq 3 ] || usage
    dir=$(repo_dir "$2")
    remote=$(git -C "$dir" remote | head -n 1)
    [ -n "$remote" ] || {
      echo "$2: no remote"
      exit 3
    }
    timeout 120 git -C "$dir" push -u "$remote" "$3" 2>&1 || exit 3
    ;;
  branch-push)
    [ $# -eq 3 ] || usage
    dir=$(repo_dir "$2")
    up=$(git -C "$dir" rev-parse --abbrev-ref --symbolic-full-name "$3@{u}" 2>/dev/null) || {
      echo "$3: no upstream (publish it first)"
      exit 3
    }
    timeout 120 git -C "$dir" push "${up%%/*}" "$3:${up#*/}" 2>&1 || exit 3
    ;;
  branch-pull)
    [ $# -eq 3 ] || usage
    dir=$(repo_dir "$2")
    [ "$(git -C "$dir" symbolic-ref --short -q HEAD)" = "$3" ] || {
      echo "$3 is not checked out"
      exit 3
    }
    timeout 120 git -C "$dir" pull --ff-only --no-recurse-submodules 2>&1 || exit 3
    ;;
  branch-switch)
    [ $# -eq 3 ] || usage
    dir=$(repo_dir "$2")
    n=$(dirty_count "$dir")
    [ "$n" != null ] || {
      echo "$2: git cannot read it: $(dirty_error "$dir")"
      exit 3
    }
    [ "$n" -eq 0 ] || {
      echo "$2 has uncommitted changes"
      exit 3
    }
    git -C "$dir" switch "$3" 2>&1 || exit 3
    ;;
  worktree-prune)
    [ $# -eq 2 ] || usage
    dir=$(repo_dir "$2")
    git -C "$dir" worktree prune 2>&1 || exit 3
    ;;
  path)
    [ $# -eq 2 ] || usage
    repo_dir "$2"
    ;;
  where)
    # For `group`, which finds the clone a reference points at this way. A
    # repository's key is the last two parts of its origin's url, as `group`
    # names groups. Exit 2 when none of the keys is found.
    shift
    [ $# -gt 0 ] || usage
    found=0
    while IFS= read -r dir; do
      url=$(git -C "$dir" config --get remote.origin.url 2>/dev/null) || continue
      key=$(sed -E 's#(\.git)?/*$##' <<<"$url" | awk -F'[/:]' 'NF >= 2 { print $(NF - 1) "/" $NF }')
      for want in "$@"; do
        if [ "${key,,}" = "${want,,}" ]; then # GitHub names ignore case
          printf '%s\t%s\n' "$(repo_id "$dir")" "$dir"
          found=1
        fi
      done
    done < <(repo_dirs)
    [ "$found" -eq 1 ] || exit 2
    ;;
  help | -h | --help) usage ;;
  *)
    echo "repos: unknown command $cmd" >&2
    usage
    ;;
esac
