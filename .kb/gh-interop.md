# Preface

`gh-topic` resolves its arguments through `gh` and clones through `git`, and the quirks of both shaped the script. This file records those quirks and the invariants built on them: how a `goto` argument becomes a branch, how PR data is read, and what a parent must look like to be cloned.

IMPORTANT: Read the `.kb/agents.md` file.


# Laws

## §1 - All digits mean a PR number

A `goto` argument that is all digits is resolved by number; anything else is a branch name. An all-numeric branch name is therefore not addressable by `goto` — accepted as a cost, not worked around.

## §2 - A branch argument must name a PR the base repo can see

`gh` finds a PR by branch name only when the head branch is in the base repo; a fork's PR is invisible to that lookup. Numbers therefore never go through the by-name path, and a branch argument without a PR dies with "no PR for branch".

## §3 - Revoked

## §4 - A deleted head is the merged state

A merged base-repo PR has its head branch deleted on origin — GitHub's post-merge default. `head_source` proves the head's presence before cloning and reports its absence as the factual cause, instead of failing later inside a half-made clone.

## §5 - PR data comes from one call, and API failure is fatal

`ls` and `gc` read PR state from a single `gh pr list --state all` call. If that call fails they die, never showing stale data. The result is a temp file scanned with `awk`, avoiding bash 4 associative arrays.

## §6 - External `jq` where stdout is redirected

`gh`'s internal `-q` flag fails when stdout is redirected, so where output lands in a file, the script pipes `gh`'s JSON through external `jq` instead.

## §7 - A cross-fork head is fetched from the base repo

GitHub serves every PR head as `refs/pull/<N>/head` on the base repo, which is not necessarily the parent's origin — in a fork workflow origin is the user's fork, which serves no pull refs. The base repo is resolved through `gh` (the PR's `url` names it; its clone URL per gh's protocol config) and the head fetched from there, so no fork remote is needed. `head_source` decides where the head lives — origin's same-named branch is the head only when its sha matches the base's pull ref, a coincidence is not the head — and dies before any clone when the pull ref is missing. The pull ref is not a branch, so the topic has no upstream and `unmerged_changes` compares against all remotes; a squash-merged cross-fork PR is therefore kept as unmerged, and `--force` collects it.

## §8 - A topic inherits gh's default-repo resolution

gh stores its base-repo choice in git config (`remote.<name>.gh-resolved`), which a clone does not carry; without it gh inside a topic with two remotes refuses to pick a base repo. `clone_topic` copies the parent's resolutions verbatim, so a topic works wherever the parent works. A parent without a resolution passes nothing on — gh's interactive setup is the parent's business, and the script never invents a choice.


# Concepts

## Cloning a parent

`require_cloneable_parent` refuses a parent that is shallow, partial (promisor), uses alternates, or is sha256 — a local clone inherits the parent's shape, and those shapes break `git clone`. Before cloning, `git fetch --prune origin` refreshes objects and drops deleted refs, because stale remote-tracking refs break the clone. The clone copies the parent's other remotes and points `origin` at the parent's origin URL, since `gh` resolves the repo from remotes.

## Checking out a topic branch

The branch's presence on origin is proven before the clone, so a checkout failure means the remote moved under us. `checkout -B` is used because `-b` refuses a head branch named like the clone's initial branch — a PR whose head is `main`.

## The PR list

`load_prs` caps `gh pr list` at `--limit 1000`; beyond the cap, `ls` shows a dash and `gc` keeps the topic forever.
