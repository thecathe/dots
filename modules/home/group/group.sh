#!/usr/bin/env bash
# group: a repository that gathers other repositories as submodules, seen as a
# tree, and the choice of which of its members this machine carries. Written
# for groups kept the way `latex-papers` is: every member a repository of its
# own, cloned in place (its .git a directory), left on its branch, and recorded
# in .gitmodules with `ignore = all` and `update = none` so that git neither
# shows its commits as changes nor moves it. A group may hold groups.
#
#   group [status] [-r] [-a] [--json] [DIR]
#                                        the group at DIR (default: the repository you are in),
#                                        its members, and with -r theirs; with -a the pins of
#                                        members not here too, from their remotes
#   group select NAME...                 carry these members here (submodule.NAME.active = true)
#   group deselect NAME...               do not carry them (submodule.NAME.active = false);
#                                        a checkout that is there stays
#   group sync [-r] [DIR]                clone every selected member that is not here,
#                                        in place, and put a detached one back on its branch
#   group record [-r] [DIR]              write what this machine carries into the store
#   group hosts [DIR]                    what each host in the store carries in this group
#
# The store (GROUP_STORE, `dots.group.store`) is a directory, in practice a
# private repository (the hosts flake, whose Nix never reads the file), that
# keeps each host's choice: one file per host, at GROUP_STORE_FILE in it
# (`dots.group.storeFile`, `{host}` standing for the host's name; by default
# hosts/{host}.conf), in git-config syntax,
#
#     [group "thecathe/latex"]
#         carry = papers
#
# so that a new clone, or a reinstalled machine, gets its choice back, and the
# other hosts' choices can be read. A group is named by the owner and name in
# its origin's url (its path under $HOME without one). A host writes only its
# own file, so two hosts never conflict: `select` and `deselect` change git's
# state and this file together and commit the file alone (`repos push`
# publishes it; a store on no branch, or in the middle of a merge or a rebase,
# is written but not committed, and says so); `sync` makes git's state what the file says for every group it
# has a section for (the file wins) and leaves the others as they are; `status`
# says where the two differ; `record` writes git's state to the file. Without a
# store, `group` works from git's state alone.
#
# Pins: a group records the exact commit of each member (its pin), and with
# members kept like clones git never shows that the member has moved on. So
# `status` compares the two for each kept member checked out here, and says
# when the pin is out of date (`repos push`, with dots.repos.bump, records the
# pushed head), the clone is behind it, or the two diverged. A member this
# machine does not carry is not mentioned unless `-a` (`--all`) asks its remote
# for the head of its branch (the `branch` in .gitmodules, else HEAD); a remote
# that cannot be reached says so. The JSON has a `pin` per kept member.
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

# The store and this host's name; GROUP_DEFAULT_* are what the package was built
# with, GROUP_* in the environment override them.
store=${GROUP_STORE:-${GROUP_DEFAULT_STORE:-}}
store_file=${GROUP_STORE_FILE:-${GROUP_DEFAULT_STORE_FILE:-"hosts/{host}.conf"}}
host=${GROUP_HOST:-${GROUP_DEFAULT_HOST:-}}
[ -n "$host" ] || host=$(uname -n)

usage() {
  cat >&2 <<'EOF'
usage: group [-C DIR] [status] [-r] [-a] [--json] the group's members, with -r theirs, with -a every pin
       group [-C DIR] select NAME...           carry these members here
       group [-C DIR] deselect NAME...         do not carry them (nothing is deleted)
       group [-C DIR] sync [-r]                clone every selected member that is not here
       group [-C DIR] record [-r]              write what this machine carries into the store
       group [-C DIR] hosts                    what each host in the store carries in this group
NAME is a member's path, or its name in .gitmodules; `papers/survey-beam` goes through the member `papers`.
The store is GROUP_STORE (dots.group.store), this host's file in it GROUP_STORE_FILE ({host}: the host,
default hosts/{host}.conf); this host is GROUP_HOST, else its hostname.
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

# --- the store: what each host carries, kept apart from git's own state ---------

