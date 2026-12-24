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
#                                        (a member git cannot read says so: `! git failed`)
#   group select NAME...                 carry these members here (submodule.NAME.active = true)
#   group deselect NAME...               do not carry them (submodule.NAME.active = false);
#                                        a checkout that is there stays
#   group sync [-r] [DIR]                clone every selected member that is not here,
#                                        in place, and put a detached one back on its branch
#   group record [-r] [DIR]              write what this machine carries into the store
#   group hosts [DIR]                    what each host in the store carries in this group
#
# Changing the tree (each with -n/--dry-run, each committing what it changes,
# one commit per repository, of those paths alone; see "changing the tree"):
#   group add SOURCE [PATH]              a member: SOURCE a url (cloned in), a clone on this
#                                        machine (moved in, its worktrees beside it too), or an
#                                        ordinary submodule of the group (kept like a clone now)
#   group add --local DIR [PATH]         a member with no remote, here only (no pin)
#   group add --reference SOURCE         point at a repository that lives elsewhere (a clone,
#                                        OWNER/NAME on GitHub, or a url)
#   group remove NAME [--to DIR|--drop]  take an entry out; a clone here moves to DIR, or is
#                                        deleted when all of it is on a remote
#   group drop NAME...                   deselect and delete the checkout (all of it on a remote)
#   group new [--adopt] DIR              a group: empty, or with --adopt of a directory that holds
#                                        clones already (each added in place); in a group, a
#                                        local-only member of it. Clones the group around holds
#                                        in DIR go to the new group, and it lets them go (one
#                                        commit each); what it holds deeper down is for a group
#                                        of its own first (innermost first)
#   group publish [--public] [--owner O] [--name N] [--no-registry] [DIR]
#                                        its GitHub repository (private by default), pushed;
#                                        a local-only member becomes a member (refused, before
#                                        anything is made, while its parent's index holds paths
#                                        below it); a group also gets its entry in the devlog's
#                                        registry, committed there alone (refused, before
#                                        anything is made, while the devlog cannot take it)
#   group move SRC DEST                  a repository to another place, in or out of groups,
#                                        and where it is still named by its old place; says so
#                                        when DEST is in no group (a plain move); the files in
#                                        `dots.group.rewrite` (workspaces, their manifest, nvim
#                                        sessions) are rewritten to the new place, one commit;
#                                        its Claude Code folders (memory and sessions) are
#                                        renamed, refused while a session is open there
#                                        (--no-claude, --merge-claude, --sessions-closed), and
#                                        the keys of ~/.claude.json follow (left, said, while
#                                        any session is open; doctor --fix finishes it); the
#                                        pages in `dots.group.prose` that still name the old
#                                        place are counted, and a `rebuild` alias that names it
#                                        is said, with the command to type by hand once
#   group rename [DIR] NAME              its GitHub repository renamed (same owner), and the
#                                        origin, the group's .gitmodules and the store following
#
# Acting on a whole group, through `repos` (with -n/--dry-run, what it covers):
#   group push|pull|fetch [DIR]          the group, everything checked out under it, what its
#                                        references point at, and the groups that hold those
#
# Checking, read-only (see "doctor" further down):
#   group doctor [--json] [--prose] [--only KIND,...] [--color=auto|always|never]
#                                        what no longer matches the places repositories are in:
#                                        another host's layout, members moved by hand, Claude
#                                        Code's folders and ~/.claude.json, the `mentions` files,
#                                        the registry; with
#                                        --prose, the text in the `prose` places too (current-state
#                                        text that names a place a repository has left)
#   group doctor --fix [-n]              mends what it can, then reports what is left: the places
#                                        and the urls in the `rewrite` directories, the Claude
#                                        Code folders and the keys of ~/.claude.json, for
#                                        repositories moved or renamed by hand
#                                        (-n: only says what it would do, and reports nothing)
#
# The store (GROUP_STORE, `dots.group.store`) is a directory, in practice a
# private repository (the hosts flake, whose Nix never reads the file), that
# keeps each host's choice: one file per host, at GROUP_STORE_FILE in it
# (`dots.group.storeFile`, `{host}` standing for the host's name; by default
# hosts/{host}.conf), in git-config syntax,
#
#     [group "thecathe/latex"]
#         path = Documents/git/thecathe/latex
#         carry = papers
#
# so that a new clone, or a reinstalled machine, gets its choice back, and the
# other hosts' choices can be read. `path` is where the group lives on that
# host (under $HOME), written with the section and kept by `move`, so that
# another host can be told the layout. A group is named by the owner and name in
# its origin's url (its path under $HOME without one). A host writes only its
# own file, so two hosts never conflict: `select` and `deselect` change git's
# state and this file together and commit the file alone (`repos push`
# publishes it; a store on no branch, or in the middle of a merge or a rebase,
# is written but not committed, and says so); `sync` makes git's state what the
# file says for every group it has a section for (the file wins) and leaves the
# others as they are; `status` says where the two differ; `record` writes git's
# state to the file. Without a store, `group` works from git's state alone.
#
# Besides its members, a group's .gitmodules may hold two kinds of entry that
# git itself never reads, and which record no commit: `[local "NAME"] path =`
# a local-only member (no remote; it lives on this machine only, and the
# group's .gitignore hides it), and `[reference "NAME"] url =` a repository
# that lives in another group (`status` says where its clone is here, found
# through `repos where`).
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
# init`. `group` deletes a checkout only when asked (`drop`, `remove --drop`)
# and only when all of it is on a remote, and pushes only when asked (`push`,
# `publish`); `repos` does the pulling and pushing, in the right order.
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
# The `repos` to call (references, group actions), its root, and the places
# `move` searches for a moved repository's old path (one per line).
repos_cmd=${GROUP_REPOS:-${GROUP_DEFAULT_REPOS:-repos}}
repos_root=${GROUP_REPOS_ROOT:-${GROUP_DEFAULT_REPOS_ROOT:-$HOME/Documents/git}}
mention_places=${GROUP_MENTIONS:-${GROUP_DEFAULT_MENTIONS:-}}
# What `publish` puts before a group's folder name, for its repository's name
# (`dots.group.publishPrefix`, e.g. group-); empty, the folder's name alone.
publish_prefix=${GROUP_PUBLISH_PREFIX-${GROUP_DEFAULT_PUBLISH_PREFIX:-}}
# The devlog's registry (`registry.toml`, from `dots.devlog.dir`): `doctor` wants
# an entry there for every group with a remote, and `publish` writes it (see
# "the registry entry of a published group").
registry=${GROUP_REGISTRY:-${GROUP_DEFAULT_REGISTRY:-}}
# The directories whose files name repositories by their place, rewritten by
# `move` and `doctor --fix` (`dots.group.rewrite`, one per line; see "rewriting
# what is keyed by place"). GROUP_REWRITE= in the environment switches it off.
rewrite_places=${GROUP_REWRITE-${GROUP_DEFAULT_REWRITE:-}}
# The prose `doctor --prose` reads, and `move` counts the pages of that still name
# the old place (`dots.group.prose`, one per line: files and directories, a `*`
# in an entry expanded; see "prose"). GROUP_PROSE= in the environment switches it
# off. `zshrc` is where the `rebuild` helper's baked command is read from.
prose_places=${GROUP_PROSE-${GROUP_DEFAULT_PROSE:-}}
zshrc=${GROUP_ZSHRC:-${ZDOTDIR:-$HOME}/.zshrc}
# Claude Code's directory: `projects/<path, every character but a letter or a
# digit as ->/` holds a project's memory and sessions, `sessions/<pid>.json` is
# the registry of the sessions running. `move` and `doctor --fix` carry a
# project's folder along (see "Claude Code's project folders"); --no-claude
# leaves the folders, --merge-claude merges into one that exists, and
# --sessions-closed does not look for open sessions.
claude_dir=${GROUP_CLAUDE_DIR:-${CLAUDE_CONFIG_DIR:-$HOME/.claude}}
claude_off=false claude_merge=false claude_closed=false
[ -n "$host" ] || host=$(uname -n)

usage() {
  cat >&2 <<'EOF'
usage: group [-C DIR] [status] [-r] [-a] [--json] the group's members, with -r theirs, with -a every pin
       group [-C DIR] select NAME...           carry these members here
       group [-C DIR] deselect NAME...         do not carry them (nothing is deleted)
       group [-C DIR] sync [-r]                clone every selected member that is not here
       group [-C DIR] record [-r]              write what this machine carries into the store
       group [-C DIR] hosts                    what each host in the store carries in this group
       group [-C DIR] add [-n] [--local|--reference] [--name N] [--branch B] SOURCE [PATH]
                                               add a member (url, clone, or a submodule to keep), a
                                               local-only one, or a reference
       group [-C DIR] remove [-n] NAME [--to DIR|--drop]  take an entry out of the group
       group [-C DIR] drop [-n] NAME...        deselect and delete the checkout (all of it pushed)
       group new [-n] [--adopt] DIR            a group: empty, or (--adopt) of the clones already in DIR
       group publish [-n] [--public] [--owner O] [--name N] [--no-registry] [DIR]
                                               its GitHub repository, pushed; a group's entry in the
                                               devlog's registry is written too (--no-registry: not)
       group move [-n] [--no-claude] [--merge-claude] [--sessions-closed] [--color=WHEN] SRC DEST
                                               move a repository in, out of or between groups; the files
                                               keyed by its place, its Claude Code folder and its keys in
                                               ~/.claude.json follow (the last left while any session is open)
       group [-C DIR] rename [-n] [DIR] NAME   rename its GitHub repository; origin, .gitmodules, store follow
       group [-C DIR] push|pull|fetch [-n]     the whole group, its references and what holds them
       group doctor [--json] [--prose] [--only KIND,...] [--color=WHEN]  what no longer matches where
                                               repositories are (read-only); --prose also reads the text in
                                               dots.group.prose; WHEN is auto (a terminal, no NO_COLOR), always, never
       group doctor --fix [-n] [--no-claude] [--merge-claude] [--sessions-closed]
                                               mend what repositories moved by hand left behind: the places in
                                               the dots.group.rewrite directories, their Claude Code
                                               folders, the keys of ~/.claude.json and a gitfile that
                                               points nowhere; then report what is left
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

# The two other kinds of entry, in .gitmodules sections that git itself never
# reads (it reads `submodule.*` alone), so they record no commit (no pin):
#   [local "NAME"]      path = PATH   a member with no remote: it lives here
#                                     only, and the group's .gitignore hides it
#   [reference "NAME"]  url = URL     a repository that lives in another group
#                                     (or none): this group points at it
# locals GROUPDIR: "name<TAB>path"; references GROUPDIR: "name<TAB>url".
locals() {
  git -C "$1" config -f .gitmodules --get-regexp '^local\..*\.path$' 2>/dev/null |
    sed -E 's/^local\.(.*)\.path (.*)$/\1\t\2/'
}
references() {
  git -C "$1" config -f .gitmodules --get-regexp '^reference\..*\.url$' 2>/dev/null |
    sed -E 's/^reference\.(.*)\.url (.*)$/\1\t\2/'
}
# kept GROUPDIR NAME: whether the submodule NAME is kept like an ordinary clone
# (`ignore = all` and `update = none`), the way a group keeps its members. A
# repository whose submodules are all ordinary ones
# (beam-bug-crawler, with `archive/private`) is not a group.
# kept_members GROUPDIR: "name<TAB>path" of those.
kept() { [ "$(gm "$1" "$2" ignore)" = all ] && [ "$(gm "$1" "$2" update)" = none ]; }
kept_members() {
  local name path
  while IFS=$'\t' read -r name path; do
    [ -n "$name" ] && kept "$1" "$name" && printf '%s\t%s\n' "$name" "$path"
  done < <(members "$1")
}
# is_group DIR: whether DIR is a group: it has a member kept like a clone, a
# local-only member or a reference. A repository with ordinary submodules only
# is not one, so `-r` does not open it and the store has nothing to say of it.
is_group() { [ -f "$1/.gitmodules" ] && [ -n "$(kept_members "$1")$(locals "$1")$(references "$1")" ]; }
present() { [ -e "$1/.git" ]; } # present DIR: a repository is checked out there

# url_key URL: the owner and name in a url, whatever its form (the last two
# parts), as the store names groups and a reference names its repository.
url_key() { sed -E 's#(\.git)?/*$##' <<<"$1" | awk -F'[/:]' 'NF >= 2 { print $(NF - 1) "/" $NF }'; }

# find_home KEY: the directory of the clone on this machine whose origin is KEY,
# asked of `repos where` (GROUP_REPOS, default `repos`); nothing when there is
# none, or no `repos`.
find_home() {
  "$repos_cmd" where "$1" 2>/dev/null | head -n 1 | cut -f2
}

# shellcheck disable=SC2088 # a literal ~, for the eye
tilde() { # tilde PATH: PATH with $HOME shown as ~
  case $1 in
    "$HOME") printf '~' ;;
    "$HOME"/*) printf '~/%s' "${1#"$HOME"/}" ;;
    *) printf '%s' "$1" ;;
  esac
}

# busy DIR: say why the repository at DIR cannot take a commit from `group`
# (on no branch; in the middle of a merge, a rebase, a cherry-pick or a revert)
# and succeed; fail when it can.
busy() {
  local p
  if ! git -C "$1" symbolic-ref -q HEAD >/dev/null; then
    echo "it is on no branch"
    return 0
  fi
  for p in MERGE_HEAD rebase-merge rebase-apply CHERRY_PICK_HEAD REVERT_HEAD; do
    if [ -e "$(git -C "$1" rev-parse --path-format=absolute --git-path "$p")" ]; then
      echo "it is in the middle of an operation ($p)"
      return 0
    fi
  done
  return 1
}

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
    k=$(url_key "$url")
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
  local rel why
  rel=$(store_rel)
  [ -e "$store/.git" ] || return 0
  if why=$(busy "$store"); then
    echo "group: $store: $why: $rel is written, not committed" >&2
    return 0
  fi
  git -C "$store" add -- "$rel" 2>/dev/null
  git -C "$store" diff --cached --quiet -- "$rel" && return 0
  git -C "$store" commit -q -m "$1" -- "$rel"
}

# store_note_path KEY GROUPDIR: in this host's file, where the group keyed KEY
# lives on this host (`path`, under $HOME, as written by every command that
# writes the group's section), so that another host can be told the layout
# (`group hosts`, `group doctor`). A group carrying nothing keeps its section
# for it. No commit.
store_note_path() {
  local f
  f=$(store_path)
  mkdir -p "$(dirname "$f")" || return 1
  git config -f "$f" "group.$1.path" "${2#"$HOME"/}"
}

# store_repath OLDDIR NEWDIR: after a move, the `path` of every section of this
# host's file that names OLDDIR, or a directory in it, names the same place in
# NEWDIR; committed.
store_repath() {
  store_on || return 0
  local old=${1#"$HOME"/} new=${2#"$HOME"/} f k p n changed=false
  f=$(store_path)
  [ -f "$f" ] || return 0
  while IFS= read -r k; do
    p=$(git config -f "$f" --get "group.$k.path")
    case $p in
      "$old") n=$new ;;
      "$old"/*) n=$new${p#"$old"} ;;
      *) continue ;;
    esac
    if [ "$dry" = true ]; then
      echo "would record in the store that $k is at $(shown "$n")"
    elif git config -f "$f" "group.$k.path" "$n"; then
      echo "store: $k is at $(shown "$n") now"
      changed=true
    fi
  done < <(store_sections "$f")
  [ "$changed" = false ] || store_commit "chore(groups): $host: what was at $(shown "$old") is at $(shown "$new")"
}

# shown PATH: a path as the store keeps it (under $HOME, else absolute), shown.
# shellcheck disable=SC2088 # a ~ shown, not expanded
shown() { case $1 in /*) printf '%s\n' "$1" ;; *) printf '~/%s\n' "$1" ;; esac; }

# store_sections FILE: the key of each group section in FILE, once each.
store_sections() {
  git config -f "$1" --get-regexp '^group\..*\.(carry|path)$' 2>/dev/null | sed -E 's/^group\.(.*)\.(carry|path) .*$/\1/' | sort -u
}

# store_note_choice GROUPDIR NAME true|false: after select or deselect, record it.
store_note_choice() {
  store_on || return 0
  local key verb=drop
  key=$(group_key "$1")
  [ "$3" = true ] && verb=carry
  if ! store_set "$key" "$2" "$3" || ! store_note_path "$key" "$1"; then
    echo "group: could not write $(store_path)" >&2
    return 1
  fi
  if ! store_commit "chore(groups): $host: $verb $2 in $key"; then
    echo "group: could not commit $(store_path)" >&2
    return 1
  fi
}

# store_rekey OLD NEW: rename this host's section for the group keyed OLD to
# NEW, and those of the groups under it keyed by their path (OLD/...) to
# NEW/..., and commit. A group without a remote is keyed by its path, which a
# move changes, and `publish` gives it a remote, which changes its key.
store_rekey() {
  store_on || return 0
  local old=$1 new=$2 f s n changed=false
  [ "$old" != "$new" ] || return 0
  f=$(store_path)
  [ -f "$f" ] || return 0
  while IFS= read -r s; do
    case $s in
      "$old") n=$new ;;
      "$old"/*)
        # Only a path key has groups under it keyed by it (a move); a publish
        # changes the published group's key alone.
        case $old/$new in path:*/path:*) ;; *) continue ;; esac
        n=$new${s#"$old"}
        ;;
      *) continue ;;
    esac
    if [ "$dry" = true ]; then
      echo "would rename the store's section $s to $n"
    elif git config -f "$f" --rename-section "group.$s" "group.$n"; then
      echo "store: $s is $n now"
      changed=true
    fi
  done < <(store_sections "$f")
  [ "$changed" = false ] || store_commit "chore(groups): $host: $old is $new now"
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
# With `exact` (the verbs that change a group), DIR has to be the group's own
# directory: a plain folder inside a group is not taken to mean the group
# around it.
resolve_top() {
  local d=${1:-.}
  top=$(git -C "$d" rev-parse --show-toplevel 2>/dev/null) || die 2 "$d is not in a git repository"
  [ -f "$top/.gitmodules" ] || die 2 "$top has no .gitmodules: it is not a group"
  if [ "${2:-}" = exact ] && [ "$(realpath -- "$d")" != "$top" ]; then
    die 2 "$(tilde "$(realpath -- "$d")") is a folder in the group $(tilde "$top"), not a group: give a group's own directory (group new --adopt makes the folder one)"
  fi
}

# in_way PATH: whether something is at PATH that a repository moved or cloned
# there would clobber: a file, or a directory with any file in it. A directory
# of empty directories (what is left after moving its contents away) is not.
in_way() {
  [ -e "$1" ] || return 1
  [ -d "$1" ] || return 0
  [ -n "$(find "$1" -mindepth 1 ! -type d -print -quit 2>/dev/null)" ]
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

# checkout_json DIR RECURSIVE: what is checked out at DIR, as the JSON fields
# every kind of member shares: its branch (or detached commit), changed paths,
# how far it is ahead and behind its upstream, and whether it is a group (with
# RECURSIVE, its members and its store state too).
checkout_json() {
  local dir=$1 rec=$2 head detached=false dirty ahead=null behind=null counts sub=null isgroup=false storej=null
  local out errf error="" top
  # Is git reading a repository at DIR? When it is not (a gitfile that points
  # nowhere, a HEAD that is garbage) it says so, or reads the one above, the
  # group's, whose head and counts would then be taken for the member's. Such a
  # member has no head, is not detached, and nothing can be told of it: `dirty`
  # is `null` and `error` says why, where a count of 0 said "clean" (as `repos`
  # did until 2026-12-11).
  top=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null)
  if [ -z "$top" ] || [ "$top" != "$(realpath -- "$dir")" ]; then
    head="?"
    dirty=null
    error=$(git -C "$dir" --no-optional-locks status --porcelain 2>&1 >/dev/null | head -n 1 | sed -E 's/^(fatal|error): //')
  else
    head=$(git -C "$dir" symbolic-ref --short -q HEAD) || {
      detached=true
      head=$(git -C "$dir" rev-parse --short HEAD 2>/dev/null || echo "?")
    }
    errf=$(mktemp)
    if out=$(git -C "$dir" --no-optional-locks status --porcelain 2>"$errf"); then
      dirty=$(grep -c . <<<"$out" || true)
    else
      dirty=null
      error=$(head -n 1 "$errf" | sed -E 's/^(fatal|error): //')
    fi
    rm -f -- "$errf"
    if counts=$(git -C "$dir" rev-list --left-right --count '@{u}...HEAD' 2>/dev/null); then
      behind=${counts%%[[:space:]]*}
      ahead=${counts##*[[:space:]]}
    fi
  fi
  if is_group "$dir"; then
    isgroup=true
    if [ "$rec" = true ]; then
      sub=$(members_json "$dir" "$rec")
      storej=$(group_store_json "$dir")
    fi
  fi
  jq -n -c --arg head "$head" --argjson detached "$detached" --argjson dirty "$dirty" --arg error "$error" \
    --argjson ahead "$ahead" --argjson behind "$behind" --argjson isgroup "$isgroup" \
    --argjson members "$sub" --argjson store "$storej" \
    '{head: $head, detached: $detached, dirty: $dirty, error: (if $error == "" then null else $error end),
      ahead: $ahead, behind: $behind, group: $isgroup, members: $members, store: $store}'
}
# What a member that is not checked out has instead.
absent_json='{"head":null,"detached":false,"dirty":0,"error":null,"ahead":null,"behind":null,"group":false,"members":null,"store":null}'

# member_json GROUPDIR NAME PATH RECURSIVE: one member (a submodule), as JSON.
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
  local pinj=null co=$absent_json
  if [ "$ignore" = all ] && [ "$update" = none ]; then
    pinj=$(pin_json "$gd" "$name" "$path")
  fi
  [ "$here" = false ] || co=$(checkout_json "$dir" "$rec")
  jq -n -c --arg name "$name" --arg path "$path" --arg url "$url" --arg branch "$branch" \
    --arg ignore "$ignore" --arg update "$update" --arg state "$state" \
    --argjson selected "$selected" --argjson here "$here" --argjson co "$co" --argjson pin "$pinj" '{
      name: $name, kind: "member", path: $path,
      url: (if $url == "" then null else $url end),
      branch: (if $branch == "" then null else $branch end),
      selected: $selected, present: $here, state: $state,
      kept: ($ignore == "all" and $update == "none"),
      pin: $pin
    } + $co'
}

# local_json GROUPDIR NAME PATH RECURSIVE: a local-only member, as JSON. It is
# carried wherever it is checked out (there is nothing to select or clone).
local_json() {
  local gd=$1 name=$2 path=$3 rec=$4 here=false co=$absent_json
  present "$gd/$path" && here=true
  [ "$here" = false ] || co=$(checkout_json "$gd/$path" "$rec")
  jq -n -c --arg name "$name" --arg path "$path" --argjson here "$here" --argjson co "$co" '{
      name: $name, kind: "local", path: $path, url: null, branch: null,
      selected: $here, present: $here,
      state: (if $here then "here, local only" else "local only, not here" end),
      kept: true, pin: null
    } + $co'
}

# reference_json GROUPDIR NAME URL: a reference, as JSON: the repository it
# points at (`key`), and where its clone is on this machine (`home`), if
# anywhere.
reference_json() {
  local key home
  key=$(url_key "$3")
  home=$(find_home "$key")
  jq -n -c --arg name "$2" --arg url "$3" --arg key "$key" --arg home "$home" --argjson co "$absent_json" '{
      name: $name, kind: "reference", path: null, url: $url, branch: null, key: $key,
      home: (if $home == "" then null else $home end),
      selected: false, present: ($home != ""),
      state: (if $home == "" then "reference, not here" else "reference" end),
      kept: true, pin: null
    } + $co'
}

