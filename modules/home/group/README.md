# group

A *group* is a git repository whose members are other repositories. Each member is recorded as a submodule but kept
like an ordinary clone: it has its own `.git` directory, stays on its branch, and has `ignore = all` and `update = none`
in `.gitmodules`, so git neither shows its commits as changes in the group nor moves it. Groups nest. `group` is the one
tool for them, a wrapper over git's own submodule machinery, so that `git submodule init`, `update` or `add` are never
needed by hand. `repos` (the module next door) lists, pulls and pushes what is checked out; `group` calls it for the
whole-group actions.

Enable it with `dots.group.enable = true`; `group --help` is the short reference, the header of `group.sh` the long one.

## What a group holds

| Entry in `.gitmodules` | What it is | Pin (recorded commit) |
|---|---|---|
| `[submodule "NAME"]` | a member: a repository with a remote, cloned in place | yes, moved by `repos push` once its head is pushed |
| `[local "NAME"]` (`path =`) | a local-only member: no remote, on this machine only; the group's `.gitignore` hides it | no |
| `[reference "NAME"]` (`url =`) | a repository that lives in another group (or none): this group points at it | no |

git reads only the `submodule` sections; the other two are `group`'s own, so a clone made by plain git is not confused by
them.

## Which members a machine carries

The choice is git's own `submodule.<name>.active`, in the group's `.git/config`. With a *store* (`dots.group.store`, in
practice the hosts flake, with `dots.group.storeFile = "{host}/groups.conf"`), each host's choice is also kept in a file
of its own, in git-config syntax:

```ini
[group "thecathe/latex"]
	path = Documents/git/thecathe/latex
	carry = papers
	carry = projects
```

`path` is where the group lives on that host (under `$HOME`), written whenever `group` writes the section (`select`,
`deselect`, `record`, `new`) and kept up to date by `move`, so another host can be told the layout (`hosts` shows it).

`select` and `deselect` change both and commit that file alone (one commit per change, nothing else swept in; a store
in the middle of a merge or a rebase is written, not committed, and `group` says so). `sync` makes git's state what the
file says, and clones what is selected but not here; `sync -r` restores a whole tree on a new machine. Nix never reads
the file, so a change needs no rebuild.

## Commands

