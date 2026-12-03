# gh-topic

Per-topic directories, addressed by PR or branch — a `gh` extension.

A topic is a directory which is associated with a branch and optionally a PR.
A topic directory name is stable for the life of the topic, so chat history
keyed to that path keeps working. Topics are local clones of the parent repo,
`gh` commands work inside the topic directory.

Topics may be created and accessed by running `gh topic <verb>` from a parent repo:

- `gh topic new <name>` — create a topic and change into it: a branch named after the topic, starting at the parent's `HEAD`.
- `gh topic goto <branch-or-pr>` — change directory, creating the topic if needed.
- `gh topic rm <branch-or-pr>` — remove a topic.
- `gh topic gc` — remove topics whose PRs are merged or closed.
- `gh topic ls` — list this repo's topics: PR number, directory, and branch.

## Usage

```bash
cd <any repo>
gh topic new my-topic --open # same, plus open-or-focus the IDE window
# work, commit…
gh pr create                # plain gh, from this point on `topic goto` works
# edit code, push
# change directories
gh topic goto my-topic      # changes directory, create topic my-topic if necessary
gh topic goto 234           # alternatively indexed by PR
gh topic goto --open 234    # same, plus open-or-focus the IDE window
gh topic rm my-topic        # remove one topic (refuses unmerged changes)
gh topic rm my-topic --force # remove it even with unmerged changes
gh topic gc --dry-run       # list what would be removed, non-destructively
gh topic gc                 # remove topics whose PRs have been merged or closed
gh topic gc --force         # remove even topics with unmerged changes
gh topic ls                 # list topics: PR number, branch, directory
```

## Install

Requires `gh`, and `git`.

```bash
gh extension install holmanb/gh-topic
```

## Setup

`gh topic new` and `gh topic goto` print the topic's directory. To
automatically change directory, add a wrapper to your shell config:

### bash

Add to `.bashrc`:

```bash
gh() {
  case "$1 $2" in
  "topic new" | "topic goto")
    local dir
    dir=$(command gh topic "$2" "${@:3}") && cd "$dir"
    ;;
  *) command gh "$@" ;;
  esac
}
```

### fish

Run:

```fish
function gh
    switch "$argv[1] $argv[2]"
    case "topic new" "topic goto"
        set --local dir (command gh topic $argv[2] $argv[3..-1])
        and cd $dir
    case '*'
        command gh $argv
    end
end
funcsave gh
```

## Mapping

A worktree-based workflow is replaced as follows:

| worktree workflow | gh topic |
| --- | --- |
| `git worktree add <dir> -b <branch>`, then `cd <dir>` | `gh topic new <branch>` |
| `cd <dir>` to resume, `gh pr checkout <pr>` to review | `gh topic goto <branch-or-pr>` |
| `git worktree remove <dir>`, then `git branch -d <branch>` | `gh topic rm <branch-or-pr>` |
| removing several finished worktrees | `gh topic gc` |
| `git worktree list` | `gh topic ls` |

The directory is derived from the repo and branch, so there is no location
to choose or remember (and therefore no other stored state), and `gc` reads
each PR's state instead of you recalling which topics are done.

## Notes

Topic directories live under `GH_TOPIC_ROOT/gh-topic` (default:
`$XDG_DATA_HOME/gh-topic`, falling back to `$HOME/.local/share/gh-topic`),
named `<repo>-<branch>`. The `gh-topic` subdirectory isolates topics from
unrelated content, so `gc` — which removes directories matching
`<repo>-<branch>` whose PRs are merged or closed — cannot reach anything
outside it.

`new --open` and `goto --open` launch an IDE, `code` by default,
configurable via `GH_TOPIC_EDITOR`.

Each topic is an independent clone with its own remotes, so fetching inside
a topic updates only that topic.
`rm` removes the topic's directory, and with it the branch — a topic is an
independent clone, so the branch lives nowhere else. A topic with unmerged
changes is refused without `--force`, and a directory that is not a clone is
refused outright, so user data is never deleted.

Removal is ownership-scoped: the topic-root namespace is shared, and `-` is
legal in both repo and branch names, so `tako-2-feature` may be another
repo's topic that collides with this repo's branch `2-feature`. Before
removing, `gc` and `rm` prove the directory is this repo's clone by resolving
the repo inside it: a hand-made directory is kept (`not a topic`), another
repo's is kept (`belongs to <repo>`) — `--force` overrides unmerged changes
but never ownership, since `gc` must never cross repos. `rm` removes another
repo's directory only with `--force`. A directory `gh` cannot resolve is not
proof of foreignness, so `gc` keeps it and `rm` removes it. `ls` hides
hand-made directories but lists another repo's clones — a listing is not a
removal.
Branch names may contain `/`, which cannot appear in a directory name; `/` is
percent-encoded (`feat/x` → `<repo>-feat%2Fx`), so one branch is always one
directory.

A `goto` argument that is all digits is assumed to be a PR number, so an
all-numeric branch name (`123`) is not addressable by `goto`.

Branch names are git's, with one exception: a leading `-` is a valid git
ref but cannot be passed through any command line, so `new` and `goto`
refuse it.

A cross-fork PR — whose head branch lives on a fork — is addressable by
number. GitHub serves every PR head as `refs/pull/<N>/head` on the base
repo, so the topic is cloned from the parent and the head fetched from
the base repo; no fork remote is needed. The pull ref is not a branch, so the
topic has no upstream: `gc` and `rm` treat its commits as unmerged and
keep it unless `--force` is given.

gh's default-repository choice (`gh repo set-default`) is stored in git
config, which a clone does not carry. Topics copy the parent's choice, so
`gh` commands work inside a topic wherever they work in the parent; a
parent without a choice passes nothing on — run `gh repo set-default`
there once.