# members_json GROUPDIR RECURSIVE: every entry of a group, as a JSON array: the
# members and local-only members by path, then the references by name.
members_json() {
  local name path url
  {
    while IFS=$'\t' read -r name path; do
      [ -n "$name" ] && member_json "$1" "$name" "$path" "$2"
    done < <(members "$1")
    while IFS=$'\t' read -r name path; do
      [ -n "$name" ] && local_json "$1" "$name" "$path" "$2"
    done < <(locals "$1")
    while IFS=$'\t' read -r name url; do
      [ -n "$name" ] && reference_json "$1" "$name" "$url"
    done < <(references "$1")
  } | jq -s -c 'sort_by([(.kind == "reference"), (.path // .name)])'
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
    def tilde: if $home != "" and startswith($home + "/") then "~" + .[($home | length):] else . end;
    def notes: [
      (if .kept then empty else "not kept as a clone here (needs ignore = all, update = none)" end),
      (if .kind == "reference" then "-> \(.key)" + (if .home then " at \(.home | tilde)" else ", not cloned here" end) else empty end),
      (if .detached then "detached" else empty end),
      (if .group and .members == null then "a group (-r to open)" else empty end),
      (if drifted then "differs from the store" else empty end),
      pinnote
    ] | join("; ");
    def rows($d):
      .members[]? | (
        [ (("  " * $d) + .name), .state,
          (.head // "-"),
          (if .kind == "reference" then "-" elif .present then (if .dirty == null then "! git failed" + (if .error then ": \(.error)" else "" end) elif .dirty > 0 then "\(.dirty) changed" else "clean" end) else "-" end),
          (if .ahead == null then (if .present and .kind != "reference" then "no upstream" else "-" end) else "+\(.ahead) -\(.behind)" end),
          notes ] | @tsv ),
        ( rows($d + 1) );
    rows(1)' --arg home "$HOME" <<<"$tree" | column -t -s $'\t'
}

# find_member GROUPDIR ARG: set `fm_dir` (the group that directly holds it),
# `fm_kind` (member, local or reference), `fm_name` and `fm_path` (a
# reference's is empty); return 1 if there is none. ARG is an entry's path or
# name; one that goes through a member that is a group (`papers/leaf`) is
# resolved in that group, which has to be checked out.
find_member() {
  local gd=$1 arg=${2%/} kind name path
  while IFS=$'\t' read -r kind name path; do
    if [ "$arg" = "$name" ] || { [ -n "$path" ] && [ "$arg" = "$path" ]; }; then
      fm_dir=$gd fm_kind=$kind fm_name=$name fm_path=$path
      return 0
    fi
  done < <(entries "$gd")
  while IFS=$'\t' read -r kind name path; do
    [ -n "$path" ] || continue
    case $arg in
      "$path"/*)
        if present "$gd/$path" && [ -f "$gd/$path/.gitmodules" ]; then
          find_member "$gd/$path" "${arg#"$path"/}" && return 0
        else
          echo "group: $path is not checked out (or is not a group): cannot reach ${arg#"$path"/} through it" >&2
          return 2
        fi
        ;;
    esac
  done < <(entries "$gd")
  return 1
}

# entries GROUPDIR: "kind<TAB>name<TAB>path" for every entry: the members, the
# local-only members, then the references (with no path).
entries() {
  members "$1" | sed 's/^/member\t/'
  locals "$1" | sed 's/^/local\t/'
  references "$1" | cut -f1 | sed 's/^/reference\t/; s/$/\t/'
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
    case $fm_kind in
      local)
        echo "group: $arg is a local-only member: it is carried wherever it is checked out (group publish gives it a remote)" >&2
        rc=1
        continue
        ;;
      reference)
        echo "group: $arg is a reference: select it in the group it lives in" >&2
        rc=1
        continue
        ;;
    esac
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

# onto_branch DIR BRANCH LABEL: put a detached clone back on its branch (BRANCH,
# else its remote's HEAD), but only if the branch already has its commit. Says
# what happened; returns 1 when it was left alone.
onto_branch() {
  local dir=$1 b=$2 label=$3
  git -C "$dir" symbolic-ref -q HEAD >/dev/null && return 0
  [ -n "$b" ] || b=$(git -C "$dir" symbolic-ref --short -q refs/remotes/origin/HEAD 2>/dev/null | sed 's|^origin/||')
  git -C "$dir" fetch -q --no-recurse-submodules origin ${b:+"$b"} 2>/dev/null || true
  if [ -n "$b" ] && git -C "$dir" merge-base --is-ancestor HEAD "origin/$b" 2>/dev/null &&
    git -C "$dir" switch -q "$b" 2>/dev/null && git -C "$dir" merge -q --ff-only "origin/$b"; then
    echo "$label: was detached, now on $b"
  else
    echo "$label: detached, and its branch does not contain its commit: left alone"
    return 1
  fi
}

# sync_group GROUPDIR RECURSIVE PREFIX: clone each selected member that is not
# here, in place, then make sure it is on its branch. Says one line per member
# that needed something, and each local-only member that is not here (nothing
# can bring it). Returns 1 if any was refused or failed.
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
    # Detached (git submodule update, or a clone --recurse-submodules).
    onto_branch "$dir" "$branch" "$prefix$path" || rc=1
    if [ "$rec" = true ] && is_group "$dir"; then
      sync_group "$dir" "$rec" "$prefix$path/" || rc=1
    fi
  done < <(members "$gd")
  while IFS=$'\t' read -r name path; do
    [ -n "$name" ] || continue
    if ! present "$gd/$path"; then
      echo "$prefix$path: local only: not on this machine (nothing to clone it from)"
    elif [ "$rec" = true ] && is_group "$gd/$path"; then
      sync_group "$gd/$path" "$rec" "$prefix$path/" || rc=1
    fi
  done < <(locals "$gd")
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
# its section, with where the group lives (`path`; a group with nothing selected
# keeps that alone). Says each name.
record_group() {
  local gd=$1 rec=$2 key name path f s
  f=$(store_path)
  key=$(group_key "$gd")
  # A section of this file with another key and this group's place is the group
  # under a name it had (renamed elsewhere and followed here, or published since):
  # one place holds one repository, so that section goes.
  while IFS= read -r s; do
    [ "$s" != "$key" ] || continue
    [ "$(git config -f "$f" --get "group.$s.path" 2>/dev/null)" = "${gd#"$HOME"/}" ] || continue
    git config -f "$f" --remove-section "group.$s" && echo "$key: replaces the section $s (the same place)"
  done < <(store_sections "$f")
  git config -f "$f" --remove-section "group.$key" 2>/dev/null
  git config -f "$f" "group.$key.path" "${gd#"$HOME"/}"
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
    done < <(
      members "$gd"
      locals "$gd"
    )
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
  local key f h names p pre post files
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
    p=$(git config -f "$f" --get "group.$key.path" 2>/dev/null)
    printf '  %s\t%s\t%s\n' "$h" "${p:+$(shown "$p")}" "${names:--}"
  done | column -t -s $'\t'
}

# --- changing the tree: add, remove, drop, new, publish, move -------------------
#
# Each takes --dry-run (-n): say what it would do, and do nothing. Each commits
# what it changes, one commit per repository touched, of those paths alone
# (whatever else is staged or changed there stays as it was), and never pushes,
# except `publish`, whose point is to. A group on no branch, or in the middle
# of a merge, a rebase, a cherry-pick or a revert, is not changed. Run again
# after an interruption, a step already done is said and skipped.

dry=false
# act DESCRIPTION COMMAND...: say DESCRIPTION and run COMMAND; with --dry-run,
# say that it would, and run nothing.
act() {
  if [ "$dry" = true ]; then
    echo "would $1"
    return 0
  fi
  echo "$1"
  shift
  "$@"
}

guard() { # guard GROUPDIR: exit 1 unless the group can take a commit
  local why
  if why=$(busy "$1"); then die 1 "$(tilde "$1"): not changed: $why"; fi
}

# commit_paths GROUPDIR MESSAGE PATH...: commit those paths alone, the files
# among them added first (a member's path commits the member's head, its pin).
# A commit with nothing in it is a step done before: said, not an error.
commit_paths() {
  local gd=$1 msg=$2 p out files=() known=()
  shift 2
  if [ "$dry" = true ]; then
    echo "would commit in $(tilde "$gd"): $msg"
    return 0
  fi
  for p in "$@"; do
    [ -f "$gd/$p" ] && files+=("$p")
  done
  [ ${#files[@]} -eq 0 ] || git -C "$gd" add -- "${files[@]}" || return 1
  # Only the paths git knows (in HEAD, or in the index), so that one gone from
  # both does not fail the commit.
  for p in "$@"; do
    if git -C "$gd" ls-files --error-unmatch -- "$p" >/dev/null 2>&1 ||
      [ -n "$(git -C "$gd" ls-tree HEAD -- "$p" 2>/dev/null)" ]; then
      known+=("$p")
    fi
  done
  if [ ${#known[@]} -gt 0 ] && out=$(git -C "$gd" commit -q -m "$msg" -- "${known[@]}" 2>&1); then
    echo "commit in $(tilde "$gd"): $msg"
  elif [ ${#known[@]} -eq 0 ] || grep -qE "nothing (added )?to commit|no changes added" <<<"$out"; then
    echo "$(tilde "$gd"): nothing to commit ($msg: done already)"
  else
    echo "group: $(tilde "$gd"): the commit failed: $(grep -m 1 . <<<"$out")" >&2
    return 1
  fi
}

line_add() { # line_add FILE LINE: append LINE to FILE unless it is there
  [ -f "$1" ] && grep -qxF -- "$2" "$1" && return 0
  mkdir -p "$(dirname "$1")" && printf '%s\n' "$2" >>"$1"
}
line_drop() { # line_drop FILE LINE: take LINE out of FILE, and FILE when nothing is left
  local f=${1:?}
  [ -f "$f" ] || return 0
  grep -vxF -- "$2" "$f" >"$f.group-tmp"
  mv -- "$f.group-tmp" "$f"
  [ -s "$f" ] || rm -f -- "$f"
}
exclude_file() { git -C "$1" rev-parse --path-format=absolute --git-path info/exclude; }

# repo_kind DIR: "repo" (its .git a directory), "absorbed" (a submodule whose
# history git keeps in its superproject's .git/modules), "worktree" (a linked
# worktree) or "none".
repo_kind() {
  if [ -d "$1/.git" ]; then
    echo repo
  elif [ -f "$1/.git" ]; then
    if [ "$(git -C "$1" rev-parse --absolute-git-dir 2>/dev/null)" = "$(git -C "$1" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" ]; then
      echo absorbed
    else
      echo worktree
    fi
  else
    echo none
  fi
}

# unabsorb DIR: give a member whose history git keeps in its group's
# .git/modules (git's own layout for a submodule it cloned) a .git directory
# of its own, as the clone it is to be.
unabsorb_now() {
  local d=${1:?} g=${2:?}
  # The file itself: git, given that directory, would first go to the old
  # core.worktree (relative to where the directory was) and fail.
  rm -f -- "$d/.git" && mv -T -- "$g" "$d/.git" && git config --file "$d/.git/config" --unset core.worktree
}
unabsorb() {
  [ "$(repo_kind "$1")" = absorbed ] || return 0
  local gd
  gd=$(git -C "$1" rev-parse --absolute-git-dir)
  act "give $(tilde "$1") a .git of its own (from $(tilde "$gd"))" unabsorb_now "$1" "$gd"
}

# move_clone SRC DEST: move the repository at SRC to DEST, and each linked
# worktree of it that sits beside it (in SRC's directory, its name starting
# with SRC's) to beside DEST, under the same name; then `git worktree repair`,
# so that each finds the other again. Its other worktrees stay where they are,
# repaired. Leaves the new places of the moved worktrees in `moved_wts`, their
# old ones in `old_wts`.
moved_wts=()
old_wts=()
# wt_list SRC: the linked worktrees of the clone at SRC, one per line.
wt_list() { git -C "$1" worktree list --porcelain 2>/dev/null | awk '/^worktree / { print substr($0, 10) }' | tail -n +2; }
# wt_dest SRC DEST WT: where WT, a linked worktree of the clone at SRC, goes when
# the clone moves to DEST (nothing, when it stays): the worktrees beside SRC,
# their names starting with its, follow it to beside DEST.
wt_dest() {
  local sdir ddir
  sdir=$(dirname "$1") ddir=$(dirname "$2")
  if [ "$(dirname "$3")" = "$sdir" ] && [[ $(basename "$3") == "$(basename "$1")"* ]] && [ "$sdir" != "$ddir" ]; then
    printf '%s/%s\n' "$ddir" "$(basename "$3")"
  fi
}
move_clone() {
  local src=$1 dest=$2 wt new ddir repair=() wts=()
  moved_wts=() old_wts=()
  ddir=$(dirname "$dest")
  mapfile -t wts < <(wt_list "$src")
  [ "$dry" = true ] || mkdir -p -- "$ddir" || return 1
  # Empty folders left at DEST (see in_way) go, so that it can take the clone.
  if [ -d "$dest" ] && [ -n "$(ls -A "$dest")" ]; then
    act "remove the empty folders in $(tilde "$dest")" find "$dest" -mindepth 1 -depth -type d -empty -delete || return 1
  fi
  act "move $(tilde "$src") to $(tilde "$dest")" mv -T -- "$src" "$dest" || return 1
  for wt in "${wts[@]}"; do
    [ -n "$wt" ] || continue
    new=$(wt_dest "$src" "$dest" "$wt")
    if [ -n "$new" ]; then
      if [ -e "$new" ]; then
        echo "$(tilde "$new") is in the way: its worktree stays at $(tilde "$wt")"
        repair+=("$wt")
        continue
      fi
      act "move its worktree $(tilde "$wt") to $(tilde "$new")" mv -T -- "$wt" "$new" || return 1
      moved_wts+=("$new")
      old_wts+=("$wt")
      repair+=("$new")
    else
      repair+=("$wt")
    fi
  done
  if [ ${#repair[@]} -gt 0 ]; then
    act "repair its worktrees' links" git -C "$dest" worktree repair -- "${repair[@]}" 2>/dev/null || return 1
  fi
  if [ -f "$src/.envrc" ] || [ -f "$dest/.envrc" ]; then
    echo "note: direnv knows a directory by its path: run direnv allow in $(tilde "$dest")"
  fi
}

# unsafe DIR: say why deleting the clone at DIR would lose something, and
# succeed; fail when everything in it is on a remote.
unsafe() {
  local d=$1 n
  # Without git's submodule recursion: it reaches a member's member only in the
  # absorbed layout, and would fail here on one kept like a clone (see repos).
  if ! git -C "$d" fetch -q --all --prune --no-recurse-submodules 2>/dev/null; then
    echo "the fetch failed, so what the remote has is not known"
    return 0
  fi
  n=$(git -C "$d" status --porcelain | grep -c . || true)
  if [ "$n" -ne 0 ]; then
    echo "$n uncommitted or untracked path(s)"
    return 0
  fi
  n=$(git -C "$d" rev-list --count --branches --not --remotes)
  if [ "$n" -ne 0 ]; then
    echo "$n commit(s) on no remote branch"
    return 0
  fi
  if [ -n "$(git -C "$d" stash list)" ]; then
    echo "it has stashes"
    return 0
  fi
  if [ "$(git -C "$d" worktree list | wc -l)" -gt 1 ]; then
    echo "it has linked worktrees"
    return 0
  fi
  return 1
}

# register_now GROUPDIR NAME PATH URL BRANCH: record the clone at PATH as a
# member kept like a clone, and selected here.
register_now() {
  local gd=$1 name=$2 path=$3 url=$4 branch=$5 out
  # With a repository already at PATH, git takes it in place (its .git stays
  # a directory) and does not contact the remote.
  out=$(git -C "$gd" submodule add -q ${branch:+-b "$branch"} --name "$name" -- "$url" "$path" 2>&1) || {
    echo "group: git submodule add failed: $(grep -m 1 . <<<"$out")" >&2
    return 1
  }
  git -C "$gd" config -f .gitmodules "submodule.$name.ignore" all &&
    git -C "$gd" config -f .gitmodules "submodule.$name.update" none &&
    git -C "$gd" config "submodule.$name.active" true
}
register_member() { # register_member GROUPDIR NAME PATH URL BRANCH
  act "record $2 ($3) in $(tilde "$1") as a member, kept like a clone" register_now "$@" || return 1
  commit_paths "$1" "chore(group): add $2" .gitmodules "$3" || return 1
  note_carry "$1" "$2" true
}
note_carry() { # note_carry GROUPDIR NAME true|false: the store's list, when there is a store
  store_on || return 0
  if [ "$dry" = true ]; then
    if [ "$3" = true ]; then echo "would record in the store that $host carries $2"; else echo "would take $2 out of the store's list for $host"; fi
  else
    store_note_choice "$1" "$2" "$3"
  fi
}
register_local() { # register_local GROUPDIR NAME PATH
  act "record $2 ($3) in $(tilde "$1") as a local-only member" git -C "$1" config -f .gitmodules "local.$2.path" "$3" || return 1
  act "hide /$3/ in its .gitignore" line_add "$1/.gitignore" "/$3/" || return 1
  commit_paths "$1" "chore(group): add $2 (local only)" .gitmodules .gitignore
}
exclude_worktrees() { # exclude_worktrees GROUPDIR: the moved worktrees in the group's info/exclude
  local wt
  for wt in "${moved_wts[@]}"; do
    case $wt in
      "$1"/*) act "hide its worktree /${wt#"$1"/}/ in $(tilde "$1")'s info/exclude" line_add "$(exclude_file "$1")" "/${wt#"$1"/}/" ;;
    esac
  done
}

# local_to_member GROUPDIR NAME PATH: a local-only member whose clone has a
# remote now becomes an ordinary member.
local_to_member() {
  local gd=$1 name=$2 path=$3 url branch
  url=$(git -C "$gd/$path" config --get remote.origin.url 2>/dev/null)
  [ -n "$url" ] || [ "$dry" = true ] || die 1 "$path has no remote yet: group publish $path gives it one"
  branch=$(git -C "$gd/$path" symbolic-ref --short -q HEAD) || die 1 "$path is on no branch: check its branch out first"
  act "drop the local-only entry $name" git -C "$gd" config -f .gitmodules --remove-section "local.$name" || return 1
  act "stop hiding /$path/ in its .gitignore" line_drop "$gd/.gitignore" "/$path/" || return 1
  act "record $name ($path) as a member, kept like a clone" register_now "$gd" "$name" "$path" "${url:-<its new remote>}" "$branch" || return 1
  commit_paths "$gd" "chore(group): $name is a member now (it has a remote)" .gitmodules .gitignore "$path" || return 1
  note_carry "$gd" "$name" true
}

keep_now() { # keep_now GROUPDIR NAME
  git -C "$1" config -f .gitmodules "submodule.$2.ignore" all &&
    git -C "$1" config -f .gitmodules "submodule.$2.update" none
}

# keep_member GROUPDIR NAME PATH: an ordinary submodule becomes a member kept
# like a clone: `ignore = all`, `update = none`, its own .git, on its branch.
keep_member() {
  local gd=$1 name=$2 path=$3
  if [ "$(gm "$gd" "$name" ignore)" = all ] && [ "$(gm "$gd" "$name" update)" = none ]; then
    echo "$path: a member already, kept like a clone"
  else
    act "keep $name like a clone (ignore = all, update = none)" keep_now "$gd" "$name" || return 1
    commit_paths "$gd" "chore(group): keep $name like a clone" .gitmodules || return 1
  fi
  if present "$gd/$path"; then
    unabsorb "$gd/$path" || return 1
    [ "$dry" = true ] || onto_branch "$gd/$path" "$(gm "$gd" "$name" branch || true)" "$path"
  fi
}

# container DIR: "kind<TAB>groupdir<TAB>name<TAB>path" of the entry that holds the
# repository at DIR: a member (git's superproject), or a local-only member of
# the group around it; fails when none does.
container() {
  local d=$1 sp up rel name path
  sp=$(git -C "$d" rev-parse --show-superproject-working-tree 2>/dev/null)
  if [ -n "$sp" ]; then
    rel=${d#"$sp"/}
    while IFS=$'\t' read -r name path; do
      if [ "$path" = "$rel" ]; then
        printf 'member\t%s\t%s\t%s\n' "$sp" "$name" "$path"
        return 0
      fi
    done < <(members "$sp")
  fi
  up=$(git -C "$(dirname "$d")" rev-parse --show-toplevel 2>/dev/null) || return 1
  [ -f "$up/.gitmodules" ] || return 1
  rel=${d#"$up"/}
  while IFS=$'\t' read -r name path; do
    if [ "$path" = "$rel" ]; then
      printf 'local\t%s\t%s\t%s\n' "$up" "$name" "$path"
      return 0
    fi
  done < <(locals "$up")
  return 1
}

# group_around PATH: the group a new repository at PATH would be in (the
# repository around the nearest directory of it that exists, when that is a
# group); nothing when none; exit 1 when it is a repository that is not one.
group_around() {
  local d up
  d=$(dirname "$1")
  while [ ! -d "$d" ]; do d=$(dirname "$d"); done
  up=$(git -C "$d" rev-parse --show-toplevel 2>/dev/null) || return 0
  [ -f "$up/.gitmodules" ] || die 1 "$(tilde "$1") would be inside $(tilde "$up"), which is not a group"
  printf '%s\n' "$up"
}

taken() { # taken GROUPDIR NAME PATH: exit 1 if an entry has that name or path
  local kind name path
  while IFS=$'\t' read -r kind name path; do
    [ -n "$kind" ] || continue
    [ "$name" != "$2" ] || die 1 "$(tilde "$1") already has an entry called $2 ($kind)"
    [ -z "$path" ] || [ "$path" != "$3" ] || die 1 "$(tilde "$1") already has an entry at $3 ($kind $name)"
  done < <(entries "$1")
}

# --- a clone two groups record: a folder made a group over clones the group
# around it holds. A clone has one parent, but `container` asks git for the
# clone's superproject, which is the inner group as soon as it has the entry, so
# nothing noticed that the outer one still had it, and `publish` of the inner
# stopped at `git submodule add` (the outer's index holding paths below it).

# held_below GROUPDIR REL: "kind<TAB>name<TAB>path" of the entries (members and
# local-only ones) of the group at GROUPDIR whose path is REL or below it.
held_below() {
  local kind name path
  while IFS=$'\t' read -r kind name path; do
    [ -n "$path" ] || continue
    case $path in "$2" | "$2"/*) printf '%s\t%s\t%s\n' "$kind" "$name" "$path" ;; esac
  done < <(entries "$1")
}

# held_above DIR GROUPDIR: the first group above GROUPDIR (the nearest, then
# outward) that records the clone at DIR as an entry of its own, as
# "kind<TAB>groupdir<TAB>name<TAB>path"; fails when none does.
held_above() {
  local d=$1 up=$2 next kind name path
  while next=$(git -C "$(dirname "$up")" rev-parse --show-toplevel 2>/dev/null) && [ -n "$next" ] && [ "$next" != "$up" ]; do
    up=$next
    case $d in "$up"/*) ;; *) return 1 ;; esac
    [ -f "$up/.gitmodules" ] || continue
    while IFS=$'\t' read -r kind name path; do
      [ -n "$path" ] && [ "$path" = "${d#"$up"/}" ] || continue
      printf '%s\t%s\t%s\t%s\n' "$kind" "$up" "$name" "$path"
      return 0
    done < <(entries "$up")
  done
  return 1
}

# guard_release GROUPDIR: exit 1 unless GROUPDIR can let an entry go as a commit
# of its own: it can take a commit (guard), and has nothing staged. The commit
# takes the whole index: git cannot commit "only" a path that has left the index
# and is still on disk, it adds the clone back as a link.
guard_release() {
  guard "$1"
  git -C "$1" diff --cached --quiet 2>/dev/null ||
    die 1 "$(tilde "$1"): not changed: it has staged changes (commit or unstage them first: the commit that lets an entry go takes the whole index)"
}

# release_entry GROUPDIR KIND NAME PATH NEWGROUP CLONE: GROUPDIR records the
# clone at CLONE, which NEWGROUP, a group inside it, records now: take its own
# entry out (a member's index entry and .gitmodules section, or a local-only
# entry and its ignore line) as one commit. The clone stays where it is, and the
# exclude lines GROUPDIR kept for its worktrees go.
release_entry() {
  local gd=$1 kind=$2 name=$3 path=$4 ng=$5 clone=$6 wt f out msg
  msg="chore(group): $path is in the group ${ng#"$gd"/} now"
  case $kind in
    member)
      act "take $name ($path) out of $(tilde "$gd"): $(tilde "$ng") holds it now" deregister_now "$gd" "$name" "$path" || return 1
      if [ "$dry" = false ] && [ -n "$(git -C "$gd" ls-files -- "$path")" ]; then
        echo "group: $(tilde "$gd"): $path is still in its index" >&2
        return 1
      fi
      ;;
    local)
      act "forget the local-only entry $name in $(tilde "$gd"): $(tilde "$ng") holds it now" \
        git -C "$gd" config -f .gitmodules --remove-section "local.$name" || return 1
      act "stop hiding /$path/ in its .gitignore" line_drop "$gd/.gitignore" "/$path/" || return 1
      ;;
  esac
  if [ "$dry" = true ]; then
    echo "would commit in $(tilde "$gd"): $msg"
    return 0
  fi
  if present "$clone"; then
    while IFS= read -r wt; do
      case $wt in "$gd"/*) line_drop "$(exclude_file "$gd")" "/${wt#"$gd"/}/" ;; esac
    done < <(git -C "$clone" worktree list --porcelain 2>/dev/null | awk '/^worktree / { print substr($0, 10) }' | tail -n +2)
  fi
  for f in .gitmodules .gitignore; do
    if [ -e "$gd/$f" ] || git -C "$gd" ls-files --error-unmatch -- "$f" >/dev/null 2>&1; then
      git -C "$gd" add -A -- "$f" || return 1
    fi
  done
  if out=$(git -C "$gd" commit -q -m "$msg" 2>&1); then
    echo "commit in $(tilde "$gd"): $msg"
  else
    echo "group: $(tilde "$gd"): the commit failed: $(grep -m 1 . <<<"$out")" >&2
    return 1
  fi
  if [ "$kind" = member ] && store_on && store_carry "$(group_key "$gd")" | grep -qxF -- "$name"; then
    note_carry "$gd" "$name" false
  fi
}

# guard_above DIR GROUPDIR: guard_release of every group above GROUPDIR that
# records the clone at DIR, so that a refusal comes before anything is changed.
guard_above() {
  local d=$1 up=$2 r ugd
  while r=$(held_above "$d" "$up"); do
    ugd=$(cut -f2 <<<"$r")
    guard_release "$ugd"
    up=$ugd
  done
}

# release_above DIR GROUPDIR: every group above GROUPDIR that records the clone
# at DIR lets it go, the nearest first (see release_entry).
release_above() {
  local d=$1 gd=$2 up=$2 r kind ugd name path
  while r=$(held_above "$d" "$up"); do
    IFS=$'\t' read -r kind ugd name path <<<"$r"
    release_entry "$ugd" "$kind" "$name" "$path" "$gd" "$d" || return 1
    up=$ugd
  done
}

add_cmd() {
  local kind=member name="" branch="" src="" path=""
  while [ $# -gt 0 ]; do
    case $1 in
      -n | --dry-run) dry=true ;;
      --local) kind=local ;;
      --reference) kind=reference ;;
      --name)
        [ $# -ge 2 ] || usage
        name=$2
        shift
        ;;
      --branch)
        [ $# -ge 2 ] || usage
        branch=$2
        shift
        ;;
      -*) usage ;;
      *)
        if [ -z "$src" ]; then src=$1; elif [ -z "$path" ]; then path=${1%/}; else usage; fi
        ;;
    esac
    shift
  done
  [ -n "$src" ] || usage
  case $path in /* | *..* | .) die 64 "$path: give a plain path inside the group" ;; esac
  resolve_top "$start" exact
  guard "$top"
  if [ "$kind" = reference ]; then
    add_reference "$top" "$src" "$name"
  else
    add_member "$top" "$kind" "$src" "$path" "$name" "$branch"
  fi
}

# add_reference GROUPDIR SOURCE NAME: SOURCE is a clone (its origin), OWNER/NAME
# (on GitHub) or a url.
add_reference() {
  local gd=$1 src=$2 name=$3 url key n u
  if [ -d "$src" ] && present "$src"; then
    url=$(git -C "$src" config --get remote.origin.url) || die 1 "$src has no remote: a reference names a repository by its url"
  elif [[ $src =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then
    url=https://github.com/$src
  else
    url=$src
  fi
  key=$(url_key "$url")
  [ -n "$key" ] || die 64 "$src: not a clone, OWNER/NAME or a url"
  [ "$key" != "$(group_key "$gd")" ] || die 1 "a group cannot refer to itself"
  [ -n "$name" ] || name=${key#*/}
  while IFS=$'\t' read -r n u; do
    if [ -n "$n" ] && [ "$(url_key "$u")" = "$key" ]; then
      echo "$(tilde "$gd"): $n already refers to $key"
      return 0
    fi
  done < <(references "$gd")
  taken "$gd" "$name" ""
  act "record $name in $(tilde "$gd") as a reference to $key" git -C "$gd" config -f .gitmodules "reference.$name.url" "$url" || exit 1
  commit_paths "$gd" "chore(group): refer to $name ($key)" .gitmodules || exit 1
}

