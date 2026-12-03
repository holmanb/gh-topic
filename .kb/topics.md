# Preface

A topic is a local clone of the parent repository on a branch named after the topic, addressed by branch or PR number. This file records the model's invariants: how topic directories are named and isolated, what `rm` and `gc` may remove, and what a failed operation must leave behind.

IMPORTANT: Read the `.kb/agents.md` file.


# Laws

## §1 - One branch, one directory

A topic lives in `$GH_TOPIC_ROOT/gh-topic/<repo>-<branch>`, the branch percent-encoded for the filesystem: `%` becomes `%25`, then `/` becomes `%2F` (`feat/x` → `<repo>-feat%2Fx`). Encoding and decoding are exact inverses, so one branch is always one directory, and directory names are stable for the life of the topic — chat history keyed to a path keeps working.

## §2 - The topic root isolates removals

Everything a topic owns is under the `gh-topic` subdirectory of the root, and `gc` removes only directories matching `<repo>-*` inside it that prove to be this repo's clones (see Ownership). The subdirectory isolates topics from unrelated content under the root, and the proof isolates them from colliding directories inside it, so removal cannot reach anything a topic does not own.

## §3 - Topics are clones, not worktrees

Each topic is an independent clone with its own remotes: `gh` resolves the repo from remotes and so works inside a topic, and fetching inside a topic updates only that topic. A worktree shares the parent's object database and cannot carry its own remotes — the worktree workflow is replaced, not wrapped.

## §4 - stdout is the topic directory

On success, `new` and `goto` print exactly the topic directory to stdout; all progress, editor output, and errors go to stderr. A child process cannot change the parent's directory, so the shell wrappers in the README `cd` to the printed path — the contract must hold for them to work.

## §5 - `new` creates a branch, not a PR

`gh topic new` creates the branch at the parent's `HEAD` and stops: no push, no upstream. The PR is created later with plain `gh`; `goto` requires one.

## §6 - A directory not on its branch is not a topic

An existing directory is accepted by `goto` only if it is checked out on the topic's branch. An interrupted `goto` leaves a clone on its initial branch, and a hand-made directory is not a topic at all; both are diagnosed, never silently reused.

## §7 - `gc` removes only what a merged or closed PR owns

A topic without a PR is never removed — a fresh `new` topic has none yet. A removal candidate is proven this repo's before deletion: a hand-made dir is kept (`not a topic`), another repo's colliding dir is kept (`belongs to <repo>`), and `--force` overrides unmerged changes but never ownership — `gc` never crosses repos. What gh cannot resolve is kept too; `gc` removes only what it can prove. A topic with unmerged changes is kept unless `--force` is given, and `--dry-run` lists without removing. `gc` exits nonzero when it kept a topic.

## §8 - `rm` removes one named topic, whatever its PR state

`rm` addresses one topic by branch or PR number and removes it regardless of PR state — the open-PR case `gc` cannot handle. A dir that positively resolves to another repo is refused without `--force` — the namespace is shared and a branch name may collide with another repo's dir; what gh cannot resolve is not proof of foreignness, and is removed. A topic with unmerged changes is refused without `--force`, the same rule as `gc`. A topic without a PR is removable: `new` creates the branch before any PR exists.

## §9 - Only a clone is a topic, to removal

`rm` refuses a directory that is not a git work tree: a hand-made directory under the topic root is not a topic, and user data must never be deleted. An interrupted `goto`'s clone is a work tree, so it is removable — `goto`'s error points at `rm` as the recovery.

## §10 - Failures leave nothing behind

Any failure after a directory is created removes it before dying: a failed clone, checkout, fetch, or remote copy never orphans a half-made topic.


# Concepts

## Garbage collection safety

`unmerged_changes` fetches first (best-effort), then reports commits missing from the upstream if one exists, or commits on any branch missing from all remotes if not, plus `git status --porcelain`. Non-empty output means the topic is kept.

## The `--open` flag

`new` and `goto` accept `--open` in any position; it launches `$GH_TOPIC_EDITOR` (default: `code`) on the topic directory. An editor failure is tolerated — the path is still printed, per §4.

## Ownership

`gc` and `rm` prove a candidate is this repo's topic before removing it: the repo name `gh` resolves inside the dir must equal the parent's. The name is the same key that names the dir, so a GitHub rename resolves consistently in parent and topic alike — gh follows the redirect — and the proof needs no stored state. A dir gh cannot resolve is not proof of foreignness (an interrupted goto's clone carries the parent's local path as origin), so `rm` removes it and `gc` keeps it. `ls` applies only the clone check: a foreign clone shares the namespace and is listed, a hand-made dir is hidden — a listing is not a removal.

## Repo keying

The directory is keyed by the repo's name alone (`gh repo view --json name`), so same-named repositories from different owners share one topic-root namespace — and the same key scopes removal; see Ownership.
