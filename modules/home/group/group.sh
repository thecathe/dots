#!/usr/bin/env bash
# group: a repository that gathers other repositories as submodules, seen as a
# tree, and the choice of which of its members this machine carries. Written
# for groups kept the way `latex-papers` is: every member a repository of its
# own, cloned in place (its .git a directory), left on its branch, and recorded
# in .gitmodules with `ignore = all` and `update = none` so that git neither
# shows its commits as changes nor moves it. A group may hold groups.
#
#   group [status] [-r] [--json] [DIR]   the group at DIR (default: the repository you are in),
#                                        its members, and with -r theirs
#   group select NAME...                 carry these members here (submodule.NAME.active = true)
#   group deselect NAME...               do not carry them (submodule.NAME.active = false);
#                                        a checkout that is there stays
#   group sync [-r] [DIR]                clone every selected member that is not here,
#                                        in place, and put a detached one back on its branch
#
# NAME is a member's path in its group, or its name in .gitmodules; through a
# group that is itself a member it is a path of paths (`papers/survey-beam`),
# the groups on the way having to be checked out. Run from inside a group or
# give -C DIR first.
#
# The choice is git's own: `submodule.<name>.active` in the group's own
# .git/config, per clone, which `git submodule init`, `git clone
# --recurse-submodules=<pathspec>` and `git submodule status` already honour.
# A member counts as selected the way git decides it: its own `active`, else
# the `submodule.active` pathspecs, else a url recorded by `git submodule
# init`. `group` never deletes a checkout and never pushes; `repos` does the
# pulling and pushing, in the right order.
#
# Exit codes: 0 done, 1 something was refused or failed (each said why), 2 a
# group or member was not found, 64 bad usage.

set +o errexit +o pipefail
set -u

# Never block on a prompt: a clone from a script has no terminal to answer it.
export GIT_TERMINAL_PROMPT=0
export GIT_SSH_COMMAND=${GIT_SSH_COMMAND:-"ssh -o BatchMode=yes"}

usage() {
  cat >&2 <<'EOF'
usage: group [-C DIR] [status] [-r] [--json]   the group's members, with -r theirs
       group [-C DIR] select NAME...           carry these members here
       group [-C DIR] deselect NAME...         do not carry them (nothing is deleted)
       group [-C DIR] sync [-r]                clone every selected member that is not here
NAME is a member's path, or its name in .gitmodules; `papers/survey-beam` goes through the member `papers`.
EOF
  exit 64
}

die() { # die CODE MESSAGE
  echo "group: $2" >&2
  exit "$1"
}

# members GROUPDIR: "name<TAB>path" for each member in .gitmodules.
members() {
  git -C "$1" config -f .gitmodules --get-regexp '^submodule\..*\.path$' 2>/dev/null |
    sed -E 's/^submodule\.(.*)\.path (.*)$/\1\t\2/'
}
gm() { git -C "$1" config -f .gitmodules --get "submodule.$2.$3" 2>/dev/null; } # gm GROUPDIR NAME KEY
is_group() { [ -f "$1/.gitmodules" ] && [ -n "$(members "$1")" ]; }
present() { [ -e "$1/.git" ]; } # present DIR: a repository is checked out there

# is_active GROUPDIR NAME PATH: whether git counts the member as selected: its
# own `active`, else the `submodule.active` pathspecs (which then decide alone),
# else a url in the group's config.
is_active() {
  local gd=$1 name=$2 path=$3 v spec specs
  if v=$(git -C "$gd" config --type=bool --get "submodule.$name.active" 2>/dev/null); then
    [ "$v" = true ]
    return
  fi
  specs=$(git -C "$gd" config --get-all submodule.active 2>/dev/null)
  if [ -n "$specs" ]; then
    while IFS= read -r spec; do
      # A pathspec is matched against the recorded links, as git does.
      if git -C "$gd" ls-files --stage -- "$spec" 2>/dev/null | awk -v p="$path" '
        $1 == "160000" { sub(/^[^\t]*\t/, ""); if ($0 == p) found = 1 } END { exit !found }'; then
        return 0
      fi
    done <<<"$specs"
    return 1
  fi
  git -C "$gd" config --get "submodule.$name.url" >/dev/null 2>&1
}

# resolve_dir DIR: the directory of the group to work on: DIR, or the
# repository the shell is in.
top=""
resolve_top() {
  local d=${1:-.}
  top=$(git -C "$d" rev-parse --show-toplevel 2>/dev/null) || die 2 "$d is not in a git repository"
  [ -f "$top/.gitmodules" ] || die 2 "$top has no .gitmodules: it is not a group"
}