# add_member GROUPDIR KIND SOURCE PATH NAME BRANCH: KIND member or local; SOURCE
# an entry of the group already (kept like a clone from now on, or a local-only
# one that has a remote now), a clone on this machine (moved in when it is
# outside the group), or a url (cloned in).
add_member() {
  local gd=$1 kind=$2 src=$3 path=$4 name=$5 branch=$6 url="" dir="" r look=$3
  # An entry of the group already, named or given by its directory.
  if [ -d "$src" ]; then
    r=$(realpath -- "$src")
    case $r in "$gd"/*) look=${r#"$gd"/} ;; esac
  fi
  if find_member "$gd" "$look" 2>/dev/null && [ "$fm_dir" = "$gd" ]; then
    [ "$fm_kind" = reference ] || guard_above "$gd/$fm_path" "$gd"
    case $kind/$fm_kind in
      member/member) keep_member "$gd" "$fm_name" "$fm_path" || exit 1 ;;
      member/local) local_to_member "$gd" "$fm_name" "$fm_path" || exit 1 ;;
      local/local) echo "$fm_path: a local-only member already" ;;
      local/member) die 1 "$fm_path is a member with a remote already" ;;
      */reference) die 1 "$src is a reference: group remove it first" ;;
    esac
    # Run again after a refusal: a group above that holds the clone still lets it go.
    release_above "$gd/$fm_path" "$gd" || exit 1
    return 0
  fi
  if [ -d "$src" ] && [ -e "$src/.git" ]; then
    dir=$(realpath -- "$src")
    case $(repo_kind "$dir") in
      worktree) die 1 "$(tilde "$dir") is a linked worktree: add the repository it belongs to (its worktrees beside it come along)" ;;
      absorbed) die 1 "$(tilde "$dir") is a submodule of another repository: group move moves it between groups" ;;
    esac
    [ "$dir" != "$gd" ] || die 1 "a group cannot be its own member"
    case $gd in "$dir"/*) die 1 "$(tilde "$dir") holds the group: it cannot be its member" ;; esac
    if r=$(container "$dir"); then
      die 1 "$(tilde "$dir") is an entry of $(tilde "$(cut -f2 <<<"$r")") already: group move moves it between groups"
    fi
    case $dir in
      "$gd"/*)
        [ -z "$path" ] || [ "$path" = "${dir#"$gd"/}" ] || die 1 "$(tilde "$dir") is in the group already, at ${dir#"$gd"/}: group move moves it"
        path=${dir#"$gd"/}
        ;;
      *) [ -n "$path" ] || path=$(basename "$dir") ;;
    esac
    if [ "$kind" = member ]; then
      url=$(git -C "$dir" config --get remote.origin.url) ||
        die 1 "$(tilde "$dir") has no remote: --local adds it as a local-only member, or group publish gives it one first"
      branch=$(git -C "$dir" symbolic-ref --short -q HEAD) || die 1 "$(tilde "$dir") is on no branch: check its branch out first"
    fi
  else
    [ "$kind" = member ] || die 1 "--local takes a clone on this machine: $src is not one"
    # Not an entry, not a clone: only a url is left, and a bare name is not one.
    case $src in
      *://* | *@*:* | /* | ./* | ../* | *.git) ;;
      *) die 2 "$(tilde "$gd") has no entry called $src, and it is no clone or url (a url looks like https://... or git@host:...)" ;;
    esac
    url=$src
    [ -n "$path" ] || path=$(basename "${url%/}" .git)
  fi
  [ -n "$name" ] || name=$path
  taken "$gd" "$name" "$path"
  local target=$gd/$path
  if [ "$dir" != "$target" ] && in_way "$target"; then
    die 1 "$(tilde "$target") is in the way"
  fi
  # A clone already where it is to be a member of this group may be held by a
  # group above it (the folder was one of that group's, and became this one).
  [ -z "$dir" ] || [ "$dir" != "$target" ] || guard_above "$dir" "$gd"
  if [ -n "$dir" ] && [ "$dir" != "$target" ]; then
    move_clone "$dir" "$target" || exit 1
    exclude_worktrees "$gd"
  elif [ -z "$dir" ]; then
    act "clone $url into $(tilde "$target")" git clone -q ${branch:+--branch "$branch"} -- "$url" "$target" || exit 1
    [ "$dry" = true ] || branch=$(git -C "$target" symbolic-ref --short -q HEAD)
  fi
  if [ "$kind" = local ]; then
    register_local "$gd" "$name" "$path" || exit 1
  else
    register_member "$gd" "$name" "$path" "$url" "$branch" || exit 1
  fi
  [ -z "$dir" ] || [ "$dir" != "$target" ] || release_above "$dir" "$gd" || exit 1
}

remove_cmd() {
  local to="" drop=false arg="" r
  while [ $# -gt 0 ]; do
    case $1 in
      -n | --dry-run) dry=true ;;
      --drop) drop=true ;;
      --to)
        [ $# -ge 2 ] || usage
        to=$2
        shift
        ;;
      -*) usage ;;
      *)
        [ -z "$arg" ] || usage
        arg=$1
        ;;
    esac
    shift
  done
  [ -n "$arg" ] || usage
  [ -z "$to" ] || [ "$drop" = false ] || usage
  resolve_top "$start" exact
  find_member "$top" "$arg"
  r=$?
  if [ "$r" -ne 0 ]; then
    [ "$r" -eq 2 ] || echo "group: no entry of $top is called $arg" >&2
    exit 2
  fi
  guard "$fm_dir"
  [ -z "$to" ] || to=$(realpath -m -- "$to")
  remove_entry "$fm_dir" "$fm_kind" "$fm_name" "$fm_path" "$to" "$drop" || exit 1
}

# move_out GROUPDIR PATH DEST: move the clone at PATH out of the group to DEST,
# with its worktrees beside it, which the group's info/exclude then forgets.
move_out() {
  local gd=$1 path=$2 dest=$3 wt
  if in_way "$dest"; then
    die 1 "$(tilde "$dest") is in the way"
  fi
  case $dest in "$gd/$path"/*) die 1 "cannot move $(tilde "$gd/$path") into itself" ;; esac
  move_clone "$gd/$path" "$dest" || return 1
  for wt in "${old_wts[@]}"; do
    case $wt in
      "$gd"/*) act "forget /${wt#"$gd"/}/ in $(tilde "$gd")'s info/exclude" line_drop "$(exclude_file "$gd")" "/${wt#"$gd"/}/" ;;
    esac
  done
}

deregister_now() { # deregister_now GROUPDIR NAME PATH
  git -C "$1" rm -q --cached --ignore-unmatch -- "$3" >/dev/null 2>&1
  # `git rm` refuses while .gitmodules has unstaged changes, and says nothing here:
  # the plumbing does not look at them.
  git -C "$1" update-index --force-remove -- "$3" >/dev/null 2>&1
  git -C "$1" config -f .gitmodules --remove-section "submodule.$2" 2>/dev/null
  git -C "$1" config --remove-section "submodule.$2" 2>/dev/null
  return 0
}
delete_checkout() { # delete_checkout DIR: the checkout, leaving the empty directory git leaves for a member not here
  local d=${1:?}
  rm -rf -- "$d" && mkdir -p -- "$d"
}
drop_empty_dir() { # drop_empty_dir DIR: remove DIR when it is an empty directory
  local d=${1:?}
  if [ -d "$d" ] && [ -z "$(ls -A "$d")" ]; then rmdir -- "$d"; fi
  return 0
}

# remove_entry GROUPDIR KIND NAME PATH TO DROP: take an entry out of the group.
# A clone checked out here is moved to TO, or with DROP deleted (only a member's,
# and only when everything in it is on a remote); one of the two is needed.
remove_entry() {
  local gd=$1 kind=$2 name=$3 path=$4 to=$5 drop=$6 why
  case $kind in
    reference)
      act "forget the reference $name in $(tilde "$gd")" git -C "$gd" config -f .gitmodules --remove-section "reference.$name" || return 1
      commit_paths "$gd" "chore(group): stop referring to $name" .gitmodules
      ;;
    local)
      if present "$gd/$path"; then
        [ "$drop" = false ] || die 1 "$path is local only: it is on no remote, so it is never deleted (--to DIR moves it out)"
        [ -n "$to" ] || die 1 "$path is checked out here: --to DIR moves it out of the group"
        move_out "$gd" "$path" "$to" || return 1
      fi
      act "drop the local-only entry $name from $(tilde "$gd")" git -C "$gd" config -f .gitmodules --remove-section "local.$name" || return 1
      act "stop hiding /$path/ in its .gitignore" line_drop "$gd/.gitignore" "/$path/" || return 1
      commit_paths "$gd" "chore(group): remove $name (local only)" .gitmodules .gitignore
      ;;
    member)
      if present "$gd/$path"; then
        if [ -n "$to" ]; then
          unabsorb "$gd/$path" || return 1
          move_out "$gd" "$path" "$to" || return 1
        elif [ "$drop" = true ]; then
          if why=$(unsafe "$gd/$path"); then die 1 "$path: not deleted: $why"; fi
          act "delete the checkout $(tilde "$gd/$path") (all of it is on a remote)" delete_checkout "$gd/$path" || return 1
        else
          die 1 "$path is checked out here: --to DIR keeps the clone elsewhere, --drop deletes it (only when all of it is on a remote)"
        fi
      fi
      [ "$dry" = true ] || drop_empty_dir "$gd/$path"
      act "take $name ($path) out of $(tilde "$gd")" deregister_now "$gd" "$name" "$path" || return 1
      commit_paths "$gd" "chore(group): remove $name" .gitmodules "$path" || return 1
      if store_on && store_carry "$(group_key "$gd")" | grep -qxF -- "$name"; then
        note_carry "$gd" "$name" false
      fi
      ;;
  esac
}

drop_cmd() {
  local args=() arg r why rc=0
  while [ $# -gt 0 ]; do
    case $1 in
      -n | --dry-run) dry=true ;;
      -*) usage ;;
      *) args+=("$1") ;;
    esac
    shift
  done
  [ ${#args[@]} -gt 0 ] || usage
  resolve_top "$start" exact
  for arg in "${args[@]}"; do
    find_member "$top" "$arg"
    r=$?
    if [ "$r" -ne 0 ]; then
      [ "$r" -eq 2 ] || echo "group: no member of $top is called $arg" >&2
      rc=2
      continue
    fi
    if [ "$fm_kind" != member ]; then
      echo "group: $arg is a $fm_kind entry: only a member with a remote is dropped" >&2
      rc=1
      continue
    fi
    if present "$fm_dir/$fm_path" && why=$(unsafe "$fm_dir/$fm_path"); then
      echo "$arg: not dropped: $why"
      rc=1
      continue
    fi
    act "deselect $arg" git -C "$fm_dir" config "submodule.$fm_name.active" false || rc=1
    note_carry "$fm_dir" "$fm_name" false || rc=1
    if present "$fm_dir/$fm_path"; then
      act "delete its checkout $(tilde "$fm_dir/$fm_path") (all of it is on a remote; group select and sync bring it back)" \
        delete_checkout "$fm_dir/$fm_path" || rc=1
    fi
  done
  return "$rc"
}

new_now() { # new_now DIR NAME: make DIR (empty, or holding what is there already) a repository that is an empty group, committed
  local d=$1 paths=(.gitmodules)
  mkdir -p -- "$d" && git -C "$d" init -q -b main || return 1
  # A README already there is left as it is (and not committed: it is the author's).
  if [ ! -e "$d/README.md" ]; then
    cat >"$d/README.md" <<README
# $2

A group of repositories, kept with \`group\` (dots): each member is a
repository of its own, recorded here as a submodule but kept like an ordinary
clone. \`group status -r\` shows the tree, \`group add\` adds a member.
README
    paths+=(README.md)
  fi
  # shellcheck disable=SC2016 # literal backticks
  printf '# The members of this group: see `group status`, and `group add` to add one.\n' >"$d/.gitmodules"
  git -C "$d" add -- "${paths[@]}" && git -C "$d" commit -q -m "feat: start the $2 group" -- "${paths[@]}"
}

# adopt DIR: register every repository directly inside the group at DIR, in
# place: a clone with a remote as a member, one without as a local-only member;
# a linked worktree is hidden in the group's info/exclude (its repository comes
# along wherever it moves); anything else is said and left as it is. Each is a
# `group add` of its own (a subshell, so that one refusal does not stop the
# rest). Returns 1 when any was refused.
adopt() {
  local d=$1 c rc=0 kind held r
  for c in "$d"/* "$d"/.[!.]*; do
    [ -d "$c" ] || continue
    [ "$(basename "$c")" != .git ] || continue
    case $(repo_kind "$c") in
      repo)
        kind=member
        git -C "$c" config --get remote.origin.url >/dev/null || kind=local
        if [ "$dry" = true ] && [ ! -e "$d/.git" ]; then
          held=""
          if r=$(held_above "$c" "$d"); then held=", and take it out of $(tilde "$(cut -f2 <<<"$r")")"; fi
          echo "would add $(basename "$c") as a $( [ $kind = local ] && echo "local-only member (it has no remote)" || echo member), in place$held"
        else
          (add_member "$d" "$kind" "$c" "" "" "") || rc=1
        fi
        ;;
      worktree)
        act "hide the worktree /$(basename "$c")/ in $(tilde "$d")'s info/exclude" \
          line_add "$d/.git/info/exclude" "/$(basename "$c")/"
        ;;
      absorbed)
        echo "$(basename "$c"): a submodule of another repository: left as it is"
        ;;
      *)
        if find "$c" -mindepth 1 -maxdepth 3 -name .git -print -quit 2>/dev/null | grep -q .; then
          echo "$(basename "$c")/: not a repository, but it holds some: group new $(tilde "$c") --adopt makes it a group of them"
        else
          echo "$(basename "$c")/: not a repository: left as it is (it shows as untracked in the group)"
        fi
        ;;
    esac
  done
  return "$rc"
}

new_cmd() {
  local arg="" dir pg rel adopt_them=false already below k n p
  while [ $# -gt 0 ]; do
    case $1 in
      -n | --dry-run) dry=true ;;
      --adopt) adopt_them=true ;;
      -*) usage ;;
      *)
        [ -z "$arg" ] || usage
        arg=$1
        ;;
    esac
    shift
  done
  [ -n "$arg" ] || usage
  dir=$(realpath -m -- "$arg")
  if [ -e "$dir/.git" ] && [ -f "$dir/.gitmodules" ]; then
    echo "$(tilde "$dir"): a group already"
  elif [ -e "$dir/.git" ]; then
    die 1 "$(tilde "$dir") is a repository that is not a group (it has no .gitmodules)"
  elif [ -e "$dir" ] && [ ! -d "$dir" ]; then
    die 1 "$(tilde "$dir") is not a directory"
  elif [ -e "$dir" ] && [ -n "$(ls -A "$dir")" ] && [ "$adopt_them" = false ]; then
    die 1 "$(tilde "$dir") is not empty: --adopt makes it a group of what is in it (each repository in place)"
  fi
  pg=$(group_around "$dir") || exit 1
  [ -z "$pg" ] || guard "$pg"
  # Everything that can be refused is, before anything is made. The group around
  # may hold clones in the folder (`move` into a folder inside a group records
  # them there): each goes to the new group (adopt moves it), so it must be a
  # clone here, directly in the folder, and the group around must be able to
  # let it go. What is deeper down belongs to a group of its own first.
  already=false
  if [ -n "$pg" ]; then
    rel=${dir#"$pg"/}
    if locals "$pg" | cut -f2 | grep -qxF -- "$rel"; then already=true; else taken "$pg" "$rel" "$rel"; fi
    below=$(held_below "$pg" "$rel" | awk -F'\t' -v r="$rel" '$3 != r')
    while IFS=$'\t' read -r k n p; do
      [ -n "$k" ] || continue
      case ${p#"$rel"/} in
        */*) die 1 "$(tilde "$pg") holds $p, below $rel: make ${p%/*} a group first (group new --adopt $(tilde "$pg/${p%/*}")), innermost first" ;;
      esac
      present "$pg/$p" || die 1 "$(tilde "$pg") holds $p, which is not checked out here, so it cannot move to the new group: group -C $(tilde "$pg") remove $n first, or check it out and run this again"
    done <<<"$below"
    [ -z "$below" ] || guard_release "$pg"
  fi
  if [ ! -e "$dir/.git" ]; then
    act "make the group $(tilde "$dir") (a repository on main, with a .gitmodules$([ -e "$dir/README.md" ] || echo " and a README"))" \
      new_now "$dir" "$(basename "$dir")" || exit 1
  fi
  if [ -n "$pg" ]; then
    if [ "$already" = true ]; then
      echo "$rel: a local-only member of $(tilde "$pg") already"
    else
      register_local "$pg" "$rel" "$rel" || exit 1
    fi
  fi
  local rc=0
  # Where it lives, in this host's file, so the other hosts learn of it.
  if store_on && [ "$dry" = false ]; then
    store_note_path "$(group_key "$dir")" "$dir" &&
      store_commit "chore(groups): $host: $(group_key "$dir") at $(tilde "$dir")" || rc=1
  fi
  [ "$adopt_them" = false ] || adopt "$dir" || rc=1
  if [ -z "$(git -C "$dir" config --get remote.origin.url 2>/dev/null)" ]; then
    echo "next: group publish $(tilde "$dir") makes its GitHub repository (private) and pushes it"
  fi
  return "$rc"
}

# --- the registry entry of a published group -----------------------------------
# The devlog's registry (`registry`) has an entry for every group with a remote
# (`doctor` asks for one), and `publish` writes it once the repository exists:
# `devlog = false` (a group has no devlog folder of its own until the author
# makes one) and the standard note below, which orient prints as a rule in every
# session in the group. It goes with the author's own repositories (before the
# divider that starts the next kind, else at the end), and is committed alone in
# the devlog. Everything that could refuse it is looked at before anything is
# created; --no-registry leaves it out.
no_registry=false
# shellcheck disable=SC2016 # the backquotes are Markdown, not a command
registry_note='A group: its members are submodules kept like ordinary clones; manage them with `group` (status -r, select, sync -r; doctor for what is out of place) and `repos` or `group push|pull|fetch`, never `git submodule update` or `git submodule add` by hand. Which members a machine carries is kept by `group` in its store (dots.group.store).'
# registry_keys: the owner/name of each entry in the registry.
registry_keys() { grep -o -E '^\[repos\."[^"]+"\]' "$registry" | sed -E 's/^\[repos\."(.*)"\]$/\1/'; }
# registry_wanted DIR: whether publishing DIR means an entry: a registry is
# named and is there, and DIR is a group (it has a .gitmodules, as the prefix asks).
registry_wanted() {
  [ "$no_registry" = false ] && [ -n "$registry" ] && [ -f "$registry" ] && [ -f "$1/.gitmodules" ]
}
# registry_check DIR: die (1) when the devlog cannot take the entry's commit:
# the registry is in no repository, the repository is on no branch or in the
# middle of an operation, or registry.toml has changes that are not committed
# (the commit would take them along).
registry_check() {
  local rd rel why hint="nothing was created (--no-registry leaves the entry out)"
  registry_wanted "$1" || return 0
  rd=$(git -C "$(dirname -- "$registry")" rev-parse --show-toplevel 2>/dev/null) ||
    die 1 "$(tilde "$registry") is in no git repository, so an entry cannot be committed there: $hint"
  if why=$(busy "$rd"); then die 1 "$(tilde "$rd"): $why, so an entry cannot be committed there: $hint"; fi
  rel=$(realpath -- "$registry")
  rel=${rel#"$(realpath -- "$rd")"/}
  if [ -n "$(git -C "$rd" status --porcelain=v1 -- "$rel" 2>/dev/null)" ]; then
    die 1 "$(tilde "$registry") has changes that are not committed, which the entry's commit would take along: $hint"
  fi
}
# registry_add DIR KEY: the entry for KEY (the group at DIR), unless there is one
# already (in any case, as `doctor` reads it). Without -n, committed alone.
registry_add() {
  local key=$2 rd rel new block
  registry_wanted "$1" || return 0
  if registry_keys | grep -qixF -- "$key"; then
    echo "$(tilde "$registry"): has an entry for $key already"
    return 0
  fi
  # The name goes into a TOML key and a path: a name that GitHub would not
  # allow is not written.
  case $key in
    "" | */*/* | *[!A-Za-z0-9_./-]*)
      echo "group: $(tilde "$registry"): no entry added, $key is not an owner/name" >&2
      return 1
      ;;
  esac
  if [ "$dry" = true ]; then
    echo "would add [repos.\"$key\"] to $(tilde "$registry"), and commit it there"
    return 0
  fi
  rd=$(git -C "$(dirname -- "$registry")" rev-parse --show-toplevel) || return 1
  rel=$(realpath -- "$registry")
  rel=${rel#"$(realpath -- "$rd")"/}
  new=$(mktemp) block=$(mktemp)
  {
    # shellcheck disable=SC2016
    echo '# Added by `group publish`; edit freely.'
    printf '[repos."%s"]\n' "$key"
    echo 'devlog = false'
    printf 'notes = [\n  "%s",\n]\n' "$registry_note"
  } >"$block"
  # Before the first divider (`# ---`) after the first entry, else at the end.
  awk -v block="$block" '
    function put(   l) { while ((getline l < block) > 0) print l; done = 1 }
    /^\[repos\./ { seen = 1 }
    seen && !done && /^# ---/ { put(); print "" }
    { print }
    END { if (!done) { print ""; put() } }
  ' "$registry" >"$new"
  # Written in place (the file keeps its mode and its link), then committed alone.
  if ! cat -- "$new" >"$registry"; then
    rm -f -- "$new" "$block"
    echo "group: $(tilde "$registry"): could not be written" >&2
    return 1
  fi
  rm -f -- "$new" "$block"
  echo "added [repos.\"$key\"] to $(tilde "$registry")"
  commit_paths "$rd" "chore(registry): add $key (group publish)" "$rel"
}

publish_cmd() {
  local vis=--private owner="" name="" arg="" dir r kind="" pgd="" pname="" ppath="" branch purl rc=0
  while [ $# -gt 0 ]; do
    case $1 in
      -n | --dry-run) dry=true ;;
      --no-registry) no_registry=true ;;
      --public) vis=--public ;;
      --owner)
        [ $# -ge 2 ] || usage
        owner=$2
        shift
        ;;
      --name)
        [ $# -ge 2 ] || usage
        name=$2
        shift
        ;;
      -*) usage ;;
      *)
        [ -z "$arg" ] || usage
        arg=$1
        ;;
    esac
    shift
  done
  dir=$(git -C "${arg:-$start}" rev-parse --show-toplevel 2>/dev/null) || die 2 "${arg:-$start} is not in a git repository"
  if r=$(container "$dir"); then
    IFS=$'\t' read -r kind pgd pname ppath <<<"$r"
  fi
  # A local-only member becomes a member by `git submodule add`, which git
  # refuses while the group's index holds paths below it (clones it held before
  # the folder became a group): that would be found out after the GitHub
  # repository was made, so it is asked first.
  if [ "$kind" = local ]; then
    local below n cmds=""
    below=$(git -C "$pgd" ls-files -- "$ppath/" 2>/dev/null)
    if [ -n "$below" ]; then
      n=$(grep -c . <<<"$below")
      while IFS= read -r r; do
        cmds+=$'\n'"  group -C $(tilde "$dir") add $(tilde "$pgd/$r")"
      done < <(head -n 5 <<<"$below")
      die 1 "$(tilde "$pgd") records $n path$([ "$n" -eq 1 ] || echo s) below $ppath in its index ($(head -n 5 <<<"$below" | paste -sd, - | sed 's/,/, /g')$([ "$n" -le 5 ] || echo ", ...")), so $ppath cannot become its member: git refuses. Nothing was created. They belong to $ppath now; let $(tilde "$pgd") go of each (a clone not checked out here: group -C $(tilde "$pgd") remove NAME):$cmds"
    fi
  fi
  if git -C "$dir" config --get remote.origin.url >/dev/null; then
    local up=true
    git -C "$dir" rev-parse -q --verify '@{u}' >/dev/null 2>&1 || up=false
    [ "$kind" = local ] || [ "$up" = false ] || die 1 "$(tilde "$dir") has a remote already (origin): nothing to publish"
    registry_check "$dir"
    echo "$(tilde "$dir"): published already"
    # Run again after an interruption (a refused push): the push, and the
    # store's key, which follows the remote, may still be to do.
    if [ "$up" = false ]; then
      branch=$(git -C "$dir" symbolic-ref --short -q HEAD) || die 1 "$(tilde "$dir") is on no branch"
      act "push $branch to it" git -C "$dir" push -q -u origin "$branch" || exit 1
    fi
    store_rekey "path:${dir#"$HOME"/}" "$(group_key "$dir")"
    registry_add "$dir" "$(group_key "$dir")" || rc=1
  else
    branch=$(git -C "$dir" symbolic-ref --short -q HEAD) || die 1 "$(tilde "$dir") is on no branch"
    local oldkey
    oldkey=$(group_key "$dir")
    if [ -z "$name" ]; then
      name=$(basename "$dir")
      # A group's repository is named with the prefix (so `research` does not
      # take a name a project would want); any other keeps its folder's name.
      if [ -n "$publish_prefix" ] && [ -f "$dir/.gitmodules" ]; then
        case $name in "$publish_prefix"*) ;; *) name=$publish_prefix$name ;; esac
      fi
    fi
    if [ -z "$owner" ] && [ -n "$pgd" ]; then
      purl=$(git -C "$pgd" config --get remote.origin.url 2>/dev/null || true)
      [ -z "$purl" ] || owner=$(url_key "$purl" | cut -d/ -f1)
    fi
    [ -n "$owner" ] || owner=$("${GROUP_GH:-gh}" api user --jq .login 2>/dev/null) || true
    [ -n "$owner" ] || die 1 "whose repository? give --owner (gh could not say who you are)"
    [ -z "$pgd" ] || guard "$pgd"
    registry_check "$dir"
    act "create the GitHub repository $owner/$name (${vis#--}), as the remote origin" \
      "${GROUP_GH:-gh}" repo create "$owner/$name" "$vis" --source "$dir" --remote origin || exit 1
    act "push $branch to it" git -C "$dir" push -q -u origin "$branch" || exit 1
    # Its key in the store was its path; with a remote it is OWNER/NAME.
    if [ "$dry" = true ]; then
      store_rekey "$oldkey" "$owner/$name"
      registry_add "$dir" "$owner/$name" || rc=1
    else
      store_rekey "$oldkey" "$(group_key "$dir")"
      registry_add "$dir" "$(group_key "$dir")" || rc=1
    fi
  fi
  if [ "$kind" = local ]; then
    guard "$pgd"
    local_to_member "$pgd" "$pname" "$ppath" || exit 1
  fi
  return "$rc"
}

# mentions OLD NEW: where the files and directories in GROUP_MENTIONS
# (`dots.group.mentions`, one per line) still name the old place of a moved
# repository: its path (absolute, or from ~) and its `repos` ID (its path under
# GROUP_REPOS_ROOT, default ~/Documents/git).
mentions() {
  local old=$1 new=$2 root=$repos_root pats=() p esc m found="" n
  echo "repos ID: ${old#"$root"/} -> ${new#"$root"/}"
  [ -n "$mention_places" ] || return 0
  pats=("$old" "$(tilde "$old")")
  case $old in "$root"/*) pats+=("${old#"$root"/}") ;; esac
  while IFS= read -r m; do
    [ -n "$m" ] && [ -e "$m" ] || continue
    for p in "${pats[@]}"; do
      esc=$(sed 's/[][\.*^$+?(){}|/-]/\\&/g' <<<"$p")
      found+=$(grep -rnHE --exclude-dir=.git -- "(^|[^A-Za-z0-9_.-])$esc(\$|[^A-Za-z0-9_.-])" "$m" 2>/dev/null)$'\n'
    done
  done <<<"$mention_places"
  found=$(grep . <<<"$found" | sort -u)
  if [ -n "$found" ]; then
    n=$(grep -c . <<<"$found")
    echo "these still name the old place (update them):"
    head -n 30 <<<"$found" | cut -c1-200 | sed 's/^/  /'
    [ "$n" -le 30 ] || echo "  ... and $((n - 30)) more"
  fi
}

# --- prose: text that names places (`dots.group.prose`) --------------------------
#
# The devlog and Claude Code's memory notes are written about repositories, and
# name where they are (`~/Documents/git/thecathe/epi`). Most of that is history:
# what was true when it was written. `doctor --prose` reports only text meant to
# be true now, and only a path under the repos root whose repository is gone from
# there and cloned elsewhere under the same name (a worktree that is finished, a
# GitHub name, a file a repository no longer has are not drift). Nothing in prose
# is ever rewritten: it is read by a person.
#
# What is history is decided by the page's structure, never by a marker put in it:
#  - a heading with a date in it (2026-12-03), and what is under it up to the next
#    heading of the same or a higher level;
#  - a paragraph, list item or table row whose first words are a date;
#  - a line with a date before the place on it ("on 2026-11-25 the user said ...");
#  - a line that says `group doctor: ignore`.
# A heading inside a code fence is not one. Front matter is read like any lines.
date_re='(^|[^0-9])20[0-9][0-9]-[01][0-9]-[0-3][0-9]($|[^0-9])'
dated_text() { [[ $1 =~ $date_re ]]; } # dated_text TEXT: TEXT has a date in it
# dated_before TEXT PLACE...: TEXT has a date before the first of the places.
dated_before() {
  local t=$1 p pre best=$1
  shift
  for p in "$@"; do
    case $t in
      *"$p"*)
        pre=${t%%"$p"*}
        [ "${#pre}" -ge "${#best}" ] || best=$pre
        ;;
    esac
  done
  dated_text "$best"
}
prose_awk=$(
  cat <<'AWK'
# lead(s): s without what a list item, a quote, a table row or emphasis puts first
function lead(s) {
  sub(/^[][ \t>|*_+(-]*/, "", s)
  sub(/^[0-9]+[.)][ \t]+/, "", s)
  sub(/^[][*_(]+/, "", s)
  return s
}
{
  line = $0
  if (NR == 1 && line == "---") { fm = 1; next }
  if (fm) { if (line == "---") fm = 0; next }
  if (line ~ /^[ \t]*(```|~~~)/) {
    fence = !fence
    par = 0
    if (hist) print NR
    next
  }
  if (!fence && line ~ /^#+[ \t]/) {
    match(line, /^#+/)
    lvl = RLENGTH
    if (hist && lvl <= histlvl) hist = 0
    if (!hist && line ~ date) { hist = 1; histlvl = lvl }
    par = 0
    if (hist) print NR
    next
  }
  if (line ~ /^[ \t]*$/) { par = 0; if (hist) print NR; next }
  if (!fence) {
    if (line ~ /^([-*+]|[0-9]+[.)])[ \t]/ || line ~ /^[ \t]*\|/) par = 0
    if (!par && lead(line) ~ /^20[0-9][0-9]-[01][0-9]-[0-3][0-9]/) par = 1
  }
  if (hist || par || index(line, "group doctor: ignore")) print NR
}
AWK
)
# prose_history FILE: the numbers of the lines of FILE that are history by their
# structure, or say `group doctor: ignore`, one per line.
prose_history() { awk -v date="$date_re" "$prose_awk" "$1"; }

# glob_names PATTERN: what PATTERN expands to, one per line (nothing when it
# matches nothing). Not `compgen -G`: Nix's bash has no readline, so no compgen.
# An empty IFS keeps a name with a space whole. Run in a subshell (the caller's
# `<(...)`), so that nullglob does not stay on.
glob_names() {
  local m IFS=
  shopt -s nullglob
  # shellcheck disable=SC2086 # the pattern is expanded on purpose
  for m in $1; do printf '%s\n' "$m"; done
}
# place_files PLACES: the files in PLACES, one per line: an entry is a file, or a
# directory (its tracked files, or all of them outside .git when it is no
# repository); a `*` in an entry is expanded.
place_files() {
  local g m f exp=()
  while IFS= read -r g; do
    [ -n "$g" ] || continue
    case $g in
      *[*?[]*) mapfile -t exp < <(glob_names "$g" | LC_ALL=C sort) ;;
      *) exp=("$g") ;;
    esac
    for m in "${exp[@]}"; do
      if [ -f "$m" ]; then
        printf '%s\n' "$m"
      elif [ -d "$m" ]; then
        if [ -e "$m/.git" ]; then
          git -C "$m" ls-files -z | while IFS= read -r -d '' f; do [ -f "$m/$f" ] && printf '%s\n' "$m/$f"; done
        else
          find "$m" -name .git -prune -o -type f -print | LC_ALL=C sort
        fi
      fi
    done
  done <<<"$1"
}
mention_files() { place_files "$mention_places"; }
# prose_files: the Markdown and text files of the prose places, the `index.md`
# pages (what is said of a project at its start) first.
prose_files() {
  place_files "$prose_places" | grep -E '[.](md|markdown|txt)$' | awk '!seen[$0]++' |
    awk '{ print (($0 ~ /\/index[.]md$/) ? 0 : 1) "\t" $0 }' | sort -s -t $'\t' -k1,1n | cut -f2-
}

# place_re SPELLING...: an ERE for any of them, with no [A-Za-z0-9_.-] on either side.
place_re() {
  local alt
  alt=$(printf '%s\n' "$@" | sed 's/[][\.*^$+?(){}|]/\\&/g' | paste -sd'|' -)
  printf '%s' "(^|[^A-Za-z0-9_.-])($alt)(\$|[^A-Za-z0-9_.-])"
}
# place_spellings OLD: how a text names the place OLD: whole, from ~, and as
# $HOME/... or ${HOME}/... (one per line).
# shellcheck disable=SC2016 # the spellings are literal
place_spellings() {
  printf '%s\n' "$1" "$(tilde "$1")"
  case $1 in "$HOME"/*) printf '%s\n' "\$HOME/${1#"$HOME"/}" "\${HOME}/${1#"$HOME"/}" ;; esac
}
# nn N ONE MANY: "N ONE" or "N MANY".
nn() { if [ "$1" -eq 1 ]; then printf '%s %s' "$1" "$2"; else printf '%s %s' "$1" "$3"; fi; }

# prose_after_move OLD: after `move`, how many pages of the prose places still
# name OLD (in any of its spellings), and which lines are current-state text:
# those are the ones `doctor --prose` will list.
prose_after_move() {
  local old=$1 file line text re pages=0 nc=0 nd=0 i
  local cur=() spell=()
  [ -n "$prose_places" ] || return 0
  mapfile -t spell < <(place_spellings "$old")
  re=$(place_re "${spell[@]}")
  while IFS= read -r file; do
    grep -qE -- "$re" "$file" 2>/dev/null || continue
    pages=$((pages + 1))
    local -A hist=()
    while IFS= read -r line; do hist[$line]=1; done < <(prose_history "$file")
    while IFS=: read -r line text; do
      if [ -n "${hist[$line]:-}" ] || dated_before "$text" "${spell[@]}"; then
        nd=$((nd + 1))
      else
        nc=$((nc + 1))
        cur+=("$(tilde "$file"):$line")
      fi
    done < <(grep -nE -- "$re" "$file")
  done < <(prose_files)
  [ "$pages" -gt 0 ] || return 0
  blk_head prose "$old"
  blk_line "named by $(nn "$pages" page pages): $(nn "$nc" line lines) in current-state text, $nd in dated history"
  for i in "${!cur[@]}"; do
    [ "$i" -lt 10 ] || {
      blk_line "  ... and $((nc - 10)) more"
      break
    }
    blk_line "  ${cur[i]}"
  done
  blk_do "group doctor --prose lists what names a place that is gone (nothing in prose is rewritten)"
}

# --- the `rebuild` helper: a snapshot ---------------------------------------------
#
# `dots.rebuild` writes the `rebuild` aliases at each switch, with the paths of
# the checkouts it builds from baked into the command. A repository that moves
# leaves the alias of the generation in use naming the old place, and it can only
# be mended by the switch it is needed for: the first rebuild after a move has to
# be typed by hand, with the new place. The aliases are read from the shell file
# home-manager makes (GROUP_ZSHRC, else ~/.zshrc).
rebuild_awk=$(
  cat <<'AWK'
/^alias -- rebuild[A-Za-z0-9_-]*='/ {
  name = $0
  sub(/^alias -- /, "", name)
  sub(/=.*/, "", name)
  body = $0
  sub(/^alias -- [^=]*='/, "", body)
  sub(/'$/, "", body)
  sub(/;$/, "", body)
  print name "\t" body
}
AWK
)
# rebuild_aliases: "NAME<TAB>COMMAND" for each rebuild* alias in the shell file, the
# command being the alias's first line (what is typed by hand).
rebuild_aliases() {
  [ -r "$zshrc" ] || return 0
  awk "$rebuild_awk" "$zshrc"
}
# sub_place OLD NEW: stdin with OLD (whole, or as $HOME/... or ${HOME}/...) named
# as NEW instead.
sub_place() {
  local old=$1 new=$2 spellings=() o n e
  spellings=("$old" "$new")
  case $old in
    "$HOME"/*)
      case $new in
        "$HOME"/*) spellings+=("\$HOME/${old#"$HOME"/}" "\$HOME/${new#"$HOME"/}" "\${HOME}/${old#"$HOME"/}" "\${HOME}/${new#"$HOME"/}") ;;
      esac
      ;;
  esac
  local args=()
  while [ ${#spellings[@]} -gt 0 ]; do
    o=${spellings[0]} n=${spellings[1]}
    spellings=("${spellings[@]:2}")
    e=$(place_re "$o")
    # shellcheck disable=SC2001 # `&` in a ${//} replacement means the match in bash 5.2: sed is the same everywhere
    n=$(sed 's/[\\&#]/\\&/g' <<<"$n")
    args+=(-e "s#${e}#\\1${n}\\3#g")
  done
  sed -E "${args[@]}"
}
# rebuild_after_move OLD NEW: after `move`, a rebuild alias that names the old
# place is said, with the command to type by hand once, the new place in it.
rebuild_after_move() {
  local old=$1 new=$2 name body re spell=()
  mapfile -t spell < <(place_spellings "$old")
  re=$(place_re "${spell[@]:0:1}" "${spell[@]:2}")
  while IFS=$'\t' read -r name body; do
    [ -n "$name" ] || continue
    grep -qE -- "$re" <<<"$body" || continue
    blk_head rebuild "$zshrc"
    blk_line "the alias $name names $(tilde "$old")"
    blk_line "it is made at each switch, so the first rebuild after this move cannot find its way"
    blk_do "type this by hand once, with the new place:"
    printf '    %s\n' "$(sub_place "$old" "$new" <<<"$body")"
  done < <(rebuild_aliases)
}

# --- rewriting what is keyed by place (`dots.group.rewrite`) --------------------
#
# Each directory in GROUP_REWRITE is a repository whose files name repositories
# by their place, in the layout of ~/workspaces:
#
#     vscode/*.code-workspace          folders, `../../<path under ~>`: relative to the file
#     vscode/manifest.json             `repos`: <path under ~> -> url (and `untracked`)
#     nvim/<path under ~>/NAME.json    a folder per project; absolute paths inside
#
# `move` (the pair is the old and the new place, and those of the worktrees that
# moved with it) and `doctor --fix` (the pair is read from the manifest: a key
# that is gone, its url, the one clone here with that origin) rewrite what names
# the old place: plain text substitution, not jq, so that comments and layout
# stay. A place is named when no [A-Za-z0-9_.-] stands on either side of it, so
# `cloakaml` never touches `cloakaml-x` and `cloakaml/lib` follows `cloakaml`,
# and when it is anchored as its kind of file spells a place under ~:
# `/home/<any user>/PATH` (the user stays: hosts have different logins), `"PATH`
# for a manifest's keys, and `../` as many times as the file is deep below ~ for a
# workspace. All pairs are applied in one pass, the longest first, and nothing
# written is read again. The nvim folder that mirrors the place moves with it.
# The files are committed in their own repository, those paths alone, as one
# commit. Nothing is written unless every file it would touch is tracked and
# unmodified (the pairs of `doctor --fix` come from the manifest's old keys, so a
# half-finished rewrite would lose them), and none of the new keys or paths
# exists already.
rw_awk=$(
  cat <<'AWK'
function fits(t, p, o,   c, left, re, i, rel, s0) {
  c = substr(t, p + length(o), 1)
  if (c != "" && c ~ /[A-Za-z0-9_.-]/) return 0
  c = substr(t, p - 1, 1)
  if (bare && c == "\"") return 1
  if (c != "/") return 0
  s0 = (p > 200 ? p - 200 : 1)
  left = substr(t, s0, p - s0)
  if (left ~ /(^|[^A-Za-z0-9_.\/-])\/home\/[^\/"\\ ]+\/$/) return 1
  if (depth > 0) {
    rel = ""
    for (i = 0; i < depth; i++) rel = rel "\\.\\./"
    re = "(^|[^A-Za-z0-9_.\\/-])" rel "$"
    if (left ~ re) return 1
  }
  return 0
}
BEGIN {
  ORS = ""
  n = 0
  while ((getline l < pairs) > 0) {
    split(l, a, "\t")
    if (a[1] == "") continue
    n++; old[n] = a[1]; new[n] = a[2]
  }
  # The whole file is one record from here on: no byte of it is a separator.
  RS = "\001"
}
{
  text = $0
  out = ""
  pos = 1
  len = length(text)
  for (i = 1; i <= n; i++) nxt[i] = -1
  while (pos <= len) {
    best = 0
    for (i = 1; i <= n; i++) {
      # nxt[i]: the next fitting occurrence of old[i] at or after pos (0: none)
      if (nxt[i] == 0) continue
      if (nxt[i] < pos) {
        k = pos
        nxt[i] = 0
        while ((q = index(substr(text, k), old[i])) > 0) {
          q += k - 1
          if (fits(text, q, old[i])) { nxt[i] = q; break }
          k = q + 1
        }
      }
      if (nxt[i] > 0 && (best == 0 || nxt[i] < best || (nxt[i] == best && length(old[i]) > length(old[bi])))) { best = nxt[i]; bi = i }
    }
    if (best == 0) break
    out = out substr(text, pos, best - pos) new[bi]
    cnt[bi]++
    pos = best + length(old[bi])
  }
  print out substr(text, pos)
}
END {
  if (tally != "") for (i = 1; i <= n; i++) if (cnt[i]) printf "%d\t%s\t%s\n", cnt[i], old[i], new[i] > tally
}
AWK
)
# rw_text BARE DEPTH PAIRS TALLY [FILE]: FILE (stdin without one) with the places
# in PAIRS ("OLD<TAB>NEW" per line, paths under ~) rewritten; the count of each
# pair that was used is written to TALLY.
rw_text() {
  awk -v bare="$1" -v depth="$2" -v pairs="$3" -v tally="$4" "$rw_awk" ${5:+"$5"}
}
# rw_depth FILE: how many folders deep FILE's directory is below ~ (0: not below it).
rw_depth() {
  local d
  d=$(dirname -- "$1")
  case $d in
    "$HOME"/*)
      d=${d#"$HOME"/}
      echo $(($(tr -cd / <<<"$d" | wc -c) + 1))
      ;;
    *) echo 0 ;;
  esac
}

# rewrite_apply PLACE MESSAGE PAIRS: rewrite what PLACE keys by the places in
# PAIRS, and commit it (a line of PAIRS: OLD<TAB>NEW, paths under ~). With -n,
# say what would change and show it. Exit 1 when it was refused, having changed
# nothing (the reasons are printed).
rewrite_apply() {
  local place=$1 msg=$2 pairs=$3 work why f rel dest d nd bare depth new i n o p manifest dups
  local files=() refusals=() paths=() ch_rel=() ch_dest=() ch_new=() ch_tal=() moved=false
  declare -A dirmap=() dirty=()
  [ -d "$place" ] || return 0
  if [ "$(git -C "$place" rev-parse --show-toplevel 2>/dev/null)" != "$(realpath -- "$place")" ]; then
    echo "$(tilde "$place") is not a repository: not rewritten"
    return 1
  fi
  if why=$(busy "$place"); then
    echo "$(tilde "$place"): $why: not rewritten"
    return 1
  fi
  work=$(mktemp -d)
  mapfile -d '' -t files < <(
    {
      find "$place/vscode" -maxdepth 1 -type f \( -name '*.code-workspace' -o -name manifest.json \) -print0
      find "$place/nvim" -type f -print0
    } 2>/dev/null | LC_ALL=C sort -z
  )
  i=0
  for f in "${files[@]}"; do
    rel=${f#"$place"/}
    dest=$rel new="" bare=x depth=0
    case $rel in
      vscode/manifest.json) bare=1 ;;
      vscode/*.code-workspace)
        bare=0
        depth=$(rw_depth "$f")
        ;;
      nvim/*.json) bare=0 ;;
    esac
    # The nvim folder mirrors the place: the file goes where the folder does.
    case $rel in
      nvim/*/*)
        d=$(dirname -- "$rel")
        d=${d#nvim/}
        if [ -z "${dirmap[$d]+x}" ]; then
          nd=$(printf '"%s"' "$d" | rw_text 1 0 "$pairs" /dev/null)
          nd=${nd#\"}
          dirmap[$d]=${nd%\"}
        fi
        [ "${dirmap[$d]}" = "$d" ] || dest=nvim/${dirmap[$d]}/${rel##*/}
        ;;
    esac
    if [ "$bare" != x ]; then
      rw_text "$bare" "$depth" "$pairs" "$work/tally.$i" "$f" >"$work/new.$i"
      if cmp -s -- "$f" "$work/new.$i"; then
        rm -f -- "$work/new.$i" "$work/tally.$i"
      else
        new=$work/new.$i
        # What was JSON stays JSON (a workspace may carry comments: no test).
        case $rel in
          *.json)
            if jq empty "$f" 2>/dev/null && ! jq empty "$new" 2>/dev/null; then
              refusals+=("$rel: the rewrite would leave it invalid JSON")
            fi
            ;;
        esac
      fi
    fi
    if [ -n "$new" ] || [ "$dest" != "$rel" ]; then
      ch_rel+=("$rel") ch_dest+=("$dest") ch_new+=("$new") ch_tal+=("$work/tally.$i")
      [ "$dest" = "$rel" ] || moved=true
    fi
    i=$((i + 1))
  done
  # Two of the manifest's repos keys must not become one.
  manifest=$place/vscode/manifest.json
  if [ -f "$manifest" ]; then
    dups=$(jq -r '.repos // {} | keys[] | "\"" + . + "\""' "$manifest" 2>/dev/null | rw_text 1 0 "$pairs" /dev/null | tr -d '"' | LC_ALL=C sort | uniq -d)
    [ -z "$dups" ] || refusals+=("vscode/manifest.json: the rewrite would make one repos key of two: $(paste -sd' ' - <<<"$dups")")
  fi
  # Every file it touches is tracked and unmodified; every file it makes is new.
  while IFS= read -r -d '' p; do
    dirty[${p:3}]=${p:0:2}
    case ${p:0:1} in R | C) IFS= read -r -d '' p && dirty[$p]=moved ;; esac
  done < <(git -C "$place" status --porcelain=v1 -z --untracked-files=all)
  for i in "${!ch_rel[@]}"; do
    rel=${ch_rel[i]} dest=${ch_dest[i]}
    [ -z "${dirty[$rel]:-}" ] || refusals+=("$rel has uncommitted changes")
    if [ "$dest" != "$rel" ]; then
      [ ! -e "$place/$dest" ] || refusals+=("$dest exists already")
    fi
  done
  if [ ${#refusals[@]} -gt 0 ]; then
    echo "not rewritten in $(tilde "$place"), which would have changed ${#ch_rel[@]} file(s):"
    printf '  %s\n' "${refusals[@]}"
    echo "  commit or discard those and run \`group doctor --fix\`; nothing was changed"
    rm -rf -- "$work"
    return 1
  fi
  if [ ${#ch_rel[@]} -eq 0 ]; then
    rm -rf -- "$work"
    return 0
  fi
  if [ "$dry" = true ]; then echo "would rewrite in $(tilde "$place"):"; else echo "rewrite in $(tilde "$place"):"; fi
  for i in "${!ch_rel[@]}"; do
    rel=${ch_rel[i]} dest=${ch_dest[i]} new=${ch_new[i]}
    n=0
    [ ! -f "${ch_tal[i]}" ] || n=$(awk -F'\t' '{ s += $1 } END { print s + 0 }' "${ch_tal[i]}")
    if [ "$dest" != "$rel" ]; then o="$rel -> $dest"; else o=$rel; fi
    if [ -n "$new" ]; then echo "  $o: $n place(s)"; else echo "  $o"; fi
    if [ "$dry" = true ] && [ -n "$new" ]; then
      # A file of long lines (an nvim session is one line of JSON) is counted, not shown.
      if awk 'length($0) > 400 { f = 1 } END { exit f }' "$new"; then
        diff -u --label "a/$rel" --label "b/$dest" "$place/$rel" "$new" | sed 's/^/    /'
      else
        awk -F'\t' '{ print "    " $1 " x " $2 " -> " $3 }' "${ch_tal[i]}"
      fi
    fi
  done
  if [ "$dry" = true ]; then
    commit_paths "$place" "$msg" "${paths[@]}"
    rm -rf -- "$work"
    return 0
  fi
  for i in "${!ch_rel[@]}"; do
    rel=${ch_rel[i]} dest=${ch_dest[i]} new=${ch_new[i]}
    paths+=("$rel")
    if [ "$dest" != "$rel" ]; then
      paths+=("$dest")
      mkdir -p -- "$(dirname -- "$place/$dest")" && mv -- "$place/$rel" "$place/$dest" || return 1
    fi
    [ -z "$new" ] || cat -- "$new" >"$place/$dest" || return 1
  done
  [ "$moved" = false ] || find "$place/nvim" -mindepth 1 -type d -empty -delete
  rm -rf -- "$work"
  commit_paths "$place" "$msg" "${paths[@]}"
}
# rewrite_message PAIRS: the commit message for a rewrite of those pairs.
rewrite_message() {
  local n o nw
  n=$(grep -c . "$1")
  if [ "$n" -eq 1 ]; then
    IFS=$'\t' read -r o nw <"$1"
    printf 'chore(group): %s is at %s now' "$o" "$nw"
  else
    printf 'chore(group): %s places moved\n\n' "$n"
    awk -F'\t' '{ print $1 " -> " $2 }' "$1"
  fi
}
# rewrite_move SRC DEST: after `move`, the places of the repository (and of the
# worktrees that moved with it: old_wts, moved_wts) in each rewrite directory.
rewrite_move() {
  [ -n "$rewrite_places" ] || return 0
  local pairs i status=0 place
  local olds=("$1") news=("$2")
  olds+=("${old_wts[@]}") news+=("${moved_wts[@]}")
  pairs=$(mktemp)
  for i in "${!olds[@]}"; do
    case ${olds[i]} in "$HOME"/*) ;; *) continue ;; esac
    case ${news[i]} in
      "$HOME"/*) printf '%s\t%s\n' "${olds[i]#"$HOME"/}" "${news[i]#"$HOME"/}" >>"$pairs" ;;
      *) echo "note: $(tilde "${news[i]}") is not under ~, so the files keyed by place were left as they are" ;;
    esac
  done
  if [ -s "$pairs" ]; then
    while IFS= read -r place; do
      [ -n "$place" ] || continue
      rewrite_apply "$place" "$(rewrite_message "$pairs")" "$pairs" || status=1
    done <<<"$rewrite_places"
  fi
  rm -f -- "$pairs"
  return $status
}

# --- Claude Code's project folders -------------------------------------------
#
# A session writes to `projects/<its directory, every character but a letter or
# a digit as ->/` (a project's memory, and a transcript per session), so a
# repository that moves leaves its folder behind, and a session started at the
# new place sees none of it. `move` carries the folders along, and `doctor
# --fix` does the same for a repository moved by hand.
#  - Which folders: the one named for the place (what Claude Code looks in for
#    a session started there), and the ones whose sessions began below it,
#    which the recorded directory of the newest session tells (the name is
#    lossy: `a/b-c` and `a/b/c` are one name, `epi` a start of `epi-forest`). A
#    moved group takes the folders of everything under it; a worktree that
#    moves with the clone has a place of its own.
#  - Rename when the new folder is absent. When it exists: merge only with
#    --merge-claude (sessions and notes move across; the same name with the
#    same bytes is dropped, with other bytes refuses all of it; MEMORY.md gains
#    the lines whose link the new index lacks; both memory folders are copied
#    to ~/.cache/group/claude-backup/ first), else the folder is left, said.
#  - No session open: renamed under a running session, the folder is written to
#    again under its old name and the transcript splits. A session is open by
#    the registry (sessions/<pid>.json: that pid is alive with that start time)
#    or by a running `claude` process whose directory is there. `move` refuses
#    before it changes anything; `doctor --fix` leaves that folder, said.
#    --sessions-closed does not look; --no-claude leaves the folders.
# What it says is blocks like `doctor`'s, behind the same --color switch.

# The look of what is said: `ui_on` is true on a terminal unless NO_COLOR is set
# (--color=always|never overrides, see ui_init).
ui_on=false
ui_init() { # ui_init auto|always|never
  case $1 in
    always) ui_on=true ;;
    never) ui_on=false ;;
    *) if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then ui_on=true; else ui_on=false; fi ;;
  esac
}
sty() { # sty CODE TEXT: TEXT in that style when there is colour
  if [ "$ui_on" = true ]; then printf '\e[%sm%s\e[0m' "$1" "$2"; else printf '%s' "$2"; fi
}
# paint TEXT: TEXT, with the paths in it (words starting with ~/ or /) coloured.
paint() {
  if [ "$ui_on" = true ]; then
    sed -E $'s#(^|[ (])(~?/[^ ,;()]*[^ ,;().:])#\\1\e[36m\\2\e[0m#g' <<<"$1"
  else
    printf '%s\n' "$1"
  fi
}
blk_head() { # blk_head KIND PLACE: a blank line, then the kind and the place
  echo
  printf '%s  %s\n' "$(sty '1;34' "$1")" "$(sty 1 "$(tilde "$2")")"
}
blk_line() { printf '  %s\n' "$(paint "$1")"; }                     # a clause under it
blk_do() { printf '  %s %s\n' "$(sty 32 '→')" "$(paint "$1")"; }       # what was done, or would be
blk_no() { printf '  %s %s\n' "$(sty '1;31' '✗')" "$(paint "$1")"; } # what was left, and why

claude_name() { printf '%s\n' "${1//[^A-Za-z0-9]/-}"; }
# claude_cwd FOLDER: the directory the newest session of a project folder began
# in, as it recorded (nothing: no session, or none that says).
claude_cwd() {
  local s cwd
  # shellcheck disable=SC2012
  s=$(ls -t "$1"/*.jsonl 2>/dev/null | head -n 1)
  [ -n "$s" ] || return 0
  cwd=$(grep -o -m 1 '"cwd":"[^"]*"' "$s" | head -n 1 | sed -E 's/^"cwd":"(.*)"$/\1/')
  case $cwd in *\\*) return 0 ;; esac # an escaped one: not a path to compare
  printf '%s\n' "$cwd"
}
# claude_rest FOLDER PLACE: when FOLDER is the project folder of PLACE or of a
# directory below it, succeed, and print what follows PLACE (nothing for PLACE).
# Never by taking a name apart (it is lossy: `a/b-c` and `a/b/c` are one name,
# `epi` the start of `epi-forest`), only by naming places forward:
#  - sessions began where the name says (the name is that of the directory they
#    recorded): the folder is that directory's, and is PLACE's when the
#    directory is PLACE or below it;
#  - otherwise the folder was renamed after its sessions began (a move by hand
#    or by `group`, which keep the old directory in the transcripts): it is
#    PLACE's when its name is PLACE's, or PLACE's with a tail of the recorded
#    directory after it (`lib` of `.../alpha/lib` once alpha is elsewhere).
claude_rest() {
  local f=$1 place=$2 n cwd rest="" t
  n=${f##*/}
  cwd=$(claude_cwd "$f")
  if [ -n "$cwd" ] && [ "$(claude_name "$cwd")" = "$n" ]; then
    case $cwd in
      "$place") ;;
      "$place"/*) printf '%s\n' "${cwd#"$place"}" ;;
      *) return 1 ;;
    esac
    return 0
  fi
  [ "$n" != "$(claude_name "$place")" ] || return 0
  t=$cwd
  while [ -n "$t" ] && [ "$t" != / ]; do
    rest=/${t##*/}$rest
    t=${t%/*}
    if [ "$n" = "$(claude_name "$place$rest")" ]; then
      printf '%s\n' "$rest"
      return 0
    fi
  done
  return 1
}
# claude_plan OLD NEW: for each project folder of OLD or of a directory below
# it, a line "FOLDER<TAB>FOLDER AT NEW<TAB>ITS DIRECTORY<TAB>THAT DIRECTORY AT
# NEW"; nothing for a folder already named for where it would go.
claude_plan() {
  local old=$1 new=$2 f rest to
  [ -d "$claude_dir/projects" ] || return 0
  for f in "$claude_dir/projects"/*/; do
    f=${f%/}
    [ -d "$f" ] || continue
    rest=$(claude_rest "$f" "$old") || continue
    to=$claude_dir/projects/$(claude_name "$new$rest")
    [ "$f" != "$to" ] || continue
    printf '%s\t%s\t%s\t%s\n' "$f" "$to" "$old$rest" "$new$rest"
  done
}

# The sessions running now (claude_live, once): "PID<US>NAME<US>DIRECTORY" each,
# and `live_trouble` when the registry could not be understood.
live_sessions=()
live_trouble=""
live_done=false
# claude_start PID: the start time of that process (field 22 of its stat), when it runs.
claude_start() {
  local s f
  [ -r "/proc/$1/stat" ] || return 1
  s=$(<"/proc/$1/stat") || return 1
  s=${s##*) } # after the command name, which may hold spaces and parentheses
  read -r -a f <<<"$s"
  printf '%s\n' "${f[19]:-}"
}
claude_live() {
  [ "$live_done" = false ] || return 0
  live_done=true
  local f rec pid start cwd name st p seen=" " pids=()
  # The registry Claude Code keeps (a file per session). A file whose pid is not
  # running with that start time is left over from a session that ended.
  if [ -d "$claude_dir/sessions" ]; then
    for f in "$claude_dir/sessions"/*.json; do
      [ -e "$f" ] || continue
      rec=$(jq -r 'select((.pid | type) == "number" and (.cwd | type) == "string" and .procStart != null) | [(.pid | tostring), (.procStart | tostring), .cwd, (.name // "")] | join("\u001f")' "$f" 2>/dev/null)
      if [ -z "$rec" ]; then
        live_trouble="$(tilde "$f") does not have the form this expects (pid, procStart and cwd)"
        continue
      fi
      IFS=$'\x1f' read -r pid start cwd name <<<"$rec"
      st=$(claude_start "$pid") || continue
      [ "$st" = "$start" ] || continue
      live_sessions+=("$pid"$'\x1f'"$name"$'\x1f'"$cwd")
      seen+="$pid "
    done
  fi
  # The second signal, which needs no format: a process that is `claude` (or the
  # wrapper Nix makes of it), wherever its directory is now.
  mapfile -t pids < <(
    {
      grep -lxE -e 'claude' -e '[.]claude-wrapped' /proc/[0-9]*/comm
      find /proc -mindepth 2 -maxdepth 2 -name exe \( -lname '*/claude' -o -lname '*/.claude-wrapped' \)
    } 2>/dev/null | sed -nE 's#^/proc/([0-9]+)/.*#\1#p' | sort -un
  )
  for p in "${pids[@]}"; do
    case $seen in *" $p "*) continue ;; esac
    cwd=$(readlink "/proc/$p/cwd" 2>/dev/null) || continue
    live_sessions+=("$p"$'\x1f'$'\x1f'"${cwd% (deleted)}")
  done
}
# claude_sessions_at PLACE...: the sessions whose directory is one of those places or below.
claude_sessions_at() {
  local s cwd p
  claude_live
  for s in "${live_sessions[@]}"; do
    cwd=${s##*$'\x1f'}
    for p in "$@"; do
      case $cwd in "$p" | "$p"/*)
        printf '%s\n' "$s"
        break
        ;;
      esac
    done
  done
}
# claude_open_check move|fix HAVE PLACE...: succeed when no session is open at
# those places or below. Otherwise say which, and what to do, and fail (1); a
# registry that cannot be understood fails (2) when HAVE (there are folders to
# carry), unless --sessions-closed.
claude_open_check() {
  local ctx=$1 have=$2 s pid name cwd found=()
  shift 2
  [ "$claude_closed" = false ] || return 0
  claude_live
  mapfile -t found < <(claude_sessions_at "$@")
  if [ ${#found[@]} -gt 0 ]; then
    blk_head claude "$1"
    blk_line "a Claude Code session is open here: it writes to the folder named for where it began, so renaming the folder under it would split its transcript"
    for s in "${found[@]}"; do
      IFS=$'\x1f' read -r pid name cwd <<<"$s"
      if [ -n "$name" ]; then blk_line "pid $pid \"$name\", in $(tilde "$cwd")"; else blk_line "pid $pid (a claude process, no registry file), in $(tilde "$cwd")"; fi
    done
    blk_do "close it and run again"
    [ "$ctx" != move ] || blk_do "--no-claude moves the repository without its Claude folder (group doctor --fix does the folder later)"
    blk_do "--sessions-closed, when you know the session is not writing there"
    return 1
  fi
  if [ -n "$live_trouble" ] && [ "$have" = true ]; then
    blk_head claude "$claude_dir/sessions"
    blk_line "the registry of open sessions cannot be read: $live_trouble"
    blk_do "--sessions-closed, once you have looked that no session is open at $(tilde "$1")"
    return 2
  fi
  return 0
}

# claude_clashes FROM TO: the files of FROM that TO has too with other bytes, or
# that cannot go where they would (a file where a folder is needed), one per
# line. memory/MEMORY.md is not one: it is merged by its lines.
claude_clashes() {
  local f a
  while IFS= read -r -d '' f; do
    f=${f#./}
    [ "$f" != memory/MEMORY.md ] || continue
    if [ -e "$2/$f" ]; then
      [ -f "$2/$f" ] && cmp -s -- "$1/$f" "$2/$f" || printf '%s\n' "$f"
      continue
    fi
    a=$(dirname -- "$f")
    while [ "$a" != . ]; do
      if [ -e "$2/$a" ] && [ ! -d "$2/$a" ]; then
        printf '%s\n' "$f"
        break
      fi
      a=$(dirname -- "$a")
    done
  done < <(cd "$1" && find . -type f -print0 | LC_ALL=C sort -z)
}
# claude_index_add FROM TO: the lines of the memory index FROM that the index TO
# lacks (a line whose link target TO links already stays as TO has it; a line
# with no link is added when TO has not got it) are appended to TO, unless -n.
# Prints how many.
claude_index_add() {
  local line key add=()
  declare -A seen=()
  while IFS= read -r line || [ -n "$line" ]; do
    [ -n "${line//[[:space:]]/}" ] || continue
    key=$(grep -oE '\]\([^)]+\)' <<<"$line" | head -n 1)
    if [ -n "$key" ]; then
      if grep -qF -- "$key" "$2"; then continue; fi
    else
      key=$line
      if grep -qxF -- "$key" "$2"; then continue; fi
    fi
    [ -z "${seen[$key]:-}" ] || continue
    seen[$key]=1
    add+=("$line")
  done <"$1"
  if [ ${#add[@]} -gt 0 ] && [ "$dry" = false ]; then
    [ -z "$(tail -c 1 "$2")" ] || echo >>"$2"
    printf '%s\n' "${add[@]}" >>"$2"
  fi
  echo ${#add[@]}
}
# claude_carry FROM TO CWD NEWCWD: the project folder FROM (kept for the
# directory CWD, now NEWCWD) becomes TO: renamed when TO is absent, merged into
# it when it exists and --merge-claude says so. A block of its own. Fails when
# the folder was left as it is (the reason is said).
claude_carry() {
  local from=$1 to=$2 cwd=$3 ncwd=$4 clash f b s
  local sess=0 other=0 notes=0 same=0 idx=0 ok=true
  blk_head claude "$from"
  if [ "$cwd" = "$ncwd" ]; then blk_line "kept for $(tilde "$cwd")"; else blk_line "kept for $(tilde "$cwd"), which is now at $(tilde "$ncwd")"; fi
  if [ -n "$(find "$from" -type f -mmin -2 -print -quit 2>/dev/null)" ]; then
    blk_line "note: written to in the last two minutes: a session may still be open"
  fi
  if [ ! -e "$to" ]; then
    if [ "$dry" = true ]; then
      blk_do "would rename it to $(tilde "$to")"
    elif mv -T -- "$from" "$to"; then
      blk_do "renamed to $(tilde "$to")"
    else
      blk_no "could not rename it to $(tilde "$to"): left as it is"
      return 1
    fi
    return 0
  fi
  if [ ! -d "$to" ]; then
    blk_no "$(tilde "$to") exists and is not a folder: left as it is"
    return 1
  fi
  if [ "$claude_merge" = false ]; then
    blk_no "left as it is: $(tilde "$to") exists already: a session was started at the new place, so it has a folder of its own"
    blk_do "group doctor --fix --merge-claude merges this one into it (with -n it says first what would move)"
    return 1
  fi
  clash=$(claude_clashes "$from" "$to")
  if [ -n "$clash" ]; then
    blk_no "not merged into $(tilde "$to"): these are in both with different content, and nothing was changed:"
    while IFS= read -r f; do printf '      %s\n' "$f"; done <<<"$clash"
    return 1
  fi
  # Both memory folders are copied first: the notes are the one thing here that
  # is written rather than moved.
  if [ -d "$from/memory" ] || [ -d "$to/memory" ]; then
    b=${XDG_CACHE_HOME:-$HOME/.cache}/group/claude-backup
    if [ "$dry" = true ]; then
      blk_do "would copy both memory folders to $(tilde "$b")/ first"
    else
      if ! { mkdir -p -- "$b" && b=$(mktemp -d "$b/$(date +%Y-%m-%dT%H%M%S).XXXX") &&
        mkdir -p -- "$b/from" "$b/into" &&
        { [ ! -d "$from/memory" ] || cp -a -- "$from/memory" "$b/from/memory"; } &&
        { [ ! -d "$to/memory" ] || cp -a -- "$to/memory" "$b/into/memory"; }; }; then
        blk_no "could not copy the memory folders first: left as it is"
        return 1
      fi
      blk_do "copied both memory folders to $(tilde "$b") first"
    fi
  fi
  while IFS= read -r -d '' f; do
    f=${f#./}
    [ "$f" != memory/MEMORY.md ] || continue
    if [ -e "$to/$f" ]; then # the same bytes: claude_clashes said so
      same=$((same + 1))
      [ "$dry" = true ] || rm -f -- "$from/$f"
      continue
    fi
    case $f in
      memory/*) notes=$((notes + 1)) ;;
      */*) other=$((other + 1)) ;;
      *.jsonl) sess=$((sess + 1)) ;;
      *) other=$((other + 1)) ;;
    esac
    if [ "$dry" = false ]; then
      { mkdir -p -- "$to/$(dirname -- "$f")" && mv -- "$from/$f" "$to/$f"; } || ok=false
    fi
  done < <(cd "$from" && find . -type f -print0 | LC_ALL=C sort -z)
  if [ -f "$from/memory/MEMORY.md" ]; then
    if [ -f "$to/memory/MEMORY.md" ]; then
      idx=$(claude_index_add "$from/memory/MEMORY.md" "$to/memory/MEMORY.md")
      [ "$dry" = true ] || rm -f -- "$from/memory/MEMORY.md"
    else
      notes=$((notes + 1))
      if [ "$dry" = false ]; then { mkdir -p -- "$to/memory" && mv -- "$from/memory/MEMORY.md" "$to/memory/MEMORY.md"; } || ok=false; fi
    fi
  fi
  s="$sess session(s)"
  [ "$other" -eq 0 ] || s+=", $other other file(s)"
  s+=", $notes memory note(s) and $idx index line(s)"
  if [ "$dry" = true ]; then
    blk_do "would merge it into $(tilde "$to"): $s move across, $same identical file(s) dropped"
    return 0
  fi
  [ "$ok" = false ] || find "$from" -depth -type d -empty -delete 2>/dev/null
  if [ "$ok" = false ] || [ -e "$from" ]; then
    blk_no "merged into $(tilde "$to") only in part: some of it is left in $(tilde "$from") (nothing was lost)"
    return 1
  fi
  blk_do "merged into $(tilde "$to"): $s moved across, $same identical file(s) dropped"
}
# claude_precheck SRC DEST: before `move` changes anything, refuse (1) while a
# Claude Code session is open in what it would move: the clone, and the
# worktrees that go with it (and, for a merge, where they are going).
claude_precheck() {
  local src=$1 dest=$2 wt new i have=false rc=0 olds=("$1") news=("$2") places=()
  [ "$claude_off" = false ] || return 0
  while IFS= read -r wt; do
    [ -n "$wt" ] || continue
    new=$(wt_dest "$src" "$dest" "$wt")
    { [ -n "$new" ] && [ ! -e "$new" ]; } || continue
    olds+=("$wt") news+=("$new")
  done < <(wt_list "$src")
  for i in "${!olds[@]}"; do
    [ -z "$(claude_plan "${olds[i]}" "${news[i]}")" ] || have=true
  done
  places=("${olds[@]}")
  [ "$claude_merge" = false ] || places+=("${news[@]}")
  claude_open_check move "$have" "${places[@]}" || rc=$?
  [ "$rc" -eq 0 ] || echo "group: not moved: nothing was changed" >&2
  [ "$rc" -eq 0 ]
}
# claude_after_move SRC DEST: after `move`, the folders of the clone, and of the
# worktrees that moved with it, follow, and so do the keys of ~/.claude.json
# (see "~/.claude.json follows the move"). Fails when one was left as it is.
claude_after_move() {
  local olds=("$1") news=("$2") i f t c n status=0 pairs=""
  [ "$claude_off" = false ] || return 0
  olds+=("${old_wts[@]}") news+=("${moved_wts[@]}")
  for i in "${!olds[@]}"; do
    while IFS=$'\t' read -r f t c n; do
      [ -n "$f" ] || continue
      claude_carry "$f" "$t" "$c" "$n" || status=1
    done < <(claude_plan "${olds[i]}" "${news[i]}")
    pairs+="${olds[i]}"$'\t'"${news[i]}"$'\n'
  done
  cj_carry "$pairs" || status=1
  return "$status"
}

# --- ~/.claude.json follows the move ---------------------------------------------
# Claude Code's own file, one per host and written by every session that runs,
# keys two things by path: `projects[<absolute path>]`, an entry for each
# directory a session has run in (the trust given, the allowed tools, the MCP
# servers, the caches of the last session), and `githubRepoPaths["owner/repo"]`,
# a list of paths. Left behind, a move costs the trust prompt and the approvals
# again at the new place. `move` and `doctor --fix` carry them like the project
# folders: the keys of `projects` at or below the old place, and the elements of
# the lists likewise, are rewritten (jq, those two keys only: that nothing else in
# the file changed is checked before anything is written), a copy is kept first,
# the new file is made beside the old one and renamed over it. No value is ever
# printed (`mcpServers` may hold secrets): only keys, which are directories, and
# counts. Two things leave a pair as it is, said, and `doctor --fix` finishes it:
#  - a Claude Code session open anywhere (the file is global: a session may write
#    it back from what it read before, undoing this, or lose its own update to
#    this; --sessions-closed says none is);
#  - a key at the new place already (a session was started there): --merge-claude
#    merges the old entry into it, what the new entry has staying.
# A pair left is kept in `cj_pending`, so that `doctor --fix` can find it again
# even when the move renamed the folder (a move by hand is found by the file's
# `githubRepoPaths` and the name of the clone, as the project folders are).
claude_json=${GROUP_CLAUDE_JSON:-}
if [ -z "$claude_json" ]; then
  if [ -n "${CLAUDE_CONFIG_DIR:-}" ]; then claude_json=$CLAUDE_CONFIG_DIR/.claude.json; else claude_json=$HOME/.claude.json; fi
fi
cj_pending=${XDG_CACHE_HOME:-$HOME/.cache}/group/claude-json-pending
# The jq that makes the new file (GROUP_JQ stands in for it in the checks, as GROUP_GH does for gh).
cj_jq=${GROUP_JQ:-jq}
# The jq that reads and rewrites it. `$pairs` is [[old, new], ...], the longest
# old place first, so that the first that matches is the one that is meant.
cj_lib=$(
  cat <<'JQ'
def pof($pairs): . as $s | first($pairs[] | select(. as $p | $s == $p[0] or ($s | startswith($p[0] + "/")))) // null;
def mv($pairs): . as $s | pof($pairs) as $p | if $p == null then $s else $p[1] + $s[($p[0] | length):] end;
def uniq: reduce .[] as $x ([]; if any(.[]; . == $x) then . else . + [$x] end);
def mrg($old; $new):
  if ($old | type) == "object" and ($new | type) == "object" then
    ($old + $new)
    | reduce ("allowedTools", "enabledMcpjsonServers", "disabledMcpjsonServers", "mcpContextUris") as $f (.;
        if ($old[$f] | type) == "array" and ($new[$f] | type) == "array" then .[$f] = (($new[$f] + $old[$f]) | uniq) else . end)
    | if ($old.mcpServers | type) == "object" and ($new.mcpServers | type) == "object" then .mcpServers = ($old.mcpServers + $new.mcpServers) else . end
  else $new end;
JQ
)
# What would change, as lines: `P <pair's old place> <key> <its new name> <1 when
# that key exists already>` for each key of `projects`, `G <pair's old place>
# <element> <its new value>` for each element of a `githubRepoPaths` list.
cj_plan_prog=$(
  cat <<'JQ'
(
  (.projects // {}) as $proj
  | ($proj | if type == "object" then keys_unsorted else [] end)[] as $k
  | ($k | pof($pairs)) as $p
  | select($p != null)
  | ($k | mv($pairs)) as $n
  | select($n != $k)
  | ["P", $p[0], $k, $n, (if ($proj | has($n)) then "1" else "0" end)] | @tsv
),
(
  (.githubRepoPaths // {}) | if type == "object" then .[] else empty end
  | if type == "array" then .[] else empty end
  | select(type == "string")
  | . as $e | ($e | pof($pairs)) as $p
  | select($p != null)
  | ["G", $p[0], $e, ($e | mv($pairs))] | @tsv
)
JQ
)
# The file as it is to be: the two keys rewritten, a key that exists at the new
# place merged with (only with `$merge`: the caller leaves the pairs it may not
# merge out of `$pairs`), a list that changed without repeats.
cj_main=$(
  cat <<'JQ'
(.projects // null) as $proj
| (if ($proj | type) == "object" then
    .projects = (reduce ($proj | to_entries[]) as $e ({};
      ($e.key | mv($pairs)) as $n
      | ($n != $e.key) as $moved
      | if has($n) then .[$n] = (if $moved then mrg($e.value; .[$n]) else mrg(.[$n]; $e.value) end) else .[$n] = $e.value end))
  else . end)
| (if (.githubRepoPaths | type) == "object" then
    .githubRepoPaths |= map_values(
      if type == "array" then
        (map(if type == "string" then mv($pairs) else . end)) as $m
        | if $m == . then . else ($m | uniq) end
      else . end)
  else . end)
JQ
)
# cj_pairs_json LINES: [[old, new], ...] from lines "OLD<TAB>NEW", the longest
# old first, those that change something.
cj_pairs_json() {
  jq -R -s -c 'split("\n") | map(select(length > 0) | split("\t") | select(.[0] != .[1])) | sort_by(-(.[0] | length))' <<<"$1"
}
# cj_plan PAIRS: the lines said above for those pairs (PAIRS as cj_pairs_json).
cj_plan() { jq -r --argjson pairs "$1" "$cj_lib $cj_plan_prog" "$claude_json" 2>/dev/null; }
# cj_valid: the file is a JSON object. A session writing it now can leave half
# of it, so it is looked at again after a moment.
cj_valid() {
  local i
  for i in 1 2 3; do
    jq -e 'type == "object"' "$claude_json" >/dev/null 2>&1 && return 0
    sleep 0.3
  done
  return 1
}
# cj_same_rest A B: everything in the two files but the two keys is the same.
cj_same_rest() {
  [ "$(jq -S -c 'del(.projects, .githubRepoPaths)' "$1" 2>/dev/null | md5sum)" = "$(jq -S -c 'del(.projects, .githubRepoPaths)' "$2" 2>/dev/null | md5sum)" ]
}
# cj_pending_add OLD NEW, cj_pending_drop OLD: the pairs left (see above).
cj_pending_drop() {
  local t
  [ -f "$cj_pending" ] || return 0
  t=$(mktemp) || return 0
  awk -F'\t' -v o="$1" '$1 != o' "$cj_pending" >"$t" && cat -- "$t" >"$cj_pending"
  rm -f -- "$t"
  [ -s "$cj_pending" ] || rm -f -- "$cj_pending"
}
cj_pending_add() {
  cj_pending_drop "$1"
  line_add "$cj_pending" "$1"$'\t'"$2"
}
# cj_pending_prune: take off the list the pairs that nothing will ever visit, as
# `doctor --fix` reads them (cj_found_pairs): the old place is there again (the
# clone moved back), or the new place is gone (it moved on). The keys at the old
# place, if any are left, are found again by `githubRepoPaths`, or are right again.
# Said, one line each; with -n only said.
cj_pending_prune() {
  local old new why keep="" n=0 shown=0 list=$cj_pending
  [ -f "$cj_pending" ] || return 0
  while IFS=$'\t' read -r old new; do
    [ -n "$old" ] || continue
    if [ -e "$old" ]; then
      why="the old place is there again"
    elif [ ! -d "$new" ]; then
      why="the new place is gone"
    else
      keep+="$old"$'\t'"$new"$'\n'
      continue
    fi
    n=$((n + 1))
    [ "$shown" -gt 0 ] || blk_head pending "$list"
    shown=1
    blk_line "$(tilde "$old") → $(tilde "$new"): $why"
  done <"$cj_pending"
  [ "$n" -gt 0 ] || return 0
  if [ "$dry" = true ]; then
    blk_do "would drop $n pair(s) there is nothing to do for"
    return 0
  fi
  printf '%s' "$keep" >"$cj_pending"
  [ -s "$cj_pending" ] || rm -f -- "$cj_pending"
  blk_do "dropped $n pair(s) there is nothing to do for"
}
# cj_open: succeed when no Claude Code session runs anywhere (or --sessions-closed
# says none does). Otherwise say which and fail (1), or fail (2) when the
# registry of sessions cannot be read. The text goes under the block's head.
cj_open() {
  local s pid name cwd
  [ "$claude_closed" = false ] || return 0
  claude_live
  if [ ${#live_sessions[@]} -gt 0 ]; then
    blk_no "$(cj_left): a Claude Code session is open, and this file is shared by all of them: one may write it back from what it read before, which would undo this or lose its own update"
    for s in "${live_sessions[@]}"; do
      IFS=$'\x1f' read -r pid name cwd <<<"$s"
      if [ -n "$name" ]; then blk_line "pid $pid \"$name\", in $(tilde "$cwd")"; else blk_line "pid $pid (a claude process, no registry file), in $(tilde "$cwd")"; fi
    done
    return 1
  fi
  if [ -n "$live_trouble" ]; then
    blk_no "$(cj_left): the registry of open sessions cannot be read: $live_trouble"
    return 2
  fi
  return 0
}
cj_left() { if [ "$dry" = true ]; then echo "would be left as it is"; else echo "left as it is"; fi; }
# cj_backup: a copy of the file in ~/.cache/group/claude-backup/<time>.XXXX/claude.json
# (mode 600: it holds the account), the newest three kept. Prints the folder.
cj_backup() {
  local b d f
  b=${XDG_CACHE_HOME:-$HOME/.cache}/group/claude-backup
  mkdir -p -- "$b" && d=$(mktemp -d "$b/$(date +%Y-%m-%dT%H%M%S).XXXX") || return 1
  cp -- "$1" "$d/claude.json" && chmod 600 -- "$d/claude.json" || return 1
  find "$b" -mindepth 2 -maxdepth 2 -name claude.json -print | LC_ALL=C sort -r | tail -n +4 | while IFS= read -r f; do
    rm -f -- "$f"
    rmdir -- "$(dirname -- "$f")" 2>/dev/null
  done
  printf '%s\n' "$d"
}
# cj_apply PAIRS EXPECTED: the file rewritten (PAIRS as cj_pairs_json, without the
# pairs that may not be merged) in a file beside it, renamed over it once that is
# checked: the rest of the file is the same, and `projects` has EXPECTED keys. The file's size,
# time and inode are compared just before the rename, and the work is done again
# once if they changed (a session wrote it meanwhile). Returns 0, 1 (could not), 2
# (the check refused: nothing was written), 3 (not JSON now, or changed again).
cj_apply() {
  local target dir tmp sig now
  target=$(realpath -- "$claude_json") || return 1
  dir=$(dirname -- "$target")
  for _ in 1 2; do
    sig=$(stat -c '%s %y %i' -- "$target") || return 1
    tmp=$(mktemp "$dir/.claude.json.group.XXXXXX") || return 1
    if ! "$cj_jq" --argjson pairs "$1" "$cj_lib $cj_main" "$target" >"$tmp" 2>/dev/null || [ ! -s "$tmp" ]; then
      rm -f -- "$tmp"
      sleep 0.3
      continue
    fi
    if ! cj_same_rest "$target" "$tmp" || [ "$(jq '(.projects // {}) | length' "$tmp" 2>/dev/null)" != "$2" ]; then
      rm -f -- "$tmp"
      return 2
    fi
    chmod --reference="$target" -- "$tmp" || {
      rm -f -- "$tmp"
      return 1
    }
    now=$(stat -c '%s %y %i' -- "$target") || {
      rm -f -- "$tmp"
      return 1
    }
    if [ "$sig" = "$now" ]; then
      mv -T -- "$tmp" "$target" || {
        rm -f -- "$tmp"
        return 1
      }
      return 0
    fi
    rm -f -- "$tmp"
    sleep 0.2
  done
  return 3
}
# cj_carry PAIRS: PAIRS are lines "OLD<TAB>NEW": places a repository (a clone, a
# worktree) was moved from and to. Everything in ~/.claude.json at or below an old
# place follows, one block, nothing said when the file names none of them. Fails
# when a pair was left as it is (the reason is said, and it is kept for `doctor
# --fix`).
cj_carry() {
  local pj plan plan2 old new kind a b c d left="" leftj remaining="" sess=0 status=0 nk ng merged expect backup rc shown=0
  declare -A hit=() conf=() npk=() ngp=()
  [ -f "$claude_json" ] || return 0
  pj=$(cj_pairs_json "$1")
  [ "$pj" != "[]" ] || return 0
  if ! cj_valid; then
    blk_head claude.json "$claude_json"
    blk_no "$(cj_left): it is not valid JSON (a session may be writing it just now)"
    return 1
  fi
  plan=$(cj_plan "$pj")
  while IFS=$'\t' read -r kind a b c d; do
    case $kind in
      P)
        hit[$a]=1
        npk[$a]=$((${npk[$a]:-0} + 1))
        [ "$d" != 1 ] || conf[$a]=1
        ;;
      G)
        hit[$a]=1
        ngp[$a]=$((${ngp[$a]:-0} + 1))
        ;;
    esac
  done <<<"$plan"
  # A pair that names nothing in the file is done, or was never to do.
  while IFS=$'\t' read -r old new; do
    [ -n "$old" ] || continue
    [ -n "${hit[$old]:-}" ] || [ "$dry" = true ] || cj_pending_drop "$old"
  done <<<"$1"
  [ ${#hit[@]} -gt 0 ] || return 0
  blk_head claude.json "$claude_json"
  while IFS=$'\t' read -r old new; do
    [ -n "$old" ] && [ -n "${hit[$old]:-}" ] || continue
    blk_line "$(tilde "$old") → $(tilde "$new"): ${npk[$old]:-0} project key(s), ${ngp[$old]:-0} repo path(s)"
  done <<<"$1"
  if [ "$dry" = true ]; then
    while IFS=$'\t' read -r kind a b c d; do
      [ "$kind" = P ] || continue
      shown=$((shown + 1))
      [ "$shown" -le 20 ] || continue
      blk_line "  $(tilde "$b") → $(tilde "$c")$([ "$d" != 1 ] || echo " (a key of its own there already)")"
    done <<<"$plan"
    [ "$shown" -le 20 ] || blk_line "  ... and $((shown - 20)) more"
  fi
  # A session open anywhere leaves all of it.
  cj_open || sess=$?
  if [ "$sess" -ne 0 ]; then
    while IFS=$'\t' read -r old new; do
      [ -n "$old" ] && [ -n "${hit[$old]:-}" ] || continue
      [ "$dry" = true ] || cj_pending_add "$old" "$new"
    done <<<"$1"
    if [ "$sess" -eq 2 ]; then blk_do "--sessions-closed, once you have looked that no session is open"; else blk_do "group doctor --fix does this once no Claude Code session is open"; fi
    return 1
  fi
  # A key at the new place already: left, unless --merge-claude.
  if [ "$claude_merge" = false ]; then
    while IFS=$'\t' read -r old new; do
      [ -n "$old" ] && [ -n "${conf[$old]:-}" ] || continue
      blk_no "$(cj_left): $(tilde "$new") has a key of its own already (a session was started at the new place), so ~/.claude.json keeps the one at $(tilde "$old")"
      [ "$dry" = true ] || cj_pending_add "$old" "$new"
      left+="$old"$'\n'
      status=1
    done <<<"$1"
    if [ "$status" -eq 1 ]; then
      blk_do "group doctor --fix --merge-claude merges it into that key (with -n it says first what would move)"
      leftj=$(jq -R -s -c 'split("\n") | map(select(length > 0))' <<<"$left")
      pj=$(jq -c --argjson l "$leftj" 'map(select(.[0] as $o | $l | index($o) | not))' <<<"$pj")
      [ "$pj" != "[]" ] || return 1
    fi
  fi
  plan2=$(cj_plan "$pj")
  nk=$(grep -c '^P' <<<"$plan2")
  ng=$(grep -c '^G' <<<"$plan2")
  merged=$(grep -c $'^P\t.*\t1$' <<<"$plan2")
  if [ "$dry" = true ]; then
    blk_do "would rewrite $nk project key(s) and $ng repo path(s)$([ "$merged" -eq 0 ] || echo ", merging $merged into the key there already")"
    return "$status"
  fi
  expect=$(jq '(.projects // {}) | length' "$claude_json" 2>/dev/null) || expect=0
  expect=$((expect - merged))
  if ! backup=$(cj_backup "$claude_json"); then
    blk_no "left as it is: a copy of it could not be made first"
    status=1
    remaining=$pj
  else
    cj_apply "$pj" "$expect"
    rc=$?
    case $rc in
      0)
        blk_do "rewrote $nk project key(s) and $ng repo path(s)$([ "$merged" -eq 0 ] || echo ", merging $merged into the key there already") (a copy of the file from before is in $(tilde "$backup")/claude.json)"
        remaining=""
        ;;
      2) blk_no "left as it is: the rewrite would have changed something else in the file (nothing was written)" ;;
      3) blk_no "left as it is: the file is not JSON now, or changed again while it was rewritten (a session is writing it)" ;;
      *) blk_no "left as it is: could not write it" ;;
    esac
    if [ "$rc" -ne 0 ]; then
      status=1
      remaining=$pj
    fi
  fi
  # What was done is off the pending list; what was not, on it.
  while IFS=$'\t' read -r old new; do
    [ -n "$old" ] || continue
    case $'\n'$left in *$'\n'"$old"$'\n'*) continue ;; esac
    if [ -z "$remaining" ]; then cj_pending_drop "$old"; else cj_pending_add "$old" "$new"; fi
  done <<<"$1"
  return "$status"
}

# no_group_note DEST: a repository was moved to DEST, which lies in no group, so
# it was a plain `mv`: no group records it, and `repos` lists only what sits at
# OWNER/NAME under its root (or what a group holds, or `extra`), so `repos push`
# and the bar menu miss it, and `doctor` cannot say where its Claude folder went
# (it works from the clones `repos` lists). Quiet for a clone at OWNER/NAME.
no_group_note() {
  local dest=$1 rel parent
  rel=${dest#"$repos_root"/}
  case $dest in
    "$repos_root"/*) [[ $rel =~ ^[^/]+/[^/]+$ ]] && return 0 ;;
  esac
  echo "note: $(tilde "$dest") is in no group, so this was a plain move: nothing records it, and repos lists only what sits at OWNER/NAME under $(tilde "$repos_root") or in a group (repos push and the bar menu will miss it, and group doctor cannot say where its Claude folder went)."
  parent=$(dirname "$dest")
  case $parent in
    "$repos_root"/*/*) echo "  group new --adopt $(tilde "$parent") makes the folder a group of what is in it" ;;
  esac
}

move_cmd() {
  local src="" dest="" r okind="" ogd="" oname="" opath="" ng url name kind branch colour=auto
  while [ $# -gt 0 ]; do
    case $1 in
      -n | --dry-run) dry=true ;;
      --no-claude) claude_off=true ;;
      --merge-claude) claude_merge=true ;;
      --sessions-closed) claude_closed=true ;;
      --color=auto | --color=always | --color=never) colour=${1#--color=} ;;
      -*) usage ;;
      *)
        if [ -z "$src" ]; then src=$1; elif [ -z "$dest" ]; then dest=$1; else usage; fi
        ;;
    esac
    shift
  done
  [ -n "$dest" ] || usage
  ui_init "$colour"
  [ -e "$src/.git" ] || die 2 "$src is not a repository"
  src=$(realpath -- "$src")
  [ "$(git -C "$src" rev-parse --show-toplevel)" = "$src" ] || die 2 "$(tilde "$src") is not the top of a repository"
  [ "$(repo_kind "$src")" != worktree ] || die 1 "$(tilde "$src") is a linked worktree: move the repository it belongs to"
  dest=$(realpath -m -- "$dest")
  if [ -d "$dest" ] && in_way "$dest"; then dest=$dest/$(basename "$src"); fi
  [ "$dest" != "$src" ] || die 1 "it is there already"
  case $dest in "$src"/*) die 1 "cannot move $(tilde "$src") into itself" ;; esac
  if in_way "$dest"; then die 1 "$(tilde "$dest") is in the way"; fi
  if r=$(container "$src"); then
    IFS=$'\t' read -r okind ogd oname opath <<<"$r"
    guard "$ogd"
  fi
  ng=$(group_around "$dest") || exit 1
  [ -z "$ng" ] || guard "$ng"
  url=$(git -C "$src" config --get remote.origin.url 2>/dev/null || true)
  kind=member
  if [ "$okind" = local ] || [ -z "$url" ]; then kind=local; fi
  name=${dest#"$ng"/}
  # DEST is the path of a member the group records already, and SRC a clone of
  # that member's repository (what `doctor` finds on a host where the group was
  # cloned after the repository): the clone takes its place, and is selected.
  local fill="" mname mpath murl
  if [ -n "$ng" ] && [ -n "$url" ]; then
    while IFS=$'\t' read -r mname mpath; do
      [ "$mpath" = "$name" ] || continue
      murl=$(gm "$ng" "$mname" url || true)
      murl=$(url_key "$(remote_url "$ng" "$murl")")
      if [ "${murl,,}" = "$(url_key "$url" | tr '[:upper:]' '[:lower:]')" ]; then fill=$mname; fi
    done < <(members "$ng")
  fi
  [ -z "$ng" ] || [ -n "$fill" ] || taken "$ng" "$name" "$name"
  branch=$(git -C "$src" symbolic-ref --short -q HEAD || true)
  [ "$kind" = local ] || [ -n "$branch" ] || die 1 "$(tilde "$src") is on no branch: check its branch out first"
  # The last thing that can refuse the whole move: a session open in what moves.
  claude_precheck "$src" "$dest" || exit 1
  if [ -n "$okind" ]; then
    remove_entry "$ogd" "$okind" "$oname" "$opath" "$dest" false || exit 1
  else
    move_clone "$src" "$dest" || exit 1
  fi
  if [ -n "$fill" ]; then
    exclude_worktrees "$ng"
    act "select $fill in $(tilde "$ng") (it is here now)" git -C "$ng" config "submodule.$fill.active" true || exit 1
    [ "$dry" = true ] || note_carry "$ng" "$fill" true
  elif [ -n "$ng" ]; then
    exclude_worktrees "$ng"
    if [ "$kind" = local ]; then
      register_local "$ng" "$name" "$name" || exit 1
    else
      register_member "$ng" "$name" "$name" "$url" "$branch" || exit 1
    fi
  fi
  # A group with no remote is keyed in the store by its path, and so are those
  # under it: their sections follow the move. Every section's `path` does.
  store_rekey "path:${src#"$HOME"/}" "path:${dest#"$HOME"/}"
  store_repath "$src" "$dest"
  [ -n "$ng" ] || no_group_note "$dest"
  # The repository is moved: what is keyed by its place follows, or is left, said.
  local rewrote=0
  rewrite_move "$src" "$dest" || rewrote=1
  claude_after_move "$src" "$dest" || rewrote=1
  mentions "$src" "$dest"
  prose_after_move "$src"
  rebuild_after_move "$src" "$dest"
  if [ "$rewrote" -ne 0 ]; then
    if [ "$dry" = true ]; then
      echo "the move itself would be done; what is keyed by its place would not all be carried along (see above)"
    else
      echo "the move itself is done; what is keyed by its place was not all carried along (see above)"
    fi
  fi
  return "$rewrote"
}

# rename [-n] [DIR] NAME: the GitHub repository of DIR (default: the one you
# are in) gets the name NAME (same owner), and what this machine keys by the
# old name follows: the clone's origin, the url its group records for it in
# .gitmodules (committed, and git's own copy synced), and this host's store
# section. Lines that still name OWNER/OLD (the mentions places, other groups'
# .gitmodules: references) are listed, to change by hand. GitHub redirects the
# old name until a new repository takes it; other machines' clones and store
# files follow when they next run it or `doctor`.
# swap_name URL OLD NEW: URL with its last part OLD (with or without .git) as NEW.
swap_name() {
  local old=${2//./[.]}
  sed -E "s#(^|[/:])$old(\\.git)?/*\$#\\1$3\\2#" <<<"$1"
}
rename_cmd() {
  local a=() new dir url key owner old newkey newurl r kind="" pgd="" pname="" ppath="" murl newm
  while [ $# -gt 0 ]; do
    case $1 in
      -n | --dry-run) dry=true ;;
      -*) usage ;;
      *) a+=("$1") ;;
    esac
    shift
  done
  case ${#a[@]} in
    1) dir=$start new=${a[0]} ;;
    2) dir=${a[0]} new=${a[1]} ;;
    *) usage ;;
  esac
  [[ $new =~ ^[A-Za-z0-9_.-]+$ ]] || die 64 "$new is not a repository name (no owner, no slash)"
  dir=$(git -C "$dir" rev-parse --show-toplevel 2>/dev/null) || die 2 "$dir is not in a git repository"
  url=$(git -C "$dir" config --get remote.origin.url) || die 1 "$(tilde "$dir") has no remote: group publish names it"
  key=$(url_key "$url")
  owner=${key%/*} old=${key#*/} newkey=$owner/$new
  [ "$new" != "$old" ] || die 1 "it is called $key already"
  newurl=$(swap_name "$url" "$old" "$new")
  if r=$(container "$dir"); then
    IFS=$'\t' read -r kind pgd pname ppath <<<"$r"
  fi
  [ "$kind" != member ] || guard "$pgd"
  act "rename the GitHub repository $key to $newkey" "${GROUP_GH:-gh}" repo rename "$new" -R "$key" --yes || exit 1
  act "point origin of $(tilde "$dir") at $newurl" git -C "$dir" remote set-url origin "$newurl" || exit 1
  if [ "$kind" = member ]; then
    murl=$(gm "$pgd" "$pname" url || true)
    newm=$(swap_name "$murl" "$old" "$new")
    if [ -n "$murl" ] && [ "$newm" != "$murl" ]; then
      act "record $newm for $pname in $(tilde "$pgd")/.gitmodules" git -C "$pgd" config -f .gitmodules "submodule.$pname.url" "$newm" || exit 1
      if git -C "$pgd" config --get "submodule.$pname.url" >/dev/null 2>&1; then
        act "sync git's own copy of that url" git -C "$pgd" submodule sync -q -- "$ppath" || exit 1
      fi
      commit_paths "$pgd" "chore(group): $pname is $newkey now" .gitmodules || exit 1
    fi
  fi
  store_rekey "$key" "$newkey"
  rename_mentions "$key"
}
# rename_mentions OWNER/OLD: the lines in the mentions places, and in the
# .gitmodules of the repositories `repos` lists, that still name it: OWNER/OLD
# on its own (`owner/old`, "owner/old") or as a GitHub url, not as a part of a
# path (Documents/git/owner/old, a repos ID owner/old/member), which names a
# place, not the repository.
rename_mentions() {
  local esc found n
  esc=$(sed 's/[][\.*^$+?(){}|/-]/\\&/g' <<<"$1")
  found=$(
    {
      printf '%s\n' "$mention_places"
      "$repos_cmd" --json 2>/dev/null | jq -r '.repos[].path + "/.gitmodules"'
    } | while IFS= read -r m; do
      [ -n "$m" ] && [ -e "$m" ] || continue
      grep -rnHE --exclude-dir=.git -- "(^|[^A-Za-z0-9_./-]|github[.]com[/:])$esc(\\.git)?(\$|[^A-Za-z0-9_./-])" "$m" 2>/dev/null
    done | sort -u
  )
  [ -n "$found" ] || return 0
  n=$(grep -c . <<<"$found")
  echo "these still name $1 (update them):"
  head -n 30 <<<"$found" | cut -c1-200 | sed 's/^/  /'
  [ "$n" -le 30 ] || echo "  ... and $((n - 30)) more"
}