store_on() { [ -n "$store" ]; }
store_rel() { printf '%s\n' "${store_file//\{host\}/$host}"; } # this host's file, as a path in the store
store_path() { printf '%s/%s\n' "$store" "$(store_rel)"; }

# group_key GROUPDIR: how the store names a group: the owner and name from its
# origin's url, whatever the url's form (the last two parts), else its path under
# $HOME.
group_key() {
  local url k
  url=$(git -C "$1" config --get remote.origin.url 2>/dev/null)
  if [ -n "$url" ]; then
    k=$(sed -E 's#(\.git)?/*$##' <<<"$url" | awk -F'[/:]' 'NF >= 2 { print $(NF - 1) "/" $NF }')
    if [ -n "$k" ]; then
      printf '%s\n' "$k"
      return
    fi
  fi
  printf 'path:%s\n' "${1#"$HOME"/}"
}

# store_carry KEY: the names this host's file says it carries in that group, one
# per line; nothing when there is no store, no file or no section.
store_carry() {
  [ -f "$(store_path)" ] || return 0
  git config -f "$(store_path)" --get-all "group.$1.carry" 2>/dev/null
}

# store_set KEY NAME true|false: in this host's file, carry NAME in group KEY, or
# stop; the section goes with its last name.
store_set() {
  local key=$1 name=$2 value=$3 f
  f=$(store_path)
  mkdir -p "$(dirname "$f")" || return 1
  if [ "$value" = true ]; then
    git config -f "$f" --fixed-value --get-all "group.$key.carry" "$name" >/dev/null 2>&1 ||
      git config -f "$f" --add "group.$key.carry" "$name"
  else
    git config -f "$f" --fixed-value --unset-all "group.$key.carry" "$name" 2>/dev/null
    [ -n "$(git config -f "$f" --get-all "group.$key.carry" 2>/dev/null)" ] ||
      git config -f "$f" --remove-section "group.$key" 2>/dev/null
  fi
  return 0
}

# store_commit MESSAGE: commit this host's file, and only it, when the store is a
# git repository and the file changed. The store may have work of its own going
# on (the hosts flake): on no branch, or in the middle of a merge, a rebase, a
# cherry-pick or a revert, the file is left written and uncommitted, and that
# is said.
store_commit() {
  local rel p
  rel=$(store_rel)
  [ -e "$store/.git" ] || return 0
  if ! git -C "$store" symbolic-ref -q HEAD >/dev/null; then
    echo "group: $store is on no branch: $rel is written, not committed" >&2
    return 0
  fi
  for p in MERGE_HEAD rebase-merge rebase-apply CHERRY_PICK_HEAD REVERT_HEAD; do
    if [ -e "$(git -C "$store" rev-parse --path-format=absolute --git-path "$p")" ]; then
      echo "group: $store is in the middle of an operation ($p): $rel is written, not committed" >&2
      return 0
    fi
  done
  git -C "$store" add -- "$rel" 2>/dev/null
  git -C "$store" diff --cached --quiet -- "$rel" && return 0
  git -C "$store" commit -q -m "$1" -- "$rel"
}

# store_note_choice GROUPDIR NAME true|false: after select or deselect, record it.
store_note_choice() {
  store_on || return 0
  local key verb=drop
  key=$(group_key "$1")
  [ "$3" = true ] && verb=carry
  if ! store_set "$key" "$2" "$3"; then
    echo "group: could not write $(store_path)" >&2
    return 1
  fi
  if ! store_commit "chore(groups): $host: $verb $2 in $key"; then
    echo "group: could not commit $(store_path)" >&2
    return 1
  fi
}