# member_json GROUPDIR NAME PATH RECURSIVE: one member, as JSON.
member_json() {
  local gd=$1 name=$2 path=$3 rec=$4 dir url branch ignore update
  dir=$gd/$path
  url=$(gm "$gd" "$name" url || true)
  branch=$(gm "$gd" "$name" branch || true)
  ignore=$(gm "$gd" "$name" ignore || true)
  update=$(gm "$gd" "$name" update || true)
  local selected=false here=false
  is_active "$gd" "$name" "$path" && selected=true
  present "$dir" && here=true
  local state
  if [ "$selected" = true ] && [ "$here" = true ]; then
    state="here"
  elif [ "$selected" = true ]; then
    state="to clone"
  elif [ "$here" = true ]; then
    state="here, not selected"
  else
    state="off"
  fi
  local head="" detached=false dirty=0 ahead=null behind=null counts sub=null isgroup=false
  if [ "$here" = true ]; then
    head=$(git -C "$dir" symbolic-ref --short -q HEAD) || {
      detached=true
      head=$(git -C "$dir" rev-parse --short HEAD 2>/dev/null || echo "?")
    }
    dirty=$(git -C "$dir" --no-optional-locks status --porcelain 2>/dev/null | grep -c . || true)
    if counts=$(git -C "$dir" rev-list --left-right --count '@{u}...HEAD' 2>/dev/null); then
      behind=${counts%%[[:space:]]*}
      ahead=${counts##*[[:space:]]}
    fi
    if is_group "$dir"; then
      isgroup=true
      if [ "$rec" = true ]; then
        sub=$(members_json "$dir" "$rec")
      fi
    fi
  fi
  jq -n -c --arg name "$name" --arg path "$path" --arg url "$url" --arg branch "$branch" \
    --arg ignore "$ignore" --arg update "$update" --arg state "$state" --arg head "$head" \
    --argjson selected "$selected" --argjson here "$here" --argjson detached "$detached" \
    --argjson dirty "$dirty" --argjson ahead "$ahead" --argjson behind "$behind" \
    --argjson isgroup "$isgroup" --argjson members "$sub" '{
      name: $name, path: $path,
      url: (if $url == "" then null else $url end),
      branch: (if $branch == "" then null else $branch end),
      selected: $selected, present: $here, state: $state,
      kept: ($ignore == "all" and $update == "none"),
      head: (if $here then $head else null end),
      detached: $detached, dirty: $dirty,
      ahead: $ahead, behind: $behind,
      group: $isgroup, members: $members
    }'
}

# members_json GROUPDIR RECURSIVE: the members of a group, as a JSON array.
members_json() {
  local name path
  while IFS=$'\t' read -r name path; do
    [ -n "$name" ] || continue
    member_json "$1" "$name" "$path" "$2"
  done < <(members "$1") | jq -s -c 'sort_by(.path)'
}

status_cmd() {
  local rec=false json=false dir=""
  while [ $# -gt 0 ]; do
    case $1 in
      -r | --recursive) rec=true ;;
      --json) json=true ;;
      -*) usage ;;
      *) [ -z "$dir" ] || usage; dir=$1 ;;
    esac
    shift
  done
  resolve_top "${dir:-$start}"
  local tree head
  head=$(git -C "$top" symbolic-ref --short -q HEAD || git -C "$top" rev-parse --short HEAD)
  tree=$(jq -n -c --arg path "$top" --arg head "$head" --argjson members "$(members_json "$top" "$rec")" \
    '{path: $path, head: $head, members: $members}')
  if [ "$json" = true ]; then
    jq . <<<"$tree"
    return
  fi
  printf '%s  (%s)\n' "$top" "$head"
  # One row per member, indented by depth; the groups among them say so, and
  # `-r` is what opens them.
  jq -r '
    def notes: [
      (if .kept then empty else "not kept as a clone here (needs ignore = all, update = none)" end),
      (if .detached then "detached" else empty end),
      (if .group and .members == null then "a group (-r to open)" else empty end)
    ] | join("; ");
    def rows($d):
      .members[]? | (
        [ (("  " * $d) + .name), .state,
          (.head // "-"),
          (if .present then (if .dirty > 0 then "\(.dirty) changed" else "clean" end) else "-" end),
          (if .ahead == null then (if .present then "no upstream" else "-" end) else "+\(.ahead) -\(.behind)" end),
          notes ] | @tsv ),
        ( rows($d + 1) );
    rows(1)' <<<"$tree" | column -t -s $'\t'
}