# --- acting on a whole group: push, pull, fetch, through `repos` ----------------
#
# The repositories a group action covers: the group, every member and
# local-only member checked out under it (at any depth), and for each reference
# (at any depth) the clone it points at, covered the same way. Each group that
# holds one of those as a member is added too, outward to the top (it records
# the member's pushed head: `repos push` bumps it). Every repository once,
# whichever way it is reached, so a loop of references ends. `repos
# fetch|pull|push --only` then does the work (a push deepest first: a member
# before the group that records it). A reference whose repository is not
# cloned here is said and left out.
declare -A covered_seen=()
covered=()
cover() {
  local d=$1 name path url key home
  [ -z "${covered_seen[$d]:-}" ] || return 0
  covered_seen[$d]=1
  covered+=("$d")
  outward "$d"
  [ -f "$d/.gitmodules" ] || return 0
  while IFS=$'\t' read -r name path; do
    if [ -n "$name" ] && present "$d/$path"; then cover "$d/$path"; fi
  done < <(
    members "$d"
    locals "$d"
  )
  while IFS=$'\t' read -r name url; do
    [ -n "$name" ] || continue
    key=$(url_key "$url")
    home=$(find_home "$key")
    if [ -z "$home" ]; then
      echo "$(tilde "$d"): $name refers to $key, which is not cloned here: left out" >&2
      continue
    fi
    cover "$home"
  done < <(references "$d")
}
outward() { # outward DIR: every group that holds DIR as a member, to the top
  local sp
  sp=$(git -C "$1" rev-parse --show-superproject-working-tree 2>/dev/null)
  [ -n "$sp" ] || return 0
  if [ -z "${covered_seen[$sp]:-}" ]; then
    covered_seen[$sp]=1
    covered+=("$sp")
  fi
  outward "$sp"
}