# store_apply GROUPDIR PREFIX: when this host's file has a section for the
# group, make git's selection what it says: the members it lists are selected,
# the others are not (the file wins). Says each change, and any name it lists
# that is not a member.
store_apply() {
  store_on || return 0
  local gd=$1 prefix=$2 key carry name path want cur
  key=$(group_key "$gd")
  carry=$(store_carry "$key")
  [ -n "$carry" ] || return 0
  while IFS=$'\t' read -r name path; do
    [ -n "$name" ] || continue
    want=false
    grep -qxF -- "$name" <<<"$carry" && want=true
    cur=false
    is_active "$gd" "$name" "$path" && cur=true
    if [ "$want" != "$cur" ]; then
      git -C "$gd" config "submodule.$name.active" "$want"
      if [ "$want" = true ]; then
        echo "$prefix$path: selected (as the store says)"
      else
        echo "$prefix$path: not selected (as the store says)"
      fi
    fi
  done < <(members "$gd")
  while IFS= read -r name; do
    members "$gd" | cut -f1 | grep -qxF -- "$name" || echo "$prefix$key: the store lists $name, which is not a member"
  done <<<"$carry"
}

# group_store_json GROUPDIR: how the group's selection stands against this
# host's file, as JSON ({key, recorded: names or null, selected, drift}), or null
# when there is no store.
group_store_json() {
  store_on || {
    echo null
    return
  }
  local gd=$1 key carry sel name path has=false
  key=$(group_key "$gd")
  carry=$(store_carry "$key")
  [ -n "$carry" ] && has=true
  sel=$(
    while IFS=$'\t' read -r name path; do
      [ -n "$name" ] && is_active "$gd" "$name" "$path" && echo "$name"
    done < <(members "$gd")
  )
  jq -n -c --arg key "$key" --arg carry "$carry" --arg sel "$sel" --argjson has "$has" '
    def lines: split("\n") | map(select(. != ""));
    ($carry | lines) as $c | ($sel | lines) as $s | {
      key: $key,
      recorded: (if $has then $c else null end),
      selected: $s,
      drift: { notRecorded: ($s - $c), notSelected: ($c - $s) }
    }'
}

# resolve_dir DIR: the directory of the group to work on: DIR, or the
# repository the shell is in.
top=""
resolve_top() {
  local d=${1:-.}
  top=$(git -C "$d" rev-parse --show-toplevel 2>/dev/null) || die 2 "$d is not in a git repository"
  [ -f "$top/.gitmodules" ] || die 2 "$top has no .gitmodules: it is not a group"
}