| Command | Does |
|---|---|
| `group [status] [-r] [-a] [--json]` | the tree: members, local-only members and references; with `-r` the groups under it; `-a` asks remotes about pins of members not here; a member git cannot read (a `.git` file that points nowhere, a corrupt index) shows `! git failed: ...` and, in the JSON, `dirty: null` and `error`, never "clean", and has no head or counts (git would otherwise read the group above) |
| `group select NAME...` / `deselect NAME...` | carry a member here, or not (nothing is deleted) |
| `group sync [-r]` | clone what is selected and missing, put detached members back on their branch |
| `group record [-r]` / `hosts` | write this machine's choice to the store (a section the file has under another key for the same place, the group's old name, is replaced) / show every host's |
| `group add SOURCE [PATH]` | add a member: a url (cloned in), a clone elsewhere on this machine (moved in, with the worktrees beside it), or an ordinary submodule of the group (kept like a clone from now on) |
| `group add --local DIR [PATH]` | add a clone with no remote as a local-only member |
| `group add --reference SOURCE` | point at a repository elsewhere: a clone (its origin), `OWNER/NAME` (GitHub) or a url |
| `group remove NAME [--to DIR \| --drop]` | take an entry out; a clone here moves to DIR, or is deleted when all of it is on a remote |
| `group drop NAME...` | deselect a member and delete its checkout (only when all of it is on a remote) |
| `group new [--adopt] DIR` | a group: empty, or with `--adopt` of a directory that holds clones already (each added in place: a member, or local-only without a remote; worktrees hidden); inside a group it becomes a local-only member of it, and the clones that group already holds in DIR (a `move` into a folder inside a group records them there) go to the new group, which the group around lets go of, one commit each; what it holds deeper down is for a group of its own first (innermost first) |
| `group publish [--public] [--owner O] [--name N] [--no-registry] [DIR]` | create its GitHub repository (private by default), push it; a local-only member becomes a member (refused, before anything is created, while its parent's index still holds paths below it); a group's repository is named with `dots.group.publishPrefix` before its folder name (e.g. `group-research`); a group (a directory with a `.gitmodules`) also gets its entry in the devlog's `registry.toml` (`devlog = false` and a standard rule), added before the divider of the next kind of entry and committed there alone, refused before anything is created while the devlog is on no branch, mid-operation, in no repository or has uncommitted changes in `registry.toml` (`--no-registry` leaves it out; an entry that exists, in any case, stays as it is; a run again after an interruption adds it too) |
| `group move [--no-claude] [--merge-claude] [--sessions-closed] SRC DEST` | move a repository into, out of or between groups; the files in `dots.group.rewrite` that name its old place (and its worktrees') are rewritten to the new one, and the nvim folder moves with it (see "Files keyed by place"); its Claude Code folders are renamed (see "Claude Code's project folders") and the keys of `~/.claude.json` follow (left, said, while any session is open: see "`~/.claude.json`"), and the move is refused, before anything changes, while a Claude session is open in it; then list where it is still named by its old place (`dots.group.mentions`), count the pages of `dots.group.prose` that still name it, and say when a `rebuild` alias names it, with the command to type by hand once (see "Prose and the rebuild helper"); when DEST is in no group it is a plain move, and `move` says that `repos` will not list the clone (unless it sits at OWNER/NAME) and the `group new --adopt` that makes the folder a group |
| `group rename [DIR] NAME` | rename its GitHub repository (same owner); the clone's origin, the url its group records (committed), and this host's store section follow; what still names the old name is listed (GitHub redirects it until a new repository takes it) |
| `group doctor [--json] [--prose] [--only KIND,...] [--color=WHEN]` | read-only: what no longer matches where repositories are: another host's layout (from the store; a group another host names differently, with the command that follows when the store's history says it was renamed), members moved by hand, a clone two groups record (`parents`: `group -C INNER add CLONE` makes the outer one let it go), Claude Code project folders whose place is gone (with the `doctor --fix` that carries one when a single clone has its name), the keys of `~/.claude.json` that name a place that is gone and have a place to go (`claudejson`: see "`~/.claude.json`"), a clone whose `.git` file points at a gitdir that is not there (`gitfile`: a submodule or a linked worktree git cannot read, which also hides the other submodules of its superproject from `repos`; `--fix` writes the relative path, or runs `git worktree repair`), a repository named like a group (`dots.group.publishPrefix`) that holds submodules not kept like clones (`halfgroup`: with the `group add` that keeps each), places named in `dots.group.mentions` (not a workspace folder the manifest can clone, nor a line saying `group doctor: ignore`), a manifest url that names another repository than the clone at its key does (renamed), a `rebuild` alias that names a place that is gone (`rebuild`), groups with no registry entry; with `--prose`, the text in `dots.group.prose` that is meant to be true now and names a place a repository has left (`prose`: see "Prose and the rebuild helper"); each finding a block with the command that would fix it, coloured on a terminal; exit 1 when something is found |
| `group doctor --fix [-n] [--no-claude] [--merge-claude] [--sessions-closed]` | what `move` would have done, for a repository moved by hand: rewrites the places in the `dots.group.rewrite` directories (the old place comes from the manifest, not from names), makes the manifest's urls follow the clones' origins (a repository renamed), carries the Claude Code folders (where exactly one clone has the name of the directory they were kept for), rewrites the keys of `~/.claude.json` (found through `githubRepoPaths` and the pairs `move` left; not while a session is open; it also drops the pairs of that list that nothing will visit), and mends a gitfile that points nowhere (checked: git must read the clone afterwards, or the file is put back), then reports what is left; with `-n` only says and shows what it would do |
| `group push \| pull \| fetch` | the whole group through `repos --only`: everything checked out under it, what its references point at, and the groups that hold those (they record the pushed heads) |

Every command that changes something takes `-n`/`--dry-run`, commits what it changes (one commit per repository, of
those paths alone), and never pushes, except `publish` and `push`. A group on no branch or in the middle of an
operation is left alone. Run again after an interruption, a command skips what is done.

## Things to know

- **Moving a repository changes its path**: `move` repairs worktrees and says so for `direnv`, rewrites the files in
  `dots.group.rewrite` and carries its Claude Code folders (both below), lists the lines in `dots.group.mentions`
  (hosts, the devlog registry, what is left of the workspaces) that still name the old place, and counts the pages of
  `dots.group.prose` that do (below); anything else keyed by the path needs updating by hand. `group doctor` finds what
  is left.
- **On another host**, `group doctor` reads the other hosts' files in the store (each records where its groups are)
  and says what to clone, move or select to match, outermost group first. Move a member's old clone in before
  `sync`, or the sync clones a second copy. A group with no remote cannot come over: publish it first.
  A group another host names differently (it was renamed there: `group rename` commits `OLD is NEW now` to the store)
  is told apart from two different repositories by that history: `doctor` then gives the `remote set-url` and the
  `group record` that makes this host follow (`record` replaces the section the group had under its old name), or says
  that the other host has not followed this host's rename yet. Without that history it says the two names and no command.
- **Deleting a group's directory deletes its members**, unpushed work included. `drop` and `remove --drop` check
  first; a plain `rm` does not.
- **Pushing a group can commit to another**: a reference's home group records the referenced repository's new head.
  `group push -n` shows every repository it would touch.
- **References are found through `repos where`**, which looks at the repositories `repos` lists (its owner filter
  applies).

## Files keyed by place

`dots.group.rewrite` lists git repositories whose files name repositories by their place, in the layout of the
workspaces repository (hosts: `~/workspaces`):

| File | Names a place as |
|---|---|
| `vscode/*.code-workspace` | a folder, `../../<path under ~>`, relative to the file (as many `../` as the file is deep below `~`) |
| `vscode/manifest.json` | a `repos` key or an `untracked` entry, `<path under ~>` |
| `nvim/<path under ~>/NAME.json` | the folder that mirrors the place (a session per file); the absolute paths inside, `/home/<user>/<path under ~>` for any user |

`move` (and `doctor --fix`, for a repository moved by hand) rewrites what names the old place, and the places of the
worktrees that moved with it, and moves the nvim folder: one commit in that repository, of those files alone. `-n`
prints the diff. The rewrite is plain text substitution, not `jq`, so comments and layout stay. A place is named only
when no `[A-Za-z0-9_.-]` stands on either side of it: `cloakaml` never touches `cloakaml-x`, and `cloakaml/lib/modes`
follows `cloakaml`.

- **`doctor --fix` takes the old place from the manifest**, not from names: a `repos` key whose place is gone, its url,
  and the one clone here with that origin (several are said and left alone; none is on demand, `code-workspace` clones
  it when opened). A new name is no problem, and every folder under the key follows.
- **A dirty file refuses it all.** Nothing is written unless every file it would touch is tracked and has no
  uncommitted changes, none of the new keys or nvim files exists already, and the repository is on a branch: a half
  rewrite would lose the old keys the next `doctor --fix` reads. `move` then still moves the repository, says why it
  did not rewrite and exits 1; commit or discard, then run `group doctor --fix`.
- **Other hosts see stale workspaces until they move too.** The files are the same on every host, so once the rewrite is
  pushed, a host that has not moved its clones has workspaces that name places it does not have: its `group doctor`
  says what to move; move there, then pull the repository.
- `add` of a clone from elsewhere and `remove --to` move clones too and do not rewrite: `doctor --fix` mends those.
- **A renamed repository's manifest url** follows the clone's origin: `doctor` reports a `repos` key whose clone has an
  origin that names another repository than the url does (compared as GitHub does, case aside), and `doctor --fix`
  rewrites that one value, keeping the url's form and its `.git`, in a commit of its own (`-n` shows the line). The same
  refusals as the places: not a repository, on no branch, a manifest with uncommitted changes.
- Not rewritten, only listed (`mentions`): hosts' `.nix` files and the registry, which are read by a person; and prose
  (`dots.group.prose`, below), which is only ever read.

## Claude Code's project folders

Claude Code keeps a project's memory and sessions in `~/.claude/projects/<its directory, every character but a letter
or a digit as ->/`, so a repository that moves leaves its folder behind, and a session started at the new place sees
none of it. `move` carries the folders along; `doctor --fix` does the same for a repository moved by hand. (The
directory is `$GROUP_CLAUDE_DIR`, else `$CLAUDE_CONFIG_DIR`, else `~/.claude`.)

- **Which folders.** The one named for the place, the ones whose sessions began in a directory below it (a moved group
  takes the folders of everything under it), and the ones of the worktrees that move with the clone. A folder is found by
  naming places forward and comparing, never by taking a name apart: the name is lossy (`a/b-c` and `a/b/c` are one
  name, `epi` is the start of `epi-forest`), so a folder whose sessions began at another place of that name is left. A
  folder already renamed (by an earlier `move`, or by hand) still holds sessions that began at the old place; it is found
  by its name.
- **Rename, or merge with a flag.** The folder is renamed when the new one does not exist. When it does, the folder is
  left, said, exit 1 (the move itself is done; the reason is that a session was started at the new place, so it has a
  folder of its own), until `group doctor --fix --merge-claude` (which `move` and `doctor` both name, since `move` cannot
  be run again on a repository that has moved; add `-n` to see first what would move): sessions and memory notes move across, a file
  with the same name and the same bytes is dropped, one with other bytes refuses the whole merge, nothing changed;
  `MEMORY.md` gains the lines whose link target the new index lacks (a line the new one has stays as it is) and the lines
  with no link that it lacks; both `memory/` folders are copied to `~/.cache/group/claude-backup/<time>/` first; the old
  folder goes only when empty. `-n` says what would move and how many.
- **No session open.** A session writes to the folder named for where it began: renamed under it, the folder would be
  written to again under the old name and the transcript split. A session is open when `~/.claude/sessions/<pid>.json`
  names a pid that is running with that start time (field 22 of `/proc/<pid>/stat`), or a `claude` process (the Nix
  wrapper `.claude-wrapped` too) runs in the place or below it. **`move` then refuses before it changes anything**
  (exit 1), naming the session (pid, name, directory); `doctor --fix` leaves that folder and goes on. Close the session
  and run again, or: `--no-claude` moves the repository and leaves its folders (`doctor --fix` carries them later),
  `--sessions-closed` when you know better than the check. A registry file that does not have the expected fields refuses
  the same way when there are folders to carry. A folder written to in the last two minutes is renamed with a note.
- **`doctor --fix`** reads the folders the way `doctor` does: kept for a directory that is gone, and exactly one clone
  or worktree has that directory's name (or the name of the part of it above where the sessions began, for a folder of a
  subdirectory): several are said and left, none is the report's. A session open at the old or the new place refuses
  that folder.
- **Other hosts** have their own `~/.claude`: run `group doctor --fix` there after moving the clones.
- **Not carried:** the text of memory notes and sessions (a note that quotes a path is yours to edit).

## `~/.claude.json`

Claude Code's own file (one per host, written by every session that runs; `$GROUP_CLAUDE_JSON` if set, else `$CLAUDE_CONFIG_DIR/.claude.json`, else
`~/.claude.json`) keys two things by path: `projects`, an entry for each directory a session has run in (the trust given, the allowed
tools, the MCP servers, the caches of the last session), and `githubRepoPaths`, a list of paths per `owner/repo`. Left
behind, a move costs the trust prompt and the approvals again at the new place. `move` and `doctor --fix` carry them
with the project folders (`--no-claude` leaves both):

- **What is rewritten:** the keys of `projects` that are the old place or below it (the clone, a directory below it,
  its worktrees that moved with it: the most specific place applies to what is under two), and every element of every
  `githubRepoPaths` list likewise, by the path boundary (`alpha-x` and `alpha.bak` are not below `alpha`). Nothing else
  in the file is read as anything but data to keep: the rewrite is a `jq` over those two keys, the result must differ
  from the file in nothing else (and `projects` must have the keys it should) or nothing is written, and the key order,
  the numbers and the file's mode are kept. A list that changed is made free of repeats; one that did not is as it was.
- **No value is ever printed** (`mcpServers` may hold environment variables and headers; the file holds the account):
  what is said is counts and keys, which are directories. `-n` names the keys, never what is in them.
- **A copy first** in `~/.cache/group/claude-backup/<time>.XXXX/claude.json` (mode 600), the newest three kept; the new
  file is made beside the old one and renamed over it (a reader never sees half a file). The file's size, time and inode
  are compared just before the rename, and the work is done again once if they changed; a file that is not JSON at the
  moment (a session writing it) is looked at again after a moment, then left, said.
- **A session open anywhere leaves the step** (said, exit 1; the repository and the folders have moved). The file is
  global: a session started before the rewrite may write it back from what it read, undoing it, and a write of ours may
  drop an update of its own. "Open" is the same test as for the folders (a registry file whose pid runs with that start
  time, or a `claude` or `.claude-wrapped` process), but of any session, not only those in the place; a closed session
  counts for nothing. `--sessions-closed` says that none is open. The pair is kept in
  `~/.cache/group/claude-json-pending`, so that `group doctor --fix` finishes it when no session is open, **also when the
  move renamed the folder** (a hand move is found otherwise, below). `doctor --fix` drops from the list the pairs it
  would never visit, saying which: the old place is there again (the clone moved back), or the new one is gone. The first version refuses; a warning and a write may
  come later if the refusals turn out to be a nuisance.
- **A key at the new place already** (a session was started there) is left, said, with the command, and kept for
  `doctor --fix`: `group doctor --fix --merge-claude` (add `-n` to see first what would be merged) merges the old entry
  into it. What the new entry has stays; what it lacks comes from the old one; `allowedTools`,
  `enabledMcpjsonServers`, `disabledMcpjsonServers` and `mcpContextUris` are united (the new entry's first); `mcpServers`
  is merged by server name, the new one winning. The old key goes. A pair is left or done whole: its repo paths do not
  move while one of its keys is left.
- **`doctor`** (kind `claudejson`) and **`doctor --fix`** find a repository moved by hand through `githubRepoPaths`: a
  path in a list that is gone, when exactly one clone here has that `owner/repo` (any case) and the same last part as the
  path (a list also holds worktrees and directories deleted long ago, which are not that clone, and a move that renamed
  the folder is not guessed), and through the pairs `move` left. Only those are reported, not every key whose directory is
  gone: the file keeps one for every directory ever run in. `--only claudejson` runs it alone.

## Prose and the rebuild helper

`dots.group.prose` lists files and directories of text (Markdown and plain text files; an entry may hold `*`, as
`~/.claude/projects/*/memory`): a devlog, the notes Claude Code keeps per project. They name repositories by their place,
and most of that is history. `group doctor --prose` (or `--only prose`) reads them and lists only what is meant to be true
now **and** names a path under the repos root whose repository is gone from there and cloned elsewhere under the same
name (so a finished worktree, a GitHub name and a file a repository no longer has are not reported). `index.md` pages
come first. **Nothing in prose is ever rewritten**: it is read by a person, so `doctor` says where, and the line is
edited by hand.

What is history is decided by the page's structure, never by a marker put in it:

- a heading with a date in it (`2026-12-03`), and what is under it, up to the next heading of the same or a higher level;
- a paragraph, list item or table row whose first words are a date (and what carries on from it, up to the next blank
  line or the next list item);
- a line with a date before the place on it ("on 2026-11-25 the user said ...");
- a line that says `group doctor: ignore`, for the history this does not see.

A `#` line inside a code fence is not a heading, and front matter is read like any other lines. On the author's devlog and
memory notes (2026-12-10), the `mentions` scan found 79 things (finished worktrees, repos IDs, removed repositories,
history); `--prose` found 17 lines that are meant to be true now.

`move` counts, for the place it left, the pages of `dots.group.prose` that still name it (by line: how many are current-state
text, how many dated history) and lists the current-state lines. It also reads the `rebuild` aliases from the shell file
home-manager makes (`$GROUP_ZSHRC`, else `~/.zshrc`): `dots.rebuild` writes them at each switch with the checkouts' paths
baked in, so after a move the alias in use still names the old place and the first rebuild cannot find its way (it is
mended only by the switch it is needed for). When an alias names the old place, `move` prints the alias's command with the
new place in it, to type by hand once, and `doctor` (kind `rebuild`) does the same for a repository moved by hand.