group_act_cmd() { # group_act_cmd fetch|pull|push ARGS...
  local verb=$1 arg="" d
  shift
  while [ $# -gt 0 ]; do
    case $1 in
      -n | --dry-run) dry=true ;;
      -*) usage ;;
      *)
        [ -z "$arg" ] || usage
        arg=$1
        ;;
    esac
    shift
  done
  resolve_top "${arg:-$start}"
  cover "$top"
  if [ "$dry" = true ]; then
    echo "would $verb, through repos $verb --only, in this order:"
    if [ "$verb" = push ]; then
      printf '%s\n' "${covered[@]}" | awk '{ n = gsub("/", "/"); print n "\t" NR "\t" $0 }' |
        sort -t $'\t' -k1,1nr -k2,2n | cut -f3-
    else
      printf '%s\n' "${covered[@]}"
    fi | while IFS= read -r d; do echo "  $(tilde "$d")"; done
    return 0
  fi
  "$repos_cmd" "$verb" --only "${covered[@]}"
}

# --- doctor: what no longer matches the places repositories are in -------------
#
# Read-only. Each finding is a kind, a place, what is wrong and, when there is
# one, the command that would put it right (never run). Kinds:
#   layout    another host's store says a group is at a place where this host
#             has nothing, or something else; or this host's own file names a
#             place where the group no longer is
#   carry     a group here, at the place another host has it, does not carry
#             a member that host carries
#   member    a member of a group here is not at its path, but a clone of it is
#             elsewhere (moved by hand, or not moved yet); or its path holds
#             another repository
#   parents   a clone that two groups record (a folder made a group over clones
#             the group around it holds, before `new --adopt` moved them): the
#             command is `add` in the inner group, which makes the outer ones
#             let it go
#   claude    a Claude Code project folder (memory and sessions, kept by the
#             path a session started in) whose directory is gone; when one
#             clone here has the name of that directory (or of the part of it
#             above the directory the sessions began in), `doctor --fix`
#             renames the folder to that clone's (--merge-claude when that
#             exists), unless a session is open there
#   claudejson  keys of ~/.claude.json (`projects` and the `githubRepoPaths` lists)
#             that name a place that is gone: a path in a list, when one clone
#             here with that owner/repo has the same last part, or a pair `move`
#             left (a session was open, or a key at the new place); `doctor
#             --fix` rewrites them (--merge-claude merges a key that exists at
#             the new place), unless any session is open. No value is printed.
#             `doctor --fix` also drops from ~/.cache/group/claude-json-pending
#             the pairs it would never visit (the old place is there again, or
#             the new one is gone), saying which.
#   gitfile   a clone whose `.git` is a file (a submodule git absorbed into its
#             superproject, a linked worktree) that points at a gitdir that is
#             not there, so that git cannot read it; `git submodule foreach`
#             fails for its whole superproject then, so `repos` lists none of
#             them, and the candidates are found from each clone's .gitmodules.
#             `doctor --fix` writes the relative path of the one directory
#             above it that has .git/modules/<its name>, or runs `git worktree
#             repair` from the clone that lists the worktree; none or several
#             are said and left, and the file is put back if git still cannot
#             read the clone
#   halfgroup a repository named like a group (dots.group.publishPrefix) that
#             holds submodules not kept like clones, as `demos` was; the hint is
#             the `group add` that keeps each. Inert with no prefix set
#   mention   a place named in one of the `mentions` files that no longer
#             exists: a path under the repos root (absolute, ~/, $HOME/ or
#             Nix's ${config.home.homeDirectory}/), a VS Code workspace's
#             folder (relative to its file), a manifest's `repos` key whose
#             repository is cloned at another place, or a `repos` ID of three
#             parts or more in backquotes (`owner/group/member`). Not one: a
#             workspace folder inside a `repos` key of a manifest.json beside
#             it whose repository is cloned nowhere here (`code-workspace`
#             clones it when the workspace is opened), and anything on a line
#             that says `group doctor: ignore` (an example of a wrong path)
#   registry  a group here with a remote and no entry in the devlog's registry
# `--only KIND,...` runs those parts alone (layout, members, parents, gitfile,
# halfgroup, claude, claudejson, mentions, rebuild, prose, registry). Exit 0 when
# nothing is found, 1 when something is.
#
# Printed for a person: one block per finding with a blank line between them,
# each clause of `what` (joined by "; ") on a line of its own, the hint after an
# arrow, then a count by kind. Coloured on a terminal (the kind, paths, the
# hint) unless NO_COLOR is set; --color=always|never overrides. --json is the
# same findings, never coloured, for scripts.