# find_member GROUPDIR ARG: set `fm_dir` (the group that directly holds it),
# `fm_name`, `fm_path`; return 1 if there is none. ARG is a member's path or
# name; one that goes through a member that is a group (`papers/leaf`) is
# resolved in that group, which has to be checked out.
find_member() {
  local gd=$1 arg=${2%/} name path
  while IFS=$'\t' read -r name path; do
    if [ "$arg" = "$path" ] || [ "$arg" = "$name" ]; then
      fm_dir=$gd fm_name=$name fm_path=$path
      return 0
    fi
  done < <(members "$gd")
  while IFS=$'\t' read -r name path; do
    case $arg in
      "$path"/*)
        if present "$gd/$path" && is_group "$gd/$path"; then
          find_member "$gd/$path" "${arg#"$path"/}" && return 0
        else
          echo "group: $path is not checked out (or is not a group): cannot reach ${arg#"$path"/} through it" >&2
          return 2
        fi
        ;;
    esac
  done < <(members "$gd")
  return 1
}

choose_cmd() { # choose_cmd true|false NAME...
  local value=$1 arg rc=0 r
  shift
  [ $# -gt 0 ] || usage
  resolve_top "$start"
  for arg in "$@"; do
    find_member "$top" "$arg"
    r=$?
    if [ "$r" -ne 0 ]; then
      [ "$r" -eq 2 ] || echo "group: no member of $top is called $arg" >&2
      rc=2
      continue
    fi
    git -C "$fm_dir" config "submodule.$fm_name.active" "$value"
    if [ "$value" = true ]; then
      if present "$fm_dir/$fm_path"; then
        echo "$arg: selected (already here)"
      else
        echo "$arg: selected; group sync clones it"
      fi
    elif present "$fm_dir/$fm_path"; then
      echo "$arg: not selected; its checkout is still there (nothing is deleted)"
    else
      echo "$arg: not selected"
    fi
  done
  return "$rc"
}

# sync_group GROUPDIR RECURSIVE PREFIX: clone each selected member that is not
# here, in place, then make sure it is on its branch. Says one line per member
# that needed something. Returns 1 if any was refused or failed.
sync_group() {
  local gd=$1 rec=$2 prefix=$3 rc=0 name path dir url branch
  while IFS=$'\t' read -r name path; do
    [ -n "$name" ] || continue
    dir=$gd/$path
    if ! is_active "$gd" "$name" "$path"; then
      if present "$dir"; then
        echo "$prefix$path: here but not selected (group select $prefix$path keeps it, or remove the checkout)"
      fi
      continue
    fi
    branch=$(gm "$gd" "$name" branch || true)
    if ! present "$dir"; then
      if [ -d "$dir" ] && [ -n "$(ls -A "$dir")" ]; then
        echo "$prefix$path: not cloned: $dir exists and is not empty"
        rc=1
        continue
      fi
      # The url as git resolves it (a relative one against the group's remote),
      # registered by init, which also makes the member initialised.
      git -C "$gd" submodule init -q -- "$path" 2>/dev/null
      url=$(git -C "$gd" config --get "submodule.$name.url" || gm "$gd" "$name" url || true)
      if [ -z "$url" ]; then
        echo "$prefix$path: not cloned: no url in .gitmodules"
        rc=1
        continue
      fi
      [ -d "$dir" ] && rmdir "$dir"
      if ! git clone -q ${branch:+--branch "$branch"} -- "$url" "$dir"; then
        echo "$prefix$path: not cloned (see git's message above)"
        mkdir -p "$dir" # as git leaves the path of a member that is not here
        rc=1
        continue
      fi
      echo "$prefix$path: cloned on $(git -C "$dir" symbolic-ref --short -q HEAD || echo "a detached commit")"
    elif ! git -C "$gd" config --get "submodule.$name.url" >/dev/null 2>&1; then
      git -C "$gd" submodule init -q -- "$path" 2>/dev/null
      echo "$prefix$path: initialised"
    fi
    if ! git -C "$dir" symbolic-ref -q HEAD >/dev/null; then
      # Detached (git submodule update, or a clone --recurse-submodules): back onto
      # the branch, but only if the branch already has this commit.
      local b=$branch
      [ -n "$b" ] || b=$(git -C "$dir" symbolic-ref --short -q refs/remotes/origin/HEAD 2>/dev/null | sed 's|^origin/||')
      git -C "$dir" fetch -q origin ${b:+"$b"} 2>/dev/null || true
      if [ -n "$b" ] && git -C "$dir" merge-base --is-ancestor HEAD "origin/$b" 2>/dev/null &&
        git -C "$dir" switch -q "$b" 2>/dev/null && git -C "$dir" merge -q --ff-only "origin/$b"; then
        echo "$prefix$path: was detached, now on $b"
      else
        echo "$prefix$path: detached, and its branch does not contain its commit: left alone"
        rc=1
      fi
    fi
    if [ "$rec" = true ] && is_group "$dir"; then
      sync_group "$dir" "$rec" "$prefix$path/" || rc=1
    fi
  done < <(members "$gd")
  return "$rc"
}

sync_cmd() {
  local rec=false dir=""
  while [ $# -gt 0 ]; do
    case $1 in
      -r | --recursive) rec=true ;;
      -*) usage ;;
      *) [ -z "$dir" ] || usage; dir=$1 ;;
    esac
    shift
  done
  resolve_top "${dir:-$start}"
  sync_group "$top" "$rec" ""
}

start=.
if [ "${1:-}" = -C ]; then
  [ $# -ge 2 ] || usage
  start=$2
  shift 2
fi

cmd=${1:-status}
case $cmd in
  status)
    shift
    status_cmd "$@"
    ;;
  -r | --recursive | --json)
    status_cmd "$@"
    ;;
  select)
    shift
    choose_cmd true "$@"
    ;;
  deselect)
    shift
    choose_cmd false "$@"
    ;;
  sync)
    shift
    sync_cmd "$@"
    ;;
  -h | --help | help) usage ;;
  *) usage ;;
esac