# remote_url GROUPDIR URL: URL as git would fetch it: one relative to the group
# (`../x.git`) resolved against the group's own origin, as `git submodule` does.
remote_url() {
  local gd=$1 url=$2 base
  case $url in
    ./* | ../*)
      base=$(git -C "$gd" remote get-url origin 2>/dev/null) || base=$gd
      while :; do
        case $url in
          ./*) url=${url#./} ;;
          ../*)
            url=${url#../}
            base=${base%/*}
            ;;
          *) break ;;
        esac
      done
      printf '%s/%s\n' "$base" "$url"
      ;;
    *) printf '%s\n' "$url" ;;
  esac
}

# pin_json GROUPDIR NAME PATH: what the group records for a kept member (its pin)
# against where the member is. A member checked out here is compared with its
# clone: "current", "stale" (the member moved on; `repos push` records it once
# its head is pushed), "behind" (the clone is behind its pin: pull it) or
# "diverged". One that is not here is only compared with `--all`, by asking its
# remote for the head of its branch: "current", "stale", or "unknown" when the
# remote cannot be reached; without `--all`, null. No pin recorded: null.
pin_json() {
  local gd=$1 name=$2 path=$3 dir rec head="" source=null state=null pushed=null url ref
  dir=$gd/$path
  rec=$(git -C "$gd" ls-tree HEAD -- "$path" 2>/dev/null | awk '$2 == "commit" { print $3 }')
  [ -n "$rec" ] || {
    echo null
    return
  }
  if present "$dir"; then
    source='"clone"'
    head=$(git -C "$dir" rev-parse -q --verify HEAD 2>/dev/null)
    if [ -z "$head" ]; then state='"unknown"'
    elif [ "$head" = "$rec" ]; then state='"current"'
    elif git -C "$dir" merge-base --is-ancestor "$rec" "$head" 2>/dev/null; then state='"stale"'
    elif git -C "$dir" merge-base --is-ancestor "$head" "$rec" 2>/dev/null; then state='"behind"'
    else state='"diverged"'; fi
    if [ -n "$head" ]; then
      pushed=false
      [ -n "$(git -C "$dir" branch -r --contains "$head" 2>/dev/null)" ] && pushed=true
    fi
  elif [ "$all" = true ]; then
    source='"remote"'
    url=$(gm "$gd" "$name" url || true)
    ref=$(gm "$gd" "$name" branch || true)
    ref=${ref:+refs/heads/$ref}
    if [ -n "$url" ]; then
      url=$(remote_url "$gd" "$url")
      head=$(timeout 30 git ls-remote "$url" "${ref:-HEAD}" 2>/dev/null |
        awk -v want="${ref:-HEAD}" '$2 == want { print $1; exit }')
    fi
    if [ -z "$head" ]; then state='"unknown"'
    elif [ "$head" = "$rec" ]; then state='"current"'
    else state='"stale"'; fi
  fi
  jq -n -c --arg rec "$rec" --arg head "$head" --argjson source "$source" --argjson state "$state" --argjson pushed "$pushed" \
    '{recorded: $rec, head: (if $head == "" then null else $head end), source: $source, state: $state, pushed: $pushed}'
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
  local head="" detached=false dirty=0 ahead=null behind=null counts sub=null isgroup=false storej=null pinj=null
  if [ "$ignore" = all ] && [ "$update" = none ]; then
    pinj=$(pin_json "$gd" "$name" "$path")
  fi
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
        storej=$(group_store_json "$dir")
      fi
    fi
  fi
  jq -n -c --arg name "$name" --arg path "$path" --arg url "$url" --arg branch "$branch" \
    --arg ignore "$ignore" --arg update "$update" --arg state "$state" --arg head "$head" \
    --argjson selected "$selected" --argjson here "$here" --argjson detached "$detached" \
    --argjson dirty "$dirty" --argjson ahead "$ahead" --argjson behind "$behind" \
    --argjson isgroup "$isgroup" --argjson members "$sub" --argjson store "$storej" --argjson pin "$pinj" '{
      name: $name, path: $path,
      url: (if $url == "" then null else $url end),
      branch: (if $branch == "" then null else $branch end),
      selected: $selected, present: $here, state: $state,
      kept: ($ignore == "all" and $update == "none"),
      head: (if $here then $head else null end),
      detached: $detached, dirty: $dirty,
      ahead: $ahead, behind: $behind,
      group: $isgroup, members: $members, store: $store, pin: $pin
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
      -a | --all) all=true ;;
      -*) usage ;;
      *) [ -z "$dir" ] || usage; dir=$1 ;;
    esac
    shift
  done
  resolve_top "${dir:-$start}"
  local tree head
  head=$(git -C "$top" symbolic-ref --short -q HEAD || git -C "$top" rev-parse --short HEAD)
  tree=$(jq -n -c --arg path "$top" --arg head "$head" --argjson members "$(members_json "$top" "$rec")" \
    --argjson store "$(group_store_json "$top")" --arg host "$host" --arg storepath "$store" \
    '{path: $path, head: $head, host: $host, storePath: (if $storepath == "" then null else $storepath end), store: $store, members: $members}')
  if [ "$json" = true ]; then
    jq . <<<"$tree"
    return
  fi
  printf '%s  (%s)\n' "$top" "$head"
  if store_on; then
    printf 'store %s, host %s\n' "$store" "$host"
    jq -r '
      .store as $s | if (($s.drift.notRecorded | length) + ($s.drift.notSelected | length)) > 0 then
        "differs from the store:" + (if ($s.drift.notRecorded | length) > 0 then " not recorded: " + ($s.drift.notRecorded | join(", ")) + ";" else "" end)
        + (if ($s.drift.notSelected | length) > 0 then " recorded, not selected: " + ($s.drift.notSelected | join(", ")) + ";" else "" end)
      else empty end' <<<"$tree"
  fi
  # One row per member, indented by depth; the groups among them say so, and
  # `-r` is what opens them.
  jq -r '
    def drifted: .store != null and (((.store.drift.notRecorded | length) + (.store.drift.notSelected | length)) > 0);
    def short: .[0:7];
    def pinnote: .pin as $p | if $p == null then empty
      elif $p.state == "stale" and $p.source == "clone" then
        "pin out of date (recorded \($p.recorded | short), head \($p.head | short)"
        + (if $p.pushed then "; repos push records it)" else ", not pushed yet)" end)
      elif $p.state == "stale" then "pin out of date (recorded \($p.recorded | short), remote \($p.head | short))"
      elif $p.state == "behind" then "behind its pin \($p.recorded | short) (pull it)"
      elif $p.state == "diverged" then "pin \($p.recorded | short) and head \($p.head | short) have diverged"
      elif $p.state == "unknown" and $p.source == "remote" then "pin \($p.recorded | short): remote not reached"
      else empty end;
    def notes: [
      (if .kept then empty else "not kept as a clone here (needs ignore = all, update = none)" end),
      (if .detached then "detached" else empty end),
      (if .group and .members == null then "a group (-r to open)" else empty end),
      (if drifted then "differs from the store" else empty end),
      pinnote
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
    store_note_choice "$fm_dir" "$fm_name" "$value" || rc=1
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
  store_apply "$gd" "$prefix"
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

# record_group GROUPDIR RECURSIVE: write what is selected in the group (and with
# RECURSIVE in the groups under it that are here) to this host's file, replacing
# its section; a group with nothing selected has none. Says each name.
record_group() {
  local gd=$1 rec=$2 key name path f
  f=$(store_path)
  key=$(group_key "$gd")
  git config -f "$f" --remove-section "group.$key" 2>/dev/null
  while IFS=$'\t' read -r name path; do
    [ -n "$name" ] || continue
    if is_active "$gd" "$name" "$path"; then
      git config -f "$f" --add "group.$key.carry" "$name"
      echo "$key: carries $name"
    fi
  done < <(members "$gd")
  if [ "$rec" = true ]; then
    while IFS=$'\t' read -r name path; do
      [ -n "$name" ] || continue
      if present "$gd/$path" && is_group "$gd/$path"; then record_group "$gd/$path" "$rec"; fi
    done < <(members "$gd")
  fi
}

record_cmd() {
  local rec=false dir=""
  while [ $# -gt 0 ]; do
    case $1 in
      -r | --recursive) rec=true ;;
      -*) usage ;;
      *) [ -z "$dir" ] || usage; dir=$1 ;;
    esac
    shift
  done
  store_on || die 1 "no store: set GROUP_STORE (dots.group.store)"
  resolve_top "${dir:-$start}"
  mkdir -p "$(dirname "$(store_path)")" || die 1 "cannot make $(dirname "$(store_path)")"
  record_group "$top" "$rec"
  store_commit "chore(groups): $host: record $(group_key "$top")$([ "$rec" = true ] && echo " and the groups under it")" ||
    die 1 "could not commit $(store_path)"
}

hosts_cmd() {
  store_on || die 1 "no store: set GROUP_STORE (dots.group.store)"
  resolve_top "${1:-$start}"
  # Every host's file: the pattern with `*` for the host, whose name is then
  # read back off each path.
  local key f h names pre post files
  pre=${store_file%%\{host\}*} post=${store_file#*\{host\}}
  files=("$store/$pre"*"$post")
  key=$(group_key "$top")
  printf '%s\n' "$key"
  [ -f "${files[0]}" ] || {
    echo "  no host has recorded anything in $store"
    return 0
  }
  for f in "${files[@]}"; do
    h=${f#"$store/$pre"}
    h=${h%"$post"}
    names=$(git config -f "$f" --get-all "group.$key.carry" 2>/dev/null | paste -sd' ' -)
    printf '  %s\t%s\n' "$h" "${names:--}"
  done | column -t -s $'\t'
}

start=.
all=false # status -a: ask the remotes of members not here for their heads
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
  -r | --recursive | --json | -a | --all)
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
  record)
    shift
    record_cmd "$@"
    ;;
  hosts)
    shift
    hosts_cmd "$@"
    ;;
  -h | --help | help) usage ;;
  *) usage ;;
esac