doctor_findings=()
finding() { # finding KIND PLACE WHAT [HINT]
  doctor_findings+=("$(jq -n -c --arg k "$1" --arg p "$2" --arg w "$3" --arg h "${4:-}" \
    '{kind: $k, place: $p, what: $w, hint: (if $h == "" then null else $h end)}')")
}

# The clones here, once: `clone_dirs` (every repository `repos` lists, nested
# ones and local-only members too) and `clone_key` (directory -> owner/name of
# its origin, when it has one).
declare -A clone_key=()
clone_dirs=()
# `place_dirs`: the clones and their linked worktrees, the places a session may
# have run in (Claude's folders are kept for those).
place_dirs=()
doctor_clones() {
  local d u w
  mapfile -t clone_dirs < <("$repos_cmd" --json 2>/dev/null | jq -r '.repos[].path')
  place_dirs=("${clone_dirs[@]}")
  for d in "${clone_dirs[@]}"; do
    while IFS= read -r w; do
      [ -z "$w" ] || place_dirs+=("$w")
      [ -z "$w" ] || wt_of[$w]=$d
    done < <(wt_list "$d")
    u=$(git -C "$d" config --get remote.origin.url 2>/dev/null) || continue
    clone_key[$d]=$(url_key "$u")
  done
}
# places_named NAME: the clones and worktrees here whose last part is NAME.
places_named() {
  local d
  for d in "${place_dirs[@]}"; do
    [ "${d##*/}" != "$1" ] || printf '%s\n' "$d"
  done | LC_ALL=C sort -u
}
# clones_of KEY: the directories here whose origin is KEY, one per line, in
# any case (GitHub's names ignore it: INDIMO is indimo).
clones_of() {
  local d k
  for d in "${clone_dirs[@]}"; do
    k=${clone_key[$d]:-}
    [ "${k,,}" != "${1,,}" ] || printf '%s\n' "$d"
  done
}
# clones_named NAME: the directories here whose last part is NAME.
clones_named() {
  local d
  for d in "${clone_dirs[@]}"; do
    [ "${d##*/}" != "$1" ] || printf '%s\n' "$d"
  done
}
abs_place() { case $1 in /*) printf '%s\n' "$1" ;; *) printf '%s/%s\n' "$HOME" "$1" ;; esac; } # a store path, absolute

# store_renamed OLD NEW: whether the store's history says that the group keyed
# OLD is keyed NEW now: `rename` (and `publish`) commit "OLD is NEW now" there,
# on whichever host ran them.
store_renamed() {
  store_on && [ -e "$store/.git" ] || return 1
  git -C "$store" log --format=%s 2>/dev/null | grep -qF -- ": $1 is $2 now"
}
# layout_renamed HOST DIR HERE THERE: DIR is a group here whose origin names it
# HERE, and HOST's store names it THERE. Two names for one place: say which is
# the newer when the store's history knows (a rename is committed there), with the
# command that makes this host follow; say only the two names when it does not.
layout_renamed() {
  local h=$1 dir=$2 here=$3 there=$4 ho=${3%%/*} to=${4%%/*} url new
  # Only a rename (the same owner), and only between names a remote gave.
  if [[ $here != path:* && $there != path:* && ${ho,,} == "${to,,}" ]]; then
    if store_renamed "$here" "$there"; then
      url=$(git -C "$dir" config --get remote.origin.url)
      new=$(swap_name "$url" "${here#*/}" "${there#*/}")
      finding layout "$(tilde "$dir")" "$h has $there here; this host has $here, which was renamed to $there (the store's history says so)" \
        "git -C $(tilde "$dir") remote set-url origin $new && group -C $(tilde "$dir") record"
      return
    fi
    if store_renamed "$there" "$here"; then
      finding layout "$(tilde "$dir")" "$h has $there here, which is the name this was renamed from; $h has not followed the rename to $here yet" \
        "group doctor, on $h"
      return
    fi
  fi
  finding layout "$(tilde "$dir")" "$h has $there here; this host has $here"
}

