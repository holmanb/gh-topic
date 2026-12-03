# Preface

The regression suite runs `gh-topic` against fixture repositories with a stubbed `gh` and a stubbed editor. This file records the harness design: what the stubs fake and what they faithfully reproduce, how fixtures are built, and the mechanics the assertions rely on.

IMPORTANT: Read the `.kb/agents.md` file.


# Laws

## §1 - The suite tests the repository copy

The `gh` stub forwards `gh topic ...` to `$GH_TOPIC_SCRIPT`, which `run-tests.sh` points at the repository's `gh-topic` script. An installed extension is never exercised.

## §2 - The stub matches real `gh` where the script depends on it

The stub's `pr view` finds a PR by branch name only when the head branch is in the base repo — a fork's PR is invisible to the by-name lookup, exactly as in real `gh`. `repo view` without a repo argument resolves the repo from the cwd's origin URL against a URL→repo table (`GH_STUB_FORK_URL`/`GH_STUB_FORK`, `GH_STUB_FOREIGN_URL`/`GH_STUB_FOREIGN`) and fails on any other URL, as gh fails on a remote that names no GitHub repo. A fixture that does not exercise a dependency must not fake it either. The stub validates `--json` fields against the sets the script exercises and fails on anything else, so the suite cannot pass on an invented field and never fakes an unexercised one.

## §3 - The README is the source of truth for the fish wrapper

The fish test extracts the wrapper from `README.md` and runs it, so the documented wrapper cannot drift from the tested one. A wrapper change is a README change.

## §4 - Counters propagate in the current shell

`expect_lib.sh` is sourced and its helpers run in the current shell, so `PASS`/`FAIL` increments are not lost to a subshell.


# Concepts

## Fixtures

`mk-fixtures.sh` builds, idempotently, a bare `fork.git` — the parent's origin — with the branches the PR table references, a bare `base.git` serving the PR heads as `refs/pull/<N>/head` (the base repo is a different repo from origin, as in a fork workflow), a bare `other.git` — the foreign repo `tako-2`, whose clone at `tako-2-feature` collides with this repo's branch `2-feature` (PR 244) — and `prs.txt`. The table covers: merged and closed base PRs (234, 235), an open base PR (236), fork PRs whose heads are their origin branches (237, 241), cross-fork PRs whose heads live only as pull refs (238 open; 242 merged — the squash-merge shape; 243 absent entirely), a merged PR whose head was deleted from origin (239 — created in the graph but omitted from the push list, so `ls-remote` cannot see it), a PR head named `main` (240), and the ownership-collision branch (244).

`mk_bad_parent` in `expect_lib.sh` builds the four parents a local clone cannot inherit — shallow (through the `file://` transport, where `--depth` bites), partial (promisor), alternates, and sha256 — each carrying origin → the fork fixture so the script's startup resolves and the death lands in `require_cloneable_parent`.

## Stubs

The `gh` stub is driven by `GH_STUB_*` variables: `GH_STUB_FORK` (repo), `GH_STUB_FORK_URL` (clone URL), `GH_STUB_BASE` (base repo nameWithOwner), `GH_STUB_BASE_URL` (base repo clone URL), `GH_STUB_PRS` (PR table), `GH_STUB_EDITOR_LOG`. The `code` stub appends its arguments to the log, so tests assert the editor was launched on the topic directory, not merely that the command succeeded.

## Isolation

The suite overrides `GH_TOPIC_ROOT`, `HOME`, and `PATH` (stub first), and runs from the parent clone, so it never touches real user data. The parent's `origin` points at the fork fixture, mirroring the user's topology.

## The parent's history

`mk_parent` seeds `main` from the fixture's own commit (`fetch` + `reset --hard`), so the parent's `HEAD` is always on origin. A fresh init commit would land in another second than `mk-fixtures`' commit and differ from `fork.git`'s main — a `new`-topic's branch tip would then be unreachable from any remote, `unmerged_changes` would report the init commit as work, and `rm`/`gc` tests would flake on commit timing.

## ls output

`ls` space-pads columns to the widest cell with two-space gaps, so the suite asserts exact lines: a lone topic's row carries no padding, and the multi-topic case pins the cross-row width computation.
