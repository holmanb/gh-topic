#!/usr/bin/env bash
# Build the gh-topic test fixtures into a scratch dir: a bare "fork"
# repo with the branches the PR fixtures reference, and prs.txt.
# Idempotent: wipes and rebuilds. Used by run-tests.sh.
set -u
FIXTURES=${1:?usage: mk-fixtures.sh <dir>}
rm -rf "$FIXTURES"
mkdir -p "$FIXTURES"

git init -q --bare -b main "$FIXTURES/fork.git"
git -C "$FIXTURES/fork.git" config user.email t@t
git -C "$FIXTURES/fork.git" config user.name t

# the base repo the PRs target: it, not the parent's origin (the
# fork), serves the pull refs
git init -q --bare -b main "$FIXTURES/base.git"
git -C "$FIXTURES/base.git" config user.email t@t
git -C "$FIXTURES/base.git" config user.name t

# a foreign repo (tako-2) sharing the topic-root namespace: its
# topic dir tako-2-feature collides with tako's branch 2-feature.
# The branch is never checked out — the dir name is the collision
git init -q --bare -b main "$FIXTURES/other.git"
git -C "$FIXTURES/other.git" config user.email t@t
git -C "$FIXTURES/other.git" config user.name t

# a work repo to build the branches in, then push them all
W=$FIXTURES/work
git init -q -b main "$W"
git -C "$W" config user.email t@t
git -C "$W" config user.name t
touch "$W/f" && git -C "$W" add f && git -C "$W" commit -qm init

# branches the PR fixtures reference; every branch is created in the
# graph, but 239's head was deleted on origin — GitHub's post-merge
# default — so the push list omits it: ls-remote must not see it
for b in my-topic other fresh holmanb/syschanger-digest-glob keep-main-alive main-with-pr deleted-head holmanb/merged-fork; do
    git -C "$W" branch "$b" main
done
git -C "$W" push -q "$FIXTURES/fork.git" main my-topic other fresh \
    holmanb/syschanger-digest-glob keep-main-alive main-with-pr \
    holmanb/merged-fork
git -C "$W" push -q "$FIXTURES/other.git" main

# GitHub serves every PR head as refs/pull/<N>/head on the BASE repo,
# a different repo from the parent's origin (the fork). The fork PRs
# whose branches origin has (237, 241) get pull refs at the same sha —
# the branch is the head; the cross-fork PRs (238 open, 242 merged)
# get their own commits, pushed only as pull refs — the branch lives
# on another fork, so origin must not see it. 243 has no head ref at
# all.
git -C "$W" push -q "$FIXTURES/base.git" main
git -C "$W" push -q "$FIXTURES/base.git" \
    holmanb/syschanger-digest-glob:refs/pull/237/head \
    holmanb/merged-fork:refs/pull/241/head
for b in gone-fork-branch gone-merged-fork; do
    git -C "$W" checkout -q -b "$b" main
    echo "$b" > "$W/$b"
    git -C "$W" add "$b"
    git -C "$W" commit -qm "$b"
done
git -C "$W" push -q "$FIXTURES/base.git" \
    gone-fork-branch:refs/pull/238/head \
    gone-merged-fork:refs/pull/242/head
rm -rf "$W"

# PR fixtures: num branch state [fork]
# 234/235 merged/closed base PRs; 236 open; 237/241 fork PRs whose
# heads are their origin branches; 238/242 cross-fork PRs whose heads
# live only as pull refs (242 merged — the squash-merge shape, whose
# commits reach no remote); 239 merged (head deleted from origin, per
# the push list above); 240 a PR head named "main"; 243 a cross-fork
# PR with no head ref at all; 244 merged, on the branch whose dir
# name collides with the foreign repo's topic (the ownership fixture).
cat > "$FIXTURES/prs.txt" << 'EOF'
234 my-topic MERGED
235 other CLOSED
236 fresh OPEN
237 holmanb/syschanger-digest-glob OPEN fork
238 gone-fork-branch OPEN fork
239 deleted-head MERGED
240 main OPEN
241 holmanb/merged-fork MERGED fork
242 gone-merged-fork MERGED fork
243 vanished-fork-branch OPEN fork
244 2-feature MERGED
EOF