# The store: every host's file against this machine.
doctor_layout() {
  store_on || return 0
  local pre post f h k p dir here m skip name own mp
  local missing=()
  pre=${store_file%%\{host\}*} post=${store_file#*\{host\}}
  own=$(store_path)
  for f in "$store/$pre"*"$post"; do
    [ -f "$f" ] || continue
    h=${f#"$store/$pre"}
    h=${h%"$post"}
    missing=()
    # Outermost first, so a group under one that is missing is not said again.
    while IFS=$'\t' read -r p k; do
      [ -n "$p" ] || continue
      dir=$(abs_place "$p")
      skip=false
      for m in "${missing[@]}"; do
        case $dir in "$m"/*) skip=true ;; esac
      done
      [ "$skip" = false ] || continue
      if [ "$f" = "$own" ]; then
        if [ ! -e "$dir/.git" ]; then
          missing+=("$dir")
          here=$(clones_of "$k" | head -n 1)
          if [ -n "$here" ]; then
            finding layout "$(tilde "$dir")" "this host's store says $k is here; it is at $(tilde "$here")" "group -C $(tilde "$here") record"
          else
            finding layout "$(tilde "$dir")" "this host's store says $k is here, and nothing is" "group record -r in the group above it"
          fi
        fi
        continue
      fi
      if [ -e "$dir/.git" ]; then
        here=$(group_key "$dir")
        if [ "${here,,}" != "${k,,}" ]; then
          layout_renamed "$h" "$dir" "$here" "$k"
          continue
        fi
        # The same repository, spelt otherwise in this clone's origin: the
        # store keys each host's sections by its own spelling, so they would
        # not meet.
        [ "$here" = "$k" ] ||
          finding layout "$(tilde "$dir")" "its origin spells $here, and $h's store $k" \
            "git -C $(tilde "$dir") remote set-url origin $(swap_name "$(git -C "$dir" config --get remote.origin.url)" "${here#*/}" "${k#*/}" | sed "s#/${here%%/*}/#/${k%%/*}/#")"
        while IFS= read -r name; do
          [ -n "$name" ] || continue
          # A name that is no member here is the other host's business.
          mp=$(gm "$dir" "$name" path) || continue
          is_active "$dir" "$name" "$mp" ||
            finding carry "$(tilde "$dir")" "$h carries $name in $k, this host does not" "group -C $(tilde "$dir") select $name && group -C $(tilde "$dir") sync"
        done < <(git config -f "$f" --get-all "group.$k.carry" 2>/dev/null)
        continue
      fi
      missing+=("$dir")
      case $k in
        path:*)
          finding layout "$(tilde "$dir")" "$h has a local-only group here (no remote), which cannot come here" "group publish $(tilde "$dir"), on $h"
          ;;
        *)
          here=$(clones_of "$k" | head -n 1)
          if [ -n "$here" ]; then
            finding layout "$(tilde "$dir")" "$h has $k here; this host has it at $(tilde "$here")" "group move $(tilde "$here") $(tilde "$dir")"
          else
            finding layout "$(tilde "$dir")" "$h has $k here; it is not cloned on this host" "git clone (its url) $(tilde "$dir") && group -C $(tilde "$dir") sync -r"
          fi
          ;;
      esac
    done < <(store_sections "$f" | while IFS= read -r k; do
      p=$(git config -f "$f" --get "group.$k.path" 2>/dev/null) && printf '%s\t%s\n' "$p" "$k"
    done | LC_ALL=C sort)
    if [ "$f" != "$own" ] && [ -n "$(store_sections "$f")" ] &&
      [ -z "$(git config -f "$f" --get-regexp '^group\..*\.path$' 2>/dev/null)" ]; then
      finding layout "$h" "$h's store file records no places (written before the store had them)" "group record -r in each of its top groups, on $h"
    fi
  done
}

# Groups here: members not where their group records them.
doctor_members() {
  local d name path url k other found
  for d in "${clone_dirs[@]}"; do
    is_group "$d" || continue
    while IFS=$'\t' read -r name path; do
      [ -n "$name" ] || continue
      kept "$d" "$name" || continue
      url=$(gm "$d" "$name" url) || continue
      k=$(url_key "$(remote_url "$d" "$url")")
      if present "$d/$path"; then
        other=${clone_key[$d/$path]:-}
        [ -z "$other" ] || [ "${other,,}" = "${k,,}" ] ||
          finding member "$(tilde "$d/$path")" "the group records $k here, and $other is here"
        continue
      fi
      found=$(clones_of "$k" | head -n 1)
      [ -n "$found" ] || continue
      finding member "$(tilde "$d/$path")" "not here, but $k is cloned at $(tilde "$found")" "group move $(tilde "$found") $(tilde "$d/$path")"
    done < <(members "$d")
  done
}

# A clone two groups record: the group around a folder holds a clone as a
# member, and the group the folder was made holds it too (`new --adopt` over
# clones its parent held, before that moved them). `add` in the inner group
# makes the outer ones let it go.
doctor_parents() {
  local d name path c h holders what inner
  declare -A held=()
  for d in "${clone_dirs[@]}"; do
    is_group "$d" || continue
    while IFS=$'\t' read -r name path; do
      [ -n "$path" ] || continue
      present "$d/$path" || continue
      held[$d/$path]+="$d"$'\n'
    done < <(
      members "$d"
      locals "$d"
    )
  done
  while IFS= read -r c; do
    [ -n "$c" ] || continue
    # The groups that hold it, the outermost first: all are above it.
    mapfile -t holders < <(grep . <<<"${held[$c]}" | sort -u | awk '{ print length($0) "\t" $0 }' | sort -n | cut -f2)
    [ "${#holders[@]}" -ge 2 ] || continue
    what="" inner=""
    for h in "${holders[@]}"; do
      what+="${what:+; }$(tilde "$h") holds it as ${c#"$h"/}"
      inner=$h
    done
    finding parents "$(tilde "$c")" "$what" "group -C $(tilde "$inner") add $(tilde "$c")"
  done < <(printf '%s\n' "${!held[@]}" | LC_ALL=C sort)
}

# A gitfile that points nowhere. A submodule that git absorbed into its
# superproject, and a linked worktree, have a `.git` that is a file, `gitdir:
# PATH`. When PATH is not there (it was absolute and the repository moved, or
# the repository was moved by hand), git cannot read the clone at all, and every
# check that asks git about it (its origin, whether it is dirty) goes quiet
# instead of failing; `repos` calls it clean. Found in forest/artifacts, 2026-12-10.
# Worse, `git submodule foreach` fails for the whole superproject while one of its
# submodules is like that, so `repos` lists none of them: the candidates are found
# from each clone's own .gitmodules (at any depth), not from `clone_dirs` alone.
# sub_dirs DIR: the directories DIR's .gitmodules names that are checked out, at
# any depth, whether or not git can read them.
sub_dirs() {
  local name path
  [ -f "$1/.gitmodules" ] || return 0
  while IFS=$'\t' read -r name path; do
    [ -n "$path" ] && [ -e "$1/$path/.git" ] || continue
    printf '%s\n' "$1/$path"
    sub_dirs "$1/$path"
  done < <(members "$1")
}
# gitfile_dirs: every clone, linked worktree and submodule here, once each.
gitfile_dirs() {
  local d
  {
    printf '%s\n' "${place_dirs[@]}"
    for d in "${clone_dirs[@]}"; do sub_dirs "$d"; done
  } | LC_ALL=C sort -u
}
# gitfile_target DIR: where the .git file of DIR sends git, absolute (a relative
# path is against DIR); fails when DIR's .git is no file, or says no gitdir.
gitfile_target() {
  local t
  [ -f "$1/.git" ] || return 1
  t=$(sed -n 's/^gitdir: //p' "$1/.git" | head -n 1)
  [ -n "$t" ] || return 1
  case $t in /*) printf '%s\n' "$t" ;; *) printf '%s\n' "$1/$t" ;; esac
}
# gitfile_plan DIR TARGET: what would mend it, never guessed, as `gf_new` (the
# relative path a submodule's gitfile should hold: the one directory above DIR
# that has .git/modules/<the name in TARGET>), or `gf_main` (a linked worktree:
# the clone that lists it, whose `git worktree repair` does it), or `gf_why`
# (the reason there is none).
gf_new="" gf_main="" gf_why=""
declare -A wt_of=() # linked worktree -> the clone that lists it
gitfile_plan() {
  local d=$1 t=$2 name p cands=()
  gf_new="" gf_main="" gf_why=""
  case $t in
    */.git/modules/*)
      name=${t#*/.git/modules/}
      p=$(dirname -- "$d")
      while [ -n "$p" ] && [ "$p" != / ]; do
        [ ! -d "$p/.git/modules/$name" ] || cands+=("$p")
        p=$(dirname -- "$p")
      done
      case ${#cands[@]} in
        1) gf_new=$(realpath -m --relative-to="$d" "${cands[0]}/.git/modules/$name") ;;
        0) gf_why="no directory above it has .git/modules/$name" ;;
        *) gf_why="${#cands[@]} directories above it have .git/modules/$name ($(tilde_list "${cands[@]}")): which one is it?" ;;
      esac
      ;;
    */.git/worktrees/*)
      if [ -n "${wt_of[$d]:-}" ]; then gf_main=${wt_of[$d]}; else gf_why="no clone here lists it as a worktree"; fi
      ;;
    *) gf_why="it points into no .git/modules or .git/worktrees folder, so there is nothing to look for" ;;
  esac
}
doctor_gitfile() {
  local d t what hint
  while IFS= read -r d; do
    t=$(gitfile_target "$d") || continue
    [ ! -d "$t" ] || continue
    gitfile_plan "$d" "$t"
    what="its .git file points at $(tilde "$t"), which is not there: git cannot read this clone, so the checks that ask git about it see nothing"
    hint=""
    if [ -n "$gf_new" ]; then
      hint="group doctor --fix (writes gitdir: $gf_new)"
    elif [ -n "$gf_main" ]; then
      hint="group doctor --fix (git -C $(tilde "$gf_main") worktree repair $(tilde "$d"))"
    else
      what+="; $gf_why"
    fi
    finding gitfile "$(tilde "$d")" "$what" "$hint"
  done < <(gitfile_dirs)
}
# doctor_fix_gitfile: the mend above, for each, checked: git must read the clone
# afterwards (it is its own, top level included), or the file is put back as it
# was. Said with what the file held, so that it can be undone by hand.
doctor_fix_gitfile() {
  local d t old status=0
  while IFS= read -r d; do
    t=$(gitfile_target "$d") || continue
    [ ! -d "$t" ] || continue
    gitfile_plan "$d" "$t"
    blk_head gitfile "$d"
    blk_line "its .git file says gitdir: $(tilde "$t"), which is not there"
    if [ -z "$gf_new" ] && [ -z "$gf_main" ]; then
      blk_no "left as it is: $gf_why"
      status=1
      continue
    fi
    if [ "$dry" = true ]; then
      if [ -n "$gf_new" ]; then blk_do "would write gitdir: $gf_new"; else blk_do "would run git -C $(tilde "$gf_main") worktree repair $(tilde "$d")"; fi
      continue
    fi
    old=$(cat -- "$d/.git")
    if [ -n "$gf_new" ]; then
      printf 'gitdir: %s\n' "$gf_new" >"$d/.git"
    else
      git -C "$gf_main" worktree repair "$d" >/dev/null 2>&1
    fi
    if git -C "$d" rev-parse --git-dir >/dev/null 2>&1 && [ "$(git -C "$d" rev-parse --show-toplevel 2>/dev/null)" = "$(realpath -- "$d")" ]; then
      if [ -n "$gf_new" ]; then blk_do "wrote gitdir: $gf_new; git reads it now (it said: $old)"; else blk_do "git -C $(tilde "$gf_main") worktree repair: git reads it now (it said: $old)"; fi
    else
      printf '%s\n' "$old" >"$d/.git"
      blk_no "left as it is: git still cannot read it after the change (the file is as it was)"
      status=1
    fi
  done < <(gitfile_dirs)
  return "$status"
}

# A repository named like a group (the prefix `publish` puts before a group's
# folder name, dots.group.publishPrefix) is one the tool made as a group. When it
# holds submodules that are not kept like clones, it is half converted: `group`
# leaves it out of everything group-shaped (status, record, doctor), which is how
# `demos` stayed unrecorded. Any other repository that holds submodules is a
# member or an ordinary repository with submodules: nothing is said of it. Inert
# when no prefix is set.
doctor_halfgroup() {
  local d k name path left cmds
  [ -n "$publish_prefix" ] || return 0
  for d in "${clone_dirs[@]}"; do
    k=${clone_key[$d]:-}
    case ${k#*/} in "$publish_prefix"*) ;; *) continue ;; esac
    [ -f "$d/.gitmodules" ] || continue
    left="" cmds=""
    while IFS=$'\t' read -r name path; do
      [ -n "$name" ] || continue
      kept "$d" "$name" && continue
      left+="${left:+, }$path"
      cmds+="${cmds:+ && }group -C $(tilde "$d") add $(tilde "$d/$path")"
    done < <(members "$d")
    [ -n "$left" ] || continue
    finding halfgroup "$(tilde "$d")" "named like a group ($k), but it holds submodules that are not kept like clones: $left; group leaves them out of status, record and doctor" "$cmds"
  done
}

# Claude Code's project folders: the directory each was kept for, as the
# newest session in it recorded (the folder's own name is lossy: every
# character but a letter or a digit becomes -).
# tilde_list PATH...: the paths with the home as ~, comma separated.
tilde_list() {
  local p o=""
  for p in "$@"; do o+="${o:+, }$(tilde "$p")"; done
  printf '%s\n' "$o"
}
# claude_new_place CWD: where a directory that is gone is now, by the name of the
# clone that holds it: the nearest part of CWD (from the end) that is the name
# of exactly one clone here, and the rest of CWD below that clone. Succeeds with
# `np_new` (the place) and `np_exact` (true when it is the clone itself); fails
# (1) with none, (2) with several clones of that name, `np_clones` (the
# clones). Not called in a subshell: it sets those.
np_new="" np_exact=false np_clones=()
claude_new_place() {
  local p=$1 rest=""
  np_new="" np_exact=false np_clones=()
  while [ -n "$p" ] && [ "$p" != / ] && [ ! -d "$p" ]; do
    mapfile -t np_clones < <(places_named "${p##*/}")
    if [ ${#np_clones[@]} -gt 1 ]; then return 2; fi
    if [ ${#np_clones[@]} -eq 1 ] && [ -d "${np_clones[0]}$rest" ]; then
      np_new=${np_clones[0]}$rest
      [ -n "$rest" ] || np_exact=true
      return 0
    fi
    rest=/${p##*/}$rest
    p=${p%/*}
  done
  np_clones=()
  return 1
}
doctor_claude() {
  local f cwd c rc hint to what
  [ -d "$claude_dir/projects" ] || return 0
  declare -A claude_names=()
  for c in "${place_dirs[@]}"; do claude_names[$(claude_name "$c")]=1; done
  for f in "$claude_dir/projects"/*/; do
    f=${f%/}
    cwd=$(claude_cwd "$f")
    [ -n "$cwd" ] && [ ! -d "$cwd" ] || continue
    # Renamed already: its sessions began at the old place, and its name is
    # that of a clone here.
    [ -z "${claude_names[${f##*/}]:-}" ] || continue
    claude_new_place "$cwd"
    rc=$?
    what="kept for $(tilde "$cwd"), which is gone"
    hint=""
    if [ "$rc" -eq 0 ]; then
      to=$claude_dir/projects/$(claude_name "$np_new")
      # Named for where its directory is now: renamed already, the sessions still say the old place.
      [ "$f" != "$to" ] || continue
      if [ "$np_exact" = true ]; then what+="; $(tilde "$np_new") has its name"; else what+="; $(tilde "$np_new") is its place now"; fi
      if [ -e "$to" ]; then
        hint="group doctor --fix --merge-claude (a session was started at the new place, so $(tilde "$to") exists already: this merges the old folder into it; with -n it says first what would move)"
      else
        hint="group doctor --fix (renames it to $(tilde "$to"))"
      fi
    elif [ "$rc" -eq 2 ]; then
      what+="; ${#np_clones[@]} clones have its name ($(tilde_list "${np_clones[@]}")): which one is it?"
    fi
    finding claude "$(tilde "$f")" "$what" "$hint"
  done
}

# cj_found_pairs: the places ~/.claude.json names that are gone, with where they
# are now: lines "OLD<TAB>NEW". Two sources, and nothing is guessed:
#  - a path in a `githubRepoPaths` list that is gone, when the one clone here with
#    that owner/repo (any case) has the same last part (a directory moved by hand;
#    a list may also hold worktrees and directories long deleted, which are not
#    that clone);
#  - a pair `move` left (cj_pending) whose old place is gone and whose new one is there.
cj_found_pairs() {
  local key p old new cs=()
  declare -A seen=()
  [ -f "$claude_json" ] || return 0
  while IFS=$'\t' read -r key p; do
    [ -n "$p" ] && [ ! -e "$p" ] || continue
    mapfile -t cs < <(clones_of "$key")
    [ ${#cs[@]} -eq 1 ] && [ "${p##*/}" = "${cs[0]##*/}" ] || continue
    [ -z "${seen[$p]:-}" ] || continue
    seen[$p]=1
    printf '%s\t%s\n' "$p" "${cs[0]}"
  done < <(jq -r '(.githubRepoPaths // {}) | if type == "object" then to_entries[] else empty end | .key as $k | (.value | if type == "array" then .[] else empty end) | select(type == "string" and startswith("/")) | [$k, .] | @tsv' "$claude_json" 2>/dev/null)
  [ -f "$cj_pending" ] || return 0
  while IFS=$'\t' read -r old new; do
    [ -n "$old" ] && [ ! -e "$old" ] && [ -d "$new" ] || continue
    [ -z "${seen[$old]:-}" ] || continue
    seen[$old]=1
    printf '%s\t%s\n' "$old" "$new"
  done <"$cj_pending"
}
# The keys of ~/.claude.json that name a place that is gone and have somewhere to
# go (cj_found_pairs). Not every key whose directory is gone: the file keeps one
# for every directory ever run in, and that would be noise for ever.
doctor_claudejson() {
  local pairs old new pj plan nk ng nc what hint
  [ -f "$claude_json" ] || return 0
  pairs=$(cj_found_pairs)
  [ -n "$pairs" ] || return 0
  while IFS=$'\t' read -r old new; do
    pj=$(cj_pairs_json "$old"$'\t'"$new")
    [ "$pj" != "[]" ] || continue
    plan=$(cj_plan "$pj") || continue
    nk=$(grep -c '^P' <<<"$plan")
    ng=$(grep -c '^G' <<<"$plan")
    nc=$(grep -c $'^P\t.*\t1$' <<<"$plan")
    [ $((nk + ng)) -gt 0 ] || continue
    what="$(tilde "$claude_json") names it ($nk project key(s), $ng repo path(s)) and it is gone; $(tilde "$new") is its place now"
    if [ "$nc" -gt 0 ]; then
      hint="group doctor --fix --merge-claude (a session was started at the new place, so the file has a key for it: this merges the old one into it; with -n it says first what would move)"
    else
      hint="group doctor --fix (rewrites them, once no Claude Code session is open)"
    fi
    finding claudejson "$(tilde "$old")" "$what" "$hint"
  done <<<"$pairs"
}

# home_path_pat: an ERE for a path under the repos root, in each spelling of the
# home directory (the real one, ~, $HOME, ${HOME}, the Nix one).
home_path_pat() {
  printf '%s' "($HOME|~|[\$]HOME|[\$][{]HOME[}]|[\$][{]config[.]home[.]homeDirectory[}])/${repos_root#"$HOME"/}/[^][ \"'\`()<>|,;]*"
}
# home_path TEXT: what home_path_pat matched, as an absolute path with the
# punctuation of a sentence cut off its end; fails for one that is templated.
home_path() {
  local p=$1
  # shellcheck disable=SC2016,SC2088 # the spellings, matched literally
  case $p in
    "$HOME"/*) ;;
    '~/'*) p=$HOME/${p#'~/'} ;;
    '$HOME/'*) p=$HOME/${p#'$HOME/'} ;;
    '${HOME}/'*) p=$HOME/${p#'${HOME}/'} ;;
    '${config.home.homeDirectory}/'*) p=$HOME/${p#'${config.home.homeDirectory}/'} ;;
    *) return 1 ;;
  esac
  while :; do
    case $p in *[.:]) p=${p%?} ;; *) break ;; esac
  done
  case $p in *'$'* | *'*'* | *'{'*) return 1 ;; esac
  printf '%s\n' "$p"
}
# gone_repo PATH: for a path that does not exist, succeed when it is drift: the
# nearest directory above it that exists is no repository (a file a repository
# here no longer has is not drift), and print what is gone (`gone_name`, the
# first part of PATH below that directory).
gone_name="" gone_dir=""
gone_repo() {
  local dir=${1%/*}
  while [ ! -e "$dir" ]; do dir=${dir%/*}; done
  git -C "$dir" rev-parse --show-toplevel >/dev/null 2>&1 && return 1
  gone_dir=$dir
  gone_name=$(missing_repo "$1" "$dir")
}
# missing_repo PATH DIR: the first part of PATH below DIR (the nearest
# directory above it that exists): the name of what is gone.
missing_repo() {
  local rest=${1#"$2"/}
  printf '%s\n' "${rest%%/*}"
}
# ignored_lines FILE: the numbers of its lines that say `group doctor: ignore`,
# each between colons (":12:"), for a substring test.
ignored_lines() { grep -n -F 'group doctor: ignore' "$1" 2>/dev/null | cut -d: -f1 | sed 's/.*/:&:/'; }
# on_demand WORKSPACE PATH: exit 0 when PATH lies in a `repos` key of the
# manifest.json beside the workspace file and that repository is cloned nowhere
# here, so `code-workspace` clones it when the workspace is opened. One cloned
# at another place is drift (the manifest's own check names it too).
on_demand() {
  local manifest rel k url
  manifest=$(dirname "$1")/manifest.json
  jq -e '.repos | type == "object"' "$manifest" >/dev/null 2>&1 || return 1
  rel=${2#"$HOME"/}
  [ "$rel" != "$2" ] || return 1
  while IFS=$'\t' read -r k url; do
    case $rel in "$k" | "$k"/*) ;; *) continue ;; esac
    [ ! -e "$HOME/$k" ] && [ -z "$(clones_of "$(url_key "$url")" | head -n 1)" ]
    return
  done < <(jq -r '.repos | to_entries[] | select(.value | type == "string") | [.key, .value] | @tsv' "$manifest")
  return 1
}
doctor_mentions() {
  [ -n "$mention_places" ] || return 0
  local file line text p dir k url c pat idpat ignored
  # A repos ID of three parts or more, in backquotes (matched literally).
  # shellcheck disable=SC2016
  idpat='`[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+(/[A-Za-z0-9_.-]+)+`'
  # A path under the repos root, in each spelling of the home directory.
  pat=$(home_path_pat)
  while IFS= read -r file; do
    grep -Iq . "$file" 2>/dev/null || continue # text only
    ignored=$(ignored_lines "$file")
    while IFS=: read -r line text; do
      [[ $ignored != *":$line:"* ]] || continue
      p=$(home_path "$text") || continue
      [ ! -e "$p" ] || continue
      # Only a repository that is gone is drift: a file a repository here no
      # longer has (renamed in its own history) is not.
      gone_repo "$p" || continue
      c=$(clones_named "$gone_name" | head -n 1)
      finding mention "$(tilde "$file"):$line" "$(tilde "$p") does not exist$([ -z "$c" ] || echo "; $(tilde "$c") has its name")"
    done < <(grep -n -o -E "$pat" "$file" 2>/dev/null | sort -u)
    while IFS=: read -r line text; do
      [[ $ignored != *":$line:"* ]] || continue
      k=${text//\`/}
      [ -d "$repos_root/${k%%/*}" ] || continue
      [ -e "$repos_root/$k" ] || finding mention "$(tilde "$file"):$line" "the repos ID $k names no repository here"
    done < <(grep -n -o -E "$idpat" "$file" 2>/dev/null | sort -u)
    case $file in
      *.code-workspace)
        # A workspace's folders, relative to the file (VS Code's own way).
        dir=$(dirname "$file")
        while IFS=: read -r line text; do
          [[ $ignored != *":$line:"* ]] || continue
          p=$(sed -E 's/^"path"[[:space:]]*:[[:space:]]*"(.*)"$/\1/' <<<"$text")
          case $p in /*) ;; *) p=$dir/$p ;; esac
          [ ! -e "$p" ] || continue
          ! on_demand "$file" "$(realpath -m -- "$p")" || continue
          c=$(clones_named "${p##*/}" | head -n 1)
          finding mention "$(tilde "$file"):$line" "the folder $(tilde "$(realpath -m -- "$p")") does not exist$([ -z "$c" ] || echo "; $(tilde "$c") has its name")"
        done < <(grep -n -o -E '"path"[[:space:]]*:[[:space:]]*"[^"]*"' "$file")
        ;;
      *.json)
        # A manifest's `repos`: place under $HOME -> url. Only a repository
        # cloned at another place is drift; one not cloned here is not.
        jq -e '.repos | type == "object"' "$file" >/dev/null 2>&1 || continue
        while IFS=$'\t' read -r p url; do
          if [ -e "$HOME/$p" ]; then
            # The key's place has a clone whose origin is another repository than
            # the url says: it was renamed (or the url never matched).
            manifest_url_new "$p" "$url" || continue
            if manifest_rewritable "$file"; then
              finding mention "$(tilde "$file")" "the repos key $p has the url of $(url_key "$url"); the clone there has origin $mu_key" "group doctor --fix (writes $mu_new)"
            else
              finding mention "$(tilde "$file")" "the repos key $p has the url of $(url_key "$url"); the clone there has origin $mu_key" "change the url to $mu_new"
            fi
            continue
          fi
          c=$(clones_of "$(url_key "$url")" | head -n 1)
          [ -z "$c" ] || finding mention "$(tilde "$file")" "the repos key $p does not exist; $(url_key "$url") is at $(tilde "$c")" "rename the key to ${c#"$HOME"/}"
        done < <(jq -r '.repos | to_entries[] | select(.value | type == "string") | [.key, .value] | @tsv' "$file")
        ;;
    esac
  done < <(mention_files)
}

# The text of the prose places (see "prose"): a path that is meant to be true now
# and names a repository that is gone from there and cloned elsewhere under the
# same name. `index.md` pages first.
doctor_prose() {
  [ -n "$prose_places" ] || return 0
  local file line text rest m pre seen p c key pat
  local -a cs
  local -A said=()
  pat=$(home_path_pat)
  while IFS= read -r file; do
    grep -Iq . "$file" 2>/dev/null || continue # text only
    grep -qE -- "$pat" "$file" 2>/dev/null || continue
    local -A hist=()
    while IFS= read -r line; do hist[$line]=1; done < <(prose_history "$file")
    while IFS=: read -r line text; do
      [ -z "${hist[$line]:-}" ] || continue
      rest=$text seen=""
      while [[ $rest =~ $pat ]]; do
        m=${BASH_REMATCH[0]}
        pre=${rest%%"$m"*}
        seen+=$pre
        # A date before the place: what was true then, not now.
        ! dated_text "$seen" || break
        seen+=$m
        rest=${rest#*"$pre$m"}
        p=$(home_path "$m") || continue
        [ ! -e "$p" ] || continue
        gone_repo "$p" || continue
        mapfile -t cs < <(clones_named "$gone_name")
        [ ${#cs[@]} -gt 0 ] || continue
        key=$file:$line:$p
        [ -z "${said[$key]:-}" ] || continue
        said[$key]=1
        if [ ${#cs[@]} -eq 1 ]; then c="$(tilde "${cs[0]}") has its name"; else c="${#cs[@]} clones have its name ($(tilde_list "${cs[@]}"))"; fi
        finding prose "$(tilde "$file"):$line" "$(tilde "$p") does not exist; $c"
      done
    done < <(grep -nE -- "$pat" "$file")
  done < <(prose_files)
}

# The `rebuild` aliases are made at each switch, so one names the places of the
# generation in use (see "the rebuild helper"): a place it names that is gone and
# cloned elsewhere under the same name is said, with the command that has the new
# place, to type by hand once.
doctor_rebuild() {
  local name body m p old cmd what pat seen
  local -a cs
  pat=$(home_path_pat)
  while IFS=$'\t' read -r name body; do
    [ -n "$name" ] || continue
    what="" cmd=$body seen=" "
    while IFS= read -r m; do
      p=$(home_path "$m") || continue
      [ ! -e "$p" ] || continue
      gone_repo "$p" || continue
      mapfile -t cs < <(clones_named "$gone_name")
      [ ${#cs[@]} -eq 1 ] || continue
      old=$gone_dir/$gone_name
      [[ $seen != *" $old "* ]] || continue
      seen+="$old "
      what+="${what:+; }the alias $name names $(tilde "$old"), which is gone; $(tilde "${cs[0]}") has its name"
      cmd=$(sub_place "$old" "${cs[0]}" <<<"$cmd")
    done < <(grep -o -E -- "$pat" <<<"$body")
    [ -z "$what" ] ||
      finding rebuild "$(tilde "$zshrc")" "$what; the alias is made at each switch, so the first rebuild after the fix is typed by hand, once" "$cmd"
  done < <(rebuild_aliases)
}

# The registry: a group here with a remote has an entry.
doctor_registry() {
  [ -n "$registry" ] && [ -f "$registry" ] || return 0
  local d k keys
  keys=$(registry_keys)
  for d in "${clone_dirs[@]}"; do
    k=${clone_key[$d]:-}
    [ -n "$k" ] || continue
    is_group "$d" || continue
    grep -qixF -- "$k" <<<"$keys" ||
      finding registry "$(tilde "$d")" "the group $k has no entry in $(tilde "$registry")" "add [repos.\"$k\"] (devlog = false unless it has a folder of its own)"
  done
}

# manifest_url_new KEY URL: the clone at ~/KEY has an origin that names another
# repository than URL does (compared as GitHub does, case aside). Succeeds with
# `mu_key`, the owner/name of that origin, and `mu_new`, URL as the manifest
# spells it (its form, its .git) naming that repository. Fails for a place that
# is no clone, a clone with no origin, and the same repository.
mu_key="" mu_new=""
manifest_url_new() {
  local o k m u=${2%/} suffix=""
  [ -e "$HOME/$1/.git" ] || return 1
  o=$(git -C "$HOME/$1" config --get remote.origin.url 2>/dev/null) || return 1
  k=$(url_key "$o")
  m=$(url_key "$2")
  [ -n "$k" ] && [ -n "$m" ] && [ "${k,,}" != "${m,,}" ] || return 1
  mu_key=$k
  # The last two parts are the owner and the name; a .git after them stays.
  case $u in *.git) u=${u%.git} suffix=.git ;; esac
  mu_new=$(sed -E "s#[^/:]+/[^/:]+\$#$k#" <<<"$u")$suffix
}
# manifest_rewritable FILE: FILE is the manifest of a directory in the rewrite
# list, so that `doctor --fix` writes it.
manifest_rewritable() {
  case $1 in */vscode/manifest.json) ;; *) return 1 ;; esac
  grep -qxF -- "${1%/vscode/manifest.json}" <<<"$rewrite_places"
}
url_awk=$(
  cat <<'AWK'
BEGIN {
  while ((getline l < pairs) > 0) {
    split(l, a, "\t")
    n++
    key[n] = "\"" a[1] "\""
    old[n] = "\"" a[2] "\""
    new[n] = "\"" a[3] "\""
  }
}
{
  for (i = 1; i <= n; i++) {
    p = index($0, key[i])
    if (p == 0) continue
    rest = substr($0, p + length(key[i]))
    if (!match(rest, /^[ \t]*:[ \t]*/)) continue
    val = substr(rest, RLENGTH + 1)
    if (substr(val, 1, length(old[i])) != old[i]) continue
    $0 = substr($0, 1, p - 1 + length(key[i])) substr(rest, 1, RLENGTH) new[i] substr(val, length(old[i]) + 1)
  }
  print
}
AWK
)
# doctor_fix_urls PLACE: in PLACE's manifest, each repos url that names another
# repository than the clone at its key does follows that clone's origin (a rename
# that was made elsewhere or by hand): plain text substitution of that one value,
# on the key's line, committed alone. Refused, said and nothing changed, when
# PLACE is no repository, is on no branch or in the middle of an operation, or
# its manifest has uncommitted changes (the same refusals as the places').
doctor_fix_urls() {
  local place=$1 manifest=$1/vscode/manifest.json pairs new p url why n
  [ -f "$manifest" ] || return 0
  pairs=$(mktemp)
  while IFS=$'\t' read -r p url; do
    case $p$url in *\"* | *\\*) continue ;; esac
    manifest_url_new "$p" "$url" || continue
    printf '%s\t%s\t%s\n' "$p" "$url" "$mu_new" >>"$pairs"
  done < <(jq -r '.repos // {} | to_entries[] | select(.value | type == "string") | [.key, .value] | @tsv' "$manifest" 2>/dev/null)
  if [ ! -s "$pairs" ]; then
    rm -f -- "$pairs"
    return 0
  fi
  n=$(grep -c . "$pairs")
  if [ "$(git -C "$place" rev-parse --show-toplevel 2>/dev/null)" != "$(realpath -- "$place")" ]; then
    echo "$(tilde "$place") is not a repository: its urls were not rewritten"
    rm -f -- "$pairs"
    return 1
  fi
  if why=$(busy "$place"); then
    echo "$(tilde "$place"): $why: its urls were not rewritten"
    rm -f -- "$pairs"
    return 1
  fi
  if [ -n "$(git -C "$place" status --porcelain=v1 -- vscode/manifest.json 2>/dev/null)" ]; then
    echo "not rewritten: $(tilde "$manifest") has uncommitted changes (commit or discard them and run \`group doctor --fix\`)"
    rm -f -- "$pairs"
    return 1
  fi
  new=$(mktemp)
  awk -v pairs="$pairs" "$url_awk" "$manifest" >"$new"
  if cmp -s -- "$manifest" "$new" || ! jq empty "$new" 2>/dev/null; then
    echo "$(tilde "$manifest"): the urls could not be rewritten in place: left as they are"
    rm -f -- "$pairs" "$new"
    return 1
  fi
  if [ "$dry" = true ]; then echo "would rewrite the urls in $(tilde "$manifest"):"; else echo "rewrite the urls in $(tilde "$manifest"):"; fi
  awk -F'\t' '{ print "  " $1 ": " $2 " -> " $3 }' "$pairs"
  if [ "$dry" = true ]; then
    diff -u --label a/vscode/manifest.json --label b/vscode/manifest.json "$manifest" "$new" | sed 's/^/    /'
  else
    cat -- "$new" >"$manifest" || return 1
  fi
  commit_paths "$place" "$(printf "chore(group): %s manifest url(s) follow the clones' origins\n\n%s" "$n" "$(awk -F'\t' '{ print $1 ": " $2 " -> " $3 }' "$pairs")")" vscode/manifest.json
  rm -f -- "$pairs" "$new"
}

# doctor_fix: for a repository moved by hand, the files keyed by place in the
# rewrite directories. The pair comes from the manifest, never from names: a
# `repos` key whose place is gone, its url, and the one clone here with that
# origin (`clones_of`, any case). Every folder under the key follows (the prefix
# rule). A key whose repository is cloned nowhere here is left (code-workspace
# clones it when opened); one with several clones is ambiguous, and said.
doctor_fix_places() {
  local place manifest pairs key url c n status=0 cs
  [ -n "$rewrite_places" ] || {
    echo "nothing to mend: dots.group.rewrite names no directory"
    return 0
  }
  while IFS= read -r place; do
    manifest=$place/vscode/manifest.json
    [ -n "$place" ] && [ -f "$manifest" ] || continue
    pairs=$(mktemp)
    while IFS=$'\t' read -r key url; do
      [ ! -e "$HOME/$key" ] || continue
      mapfile -t cs < <(clones_of "$(url_key "$url")")
      n=${#cs[@]}
      [ "$n" -gt 0 ] || continue
      if [ "$n" -gt 1 ]; then
        echo "left alone: $key is cloned $n times here ($(paste -sd' ' - < <(for c in "${cs[@]}"; do tilde "$c"; echo; done))): which one is it?"
        continue
      fi
      case ${cs[0]} in
        "$HOME"/*) printf '%s\t%s\n' "$key" "${cs[0]#"$HOME"/}" >>"$pairs" ;;
        *) echo "left alone: $key is at $(tilde "${cs[0]}"), which is not under ~" ;;
      esac
    done < <(jq -r '.repos // {} | to_entries[] | select(.value | type == "string") | [.key, .value] | @tsv' "$manifest" 2>/dev/null)
    if [ -s "$pairs" ]; then
      rewrite_apply "$place" "$(rewrite_message "$pairs")" "$pairs" || status=1
    else
      echo "$(tilde "$place"): no repos key in its manifest names a place that is gone and has a clone elsewhere"
    fi
    rm -f -- "$pairs"
    # Then the urls: a key whose place has a clone of another repository than its url names.
    doctor_fix_urls "$place" || status=1
  done <<<"$rewrite_places"
  return "$status"
}

# doctor_fix_claude: for a repository moved by hand, its Claude folder: a folder
# kept for a directory that is gone, in the name of the one clone here that has
# the name of that directory (or of the part of it above where the sessions
# began: claude_new_place), carried as `move` would: renamed, or merged with
# --merge-claude, and left, said, while a session is open there. A folder named
# for a clone already is that clone's. Nothing is guessed: several clones of the
# name are said and left.
doctor_fix_claude() {
  local f cwd c rc to status=0
  [ "$claude_off" = false ] || return 0
  [ -d "$claude_dir/projects" ] || return 0
  declare -A claude_names=()
  for c in "${place_dirs[@]}"; do claude_names[$(claude_name "$c")]=1; done
  for f in "$claude_dir/projects"/*/; do
    f=${f%/}
    [ -d "$f" ] || continue
    cwd=$(claude_cwd "$f")
    [ -n "$cwd" ] && [ ! -d "$cwd" ] || continue
    [ -z "${claude_names[${f##*/}]:-}" ] || continue
    # Named for where its sessions began, or the report is all that is said.
    [ "${f##*/}" = "$(claude_name "$cwd")" ] || continue
    claude_new_place "$cwd"
    rc=$?
    case $rc in
      0) ;;
      2)
        blk_head claude "$f"
        blk_line "kept for $(tilde "$cwd"), which is gone; ${#np_clones[@]} clones have its name ($(tilde_list "${np_clones[@]}")): which one is it?"
        status=1
        continue
        ;;
      *) continue ;;
    esac
    to=$claude_dir/projects/$(claude_name "$np_new")
    [ "$f" != "$to" ] || continue # named for it already
    claude_open_check fix true "$cwd" "$np_new" || {
      status=1
      continue
    }
    claude_carry "$f" "$to" "$cwd" "$np_new" || status=1
  done
  return "$status"
}
# doctor_fix_claudejson: ~/.claude.json follows the places cj_found_pairs found,
# carried as `move` would: rewritten, or merged with --merge-claude, and left,
# said, while a session is open anywhere.
doctor_fix_claudejson() {
  local pairs
  [ "$claude_off" = false ] || return 0
  cj_pending_prune
  [ -f "$claude_json" ] || return 0
  pairs=$(cj_found_pairs)
  [ -n "$pairs" ] || return 0
  cj_carry "$pairs"
}
# doctor_fix ONLY: all four, for the parts ONLY names (all of them when empty).
doctor_fix() {
  local status=0
  if [[ -z $1 || ",$1," == *",mentions,"* ]]; then doctor_fix_places || status=1; fi
  if [[ -z $1 || ",$1," == *",claude,"* ]]; then doctor_fix_claude || status=1; fi
  if [[ -z $1 || ",$1," == *",claudejson,"* ]]; then doctor_fix_claudejson || status=1; fi
  if [[ -z $1 || ",$1," == *",gitfile,"* ]]; then doctor_fix_gitfile || status=1; fi
  return "$status"
}

# doctor_print FINDINGS COLOUR: the findings (a JSON array) for a person; with
# COLOUR true, in colour. A path is a word that starts with ~/ or /.
doctor_print() {
  local e="" n
  [ "$2" = true ] && e=$'\e'
  n=$(jq -r 'length' <<<"$1")
  jq -r --arg e "$e" --arg n "$n" '
    def c($code): if $e == "" then "" else $e + "[" + $code + "m" end;
    def off: c("0");
    def kindc: {layout: "1;35", carry: "1;35", member: "1;34", parents: "1;34", claude: "1;34", claudejson: "1;34", gitfile: "1;35", halfgroup: "1;31", mention: "1;33", rebuild: "1;33", prose: "1;33", registry: "1;31"}[.] // "1";
    def paths: if $e == "" then . else gsub("(?<s>^|[ (])(?<p>~?/[^ ,;()]*[^ ,;().:])"; .s + c("36") + .p + off) end;
    (map(
      (.kind as $k | c($k | kindc) + $k + off) + "  " + c("1") + .place + off + "\n"
      + (.what | split("; ") | map("  " + paths) | join("\n"))
      + (if .hint then "\n  " + c("32") + "→ " + .hint + off else "" end)
    ) | join("\n\n"))
    + "\n\n" + $n + " finding" + (if $n == "1" then "" else "s" end) + ": "
    + (group_by(.kind) | map("\(length) \(.[0].kind)") | join(", "))
  ' <<<"$1"
}
doctor_cmd() {
  local json=false only="" part found colour=auto fix=false fixed=0 prose=false
  while [ $# -gt 0 ]; do
    case $1 in
      --json) json=true ;;
      --prose) prose=true ;;
      --fix) fix=true ;;
      -n | --dry-run) dry=true ;;
      --no-claude) claude_off=true ;;
      --merge-claude) claude_merge=true ;;
      --sessions-closed) claude_closed=true ;;
      --color=auto | --color=always | --color=never) colour=${1#--color=} ;;
      --only)
        [ $# -ge 2 ] || usage
        only=$2
        shift
        ;;
      *) usage ;;
    esac
    shift
  done
  [ "$dry" = false ] || [ "$fix" = true ] || usage
  [ "$fix" = true ] || { [ "$claude_off" = false ] && [ "$claude_merge" = false ] && [ "$claude_closed" = false ]; } || usage
  # --prose names what to read: with --only, it adds the text to what is named.
  [ "$prose" = false ] || [ -z "$only" ] || only+=,prose
  ui_init "$colour"
  doctor_clones
  # What is mended first, so that the report is of what is left. With -n the
  # report would still list what the mending would have done: it is not made.
  if [ "$fix" = true ] && [[ -z $only || ",$only," == *",mentions,"* || ",$only," == *",claude,"* || ",$only," == *",claudejson,"* || ",$only," == *",gitfile,"* ]]; then
    if [ "$json" = true ]; then doctor_fix "$only" >&2 || fixed=1; else doctor_fix "$only" || fixed=1; fi
    if [ "$dry" = true ]; then
      echo
      echo "(-n: nothing was changed, and there is no report)"
      return "$fixed"
    fi
  elif [ "$fix" = true ]; then
    echo "nothing to mend in $only: --fix mends the places in the rewrite directories (mentions), Claude's folders (claude), the keys of ~/.claude.json (claudejson) and a gitfile that points nowhere (gitfile)"
  fi
  for part in layout members parents gitfile halfgroup claude claudejson mentions rebuild prose registry; do
    [[ -z $only || ",$only," == *",$part,"* ]] || continue
    # The text is read when asked for: most of what is in it is history.
    [ "$part" != prose ] || [ "$prose" = true ] || [[ ",$only," == *",prose,"* ]] || continue
    "doctor_$part"
  done
  found=$(printf '%s\n' "${doctor_findings[@]}" | jq -s -c '.')
  if [ "$json" = true ]; then
    jq --arg host "$host" '{host: $host, findings: .}' <<<"$found"
  elif [ "$found" = "[]" ]; then
    echo "nothing out of place"
  else
    if [ "$colour" = auto ]; then
      if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then colour=always; else colour=never; fi
    fi
    doctor_print "$found" "$([ "$colour" = always ] && echo true || echo false)"
    if jq -e 'any(.[]; .kind == "prose")' >/dev/null <<<"$found"; then
      echo "prose is only listed: edit the line, or end it with \`group doctor: ignore\` when it is history"
    fi
  fi
  [ "$found" = "[]" ]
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
  add | remove | drop | new | publish | move | rename)
    shift
    "${cmd}_cmd" "$@"
    ;;
  push | pull | fetch)
    shift
    group_act_cmd "$cmd" "$@"
    ;;
  doctor)
    shift
    doctor_cmd "$@"
    ;;
  -h | --help | help) usage ;;
  *) usage ;;
esac
