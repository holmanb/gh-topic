#!/usr/bin/env bash
# gh-topic regression suite. Builds fixtures into a scratch dir, then
# covers: new, goto (PR + branch), the fork-PR-by-number fix, gc, rm,
# ls, and cross-fork PRs whose heads live only as pull refs.
set -u
PASS=0
FAIL=0
GH_TOPIC_SCRIPT=${GH_TOPIC_SCRIPT:-$(cd "$(dirname "$0")/../" && pwd)/gh-topic}
export GH_TOPIC_SCRIPT
source "$(dirname "$0")/expect_lib.sh"
bash "$(dirname "$0")/mk-fixtures.sh" "$T_FIXTURES"
env_exports
mk_parent

# --- new ---
cd "$T_PARENT" || exit 1
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
expect_out "new: prints a topic dir" "t-root" new t-new
if [ -d "$T_ROOT/gh-topic/tako-t-new" ]; then
    PASS=$((PASS + 1))
    echo "ok: new: topic dir created"
else
    FAIL=$((FAIL + 1))
    echo "FAIL: new: topic dir missing"
fi

# new does not push: no upstream
if git -C "$T_ROOT/gh-topic/tako-t-new" rev-parse --abbrev-ref "@{u}" > /dev/null 2>&1; then
    FAIL=$((FAIL + 1))
    echo "FAIL: new: topic branch unexpectedly has an upstream"
else
    PASS=$((PASS + 1))
    echo "ok: new: topic branch has no upstream"
fi

# --- gh setup: topics inherit gh's default-repo resolution ---
# gh stores its base-repo choice in git config (remote.<name>.gh-resolved),
# which a clone does not carry; without it gh inside a topic with two
# remotes refuses to pick a base repo. The parent gets the upstream remote
# and the resolution, then both new and goto topics must carry both.
git -C "$T_PARENT" remote add upstream "$T_FIXTURES/base.git"
git -C "$T_PARENT" config --add remote.upstream.gh-resolved base
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
expect_ok "gh setup: new copies the parent's gh resolution" new resolved-topic
if [ "$(git -C "$T_ROOT/gh-topic/tako-resolved-topic" config --get remote.upstream.gh-resolved)" = base ] &&
    [ "$(git -C "$T_ROOT/gh-topic/tako-resolved-topic" remote get-url upstream)" = "$T_FIXTURES/base.git" ]; then
    PASS=$((PASS + 1))
    echo "ok: gh setup: new topic carries resolution and upstream"
else
    FAIL=$((FAIL + 1))
    echo "FAIL: gh setup: new topic missing resolution or upstream"
fi
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
expect_ok "gh setup: goto copies the parent's gh resolution" goto fresh
if [ "$(git -C "$T_ROOT/gh-topic/tako-fresh" config --get remote.upstream.gh-resolved)" = base ]; then
    PASS=$((PASS + 1))
    echo "ok: gh setup: goto topic carries the resolution"
else
    FAIL=$((FAIL + 1))
    echo "FAIL: gh setup: goto topic missing the resolution"
fi
# a parent without a resolution passes nothing on: gh's own setup is
# the parent's business, not the topic's
git -C "$T_PARENT" config --unset remote.upstream.gh-resolved
git -C "$T_PARENT" remote remove upstream
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
expect_ok "gh setup: parent without resolution still clones" new plain-topic
if git -C "$T_ROOT/gh-topic/tako-plain-topic" config --get remote.upstream.gh-resolved > /dev/null 2>&1; then
    FAIL=$((FAIL + 1))
    echo "FAIL: gh setup: topic invented a resolution"
else
    PASS=$((PASS + 1))
    echo "ok: gh setup: no resolution invented"
fi

# --- goto: PR-number argument ---
# 237 is a fork PR; its branch IS pushed to the parent's origin (fork).
# Before the fix this died with "no PR for branch"; now it must succeed.
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
expect_ok "goto: fork PR by number creates the topic" goto 237
if [ -d "$T_ROOT/gh-topic/tako-holmanb%2Fsyschanger-digest-glob" ] &&
    [ "$(git -C "$T_ROOT/gh-topic/tako-holmanb%2Fsyschanger-digest-glob" rev-parse --abbrev-ref HEAD)" = "holmanb/syschanger-digest-glob" ]; then
    PASS=$((PASS + 1))
    echo "ok: goto: fork topic checked out (percent-encoded dir)"
else
    FAIL=$((FAIL + 1))
    echo "FAIL: goto: fork topic dir/checkout wrong"
fi

# 238 is a cross-fork PR: the head branch lives on another fork, and
# the base repo — a different repo from the parent's origin — serves
# the head as refs/pull/238/head. goto must fetch it from there, with
# no fork remote, and check out the branch with no upstream (the pull
# ref is not a branch)
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
expect_ok "goto: cross-fork PR by number creates the topic" goto 238
if [ "$(git -C "$T_ROOT/gh-topic/tako-gone-fork-branch" rev-parse --abbrev-ref HEAD)" = gone-fork-branch ] &&
    [ -f "$T_ROOT/gh-topic/tako-gone-fork-branch/gone-fork-branch" ]; then
    PASS=$((PASS + 1))
    echo "ok: goto: cross-fork topic checked out at the PR head"
else
    FAIL=$((FAIL + 1))
    echo "FAIL: goto: cross-fork checkout wrong"
fi
if git -C "$T_ROOT/gh-topic/tako-gone-fork-branch" rev-parse --abbrev-ref "@{u}" > /dev/null 2>&1; then
    FAIL=$((FAIL + 1))
    echo "FAIL: goto: cross-fork topic has an upstream"
else
    PASS=$((PASS + 1))
    echo "ok: goto: cross-fork topic has no upstream"
fi
expect_ok "goto: second visit to a cross-fork topic stays quiet" goto 238

# 243 is a cross-fork PR with no head ref on the base repo at all:
# the diagnosis must come before any clone is made
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
expect_fail "goto: cross-fork PR without a head ref dies" \
    "no head ref for PR 243" \
    goto 243
if [ -n "$(compgen -G "$T_ROOT/gh-topic/tako-*")" ]; then
    FAIL=$((FAIL + 1))
    echo "FAIL: headless cross-fork PR left a dir"
else
    PASS=$((PASS + 1))
    echo "ok: headless cross-fork PR leaves no dir"
fi

# 239: a merged base-repo PR whose head branch was deleted from origin
# (GitHub's post-merge default). Both by branch and by number, the
# deleted head must be the reported cause, before any clone is made.
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
expect_fail "goto: merged PR's deleted head, by branch, dies" \
    "no branch deleted-head on origin (merged" \
    goto deleted-head
expect_fail "goto: merged PR's deleted head, by number, dies" \
    "no branch deleted-head on origin (merged" \
    goto 239
[ -e "$T_ROOT"/gh-topic/tako-deleted-head ] && {
    FAIL=$((FAIL + 1))
    echo "FAIL: deleted head left a dir"
} ||
    {
        PASS=$((PASS + 1))
        echo "ok: deleted head leaves no dir"
    }

# 240: a PR head named "main" — the clone's initial branch — must check
# out (-b refuses the colliding name; -B reset-and-track survives it)
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
expect_ok "goto: PR head named main checks out anyway" goto 240
if [ "$(git -C "$T_ROOT/gh-topic/tako-main" rev-parse --abbrev-ref HEAD)" = main ] &&
    [ "$(git -C "$T_ROOT/gh-topic/tako-main" rev-parse --abbrev-ref "@{u}" 2> /dev/null)" = origin/main ]; then
    PASS=$((PASS + 1))
    echo "ok: collision head on branch, tracking origin/main"
else
    FAIL=$((FAIL + 1))
    echo "FAIL: collision head not checked out correctly"
fi

# --- validation: bad branch names must die before creating anything ---
# a branch argument passes through branch_for_pr; require_branch
# must die there, leaving no half-baked topic dir behind
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
expect_fail "goto: empty branch name dies" \
    "is not a valid branch name" \
    goto ""
[ -e "$T_ROOT/gh-topic/tako-" ] && {
    FAIL=$((FAIL + 1))
    echo "FAIL: empty name left a dir"
} ||
    {
        PASS=$((PASS + 1))
        echo "ok: empty name leaves no dir"
    }

# leading dash: only --open is eaten as a flag, so -b reaches
# require_branch (git would run it as an option everywhere)
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
expect_fail "goto: leading-dash name dies" \
    "is not a valid branch name" \
    goto -b
if [ -n "$(compgen -G "$T_ROOT/gh-topic/tako-*")" ]; then
    FAIL=$((FAIL + 1))
    echo "FAIL: dash name left a dir"
else
    PASS=$((PASS + 1))
    echo "ok: dash name leaves no dir"
fi

# git-level ref rule: 'a..b' is a valid filename but a bad ref
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
expect_fail "goto: git-invalid name a..b dies" \
    "is not a valid branch name" \
    goto "a..b"

# new: all the same rules apply before the clone
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
expect_fail "new: empty name dies" "is not a valid branch name" new ""
[ -e "$T_ROOT/gh-topic/tako-" ] && {
    FAIL=$((FAIL + 1))
    echo "FAIL: new empty left a dir"
} ||
    {
        PASS=$((PASS + 1))
        echo "ok: new empty name leaves no dir"
    }

# --open is a flag now: a bare --open is a missing name, not a bad one
expect_fail "new: bare --open dies with usage" "usage:" new --open

# a leading-dash name is still rejected: -b is no flag, so it reaches
# require_branch
expect_fail "new: leading-dash name dies" "is not a valid branch name" new -b

# the pre-fix dup: new main must not orphan a cloned dir when the
# fresh clone already has the default branch
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
expect_fail "new: parent's default branch name dies" \
    "cannot check out main" new main
[ -e "$T_ROOT/gh-topic/tako-main" ] && {
    FAIL=$((FAIL + 1))
    echo "FAIL: new main left an orphan dir"
} ||
    {
        PASS=$((PASS + 1))
        echo "ok: failed new leaves no orphan clone"
    }

# an existing topic dir is refused, not silently reused
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
expect_ok "new: creates the topic" new exists-check
expect_fail "new: existing topic dir dies" "already exists" new exists-check

# a parent whose shape a local clone cannot inherit is refused by
# name, before any dir is created: shallow, partial, alternates, sha256
for kind in shallow partial alternates sha256; do
    rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
    p=$(mk_bad_parent "$kind")
    cd "$p" || exit 1
    expect_fail "new: $kind parent dies" \
        "cannot clone locally: parent is $kind" new x
    cd "$T_PARENT" || exit 1
done

# new --open launches the editor on the fresh topic: the stub records
# its arguments, so the launch itself is asserted, not just the rc
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
rm -f "$GH_STUB_EDITOR_LOG"
expect_ok "new: --open after the name succeeds" new open-me --open
if [ "$(git -C "$T_ROOT/gh-topic/tako-open-me" rev-parse --abbrev-ref HEAD)" = open-me ] &&
    grep -q "$T_ROOT/gh-topic/tako-open-me" "$GH_STUB_EDITOR_LOG"; then
    PASS=$((PASS + 1))
    echo "ok: new --open: editor launched on the topic dir"
else
    FAIL=$((FAIL + 1))
    echo "FAIL: new --open: dir, checkout, or editor launch wrong"
fi

# flags may come in any order, as in goto
rm -f "$GH_STUB_EDITOR_LOG"
expect_ok "new: --open before the name succeeds" new --open open-me-2
if [ -d "$T_ROOT/gh-topic/tako-open-me-2" ] &&
    grep -q "$T_ROOT/gh-topic/tako-open-me-2" "$GH_STUB_EDITOR_LOG"; then
    PASS=$((PASS + 1))
    echo "ok: new --open: flag order does not matter"
else
    FAIL=$((FAIL + 1))
    echo "FAIL: new --open before the name: dir or editor launch wrong"
fi

# valid names still work: dashless, slashed, unicode; the topic dir
# is the percent-encoded branch and the branch is really checked out
for b in "fresh" "feat/x" "ümlaut"; do
    rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
    expect_ok "new: valid name $b creates a topic" new "$b"
    # dirname: branch with %25 and %2F encoding, e.g. feat/x → feat%2Fx
    d=$T_ROOT/gh-topic/tako-$(printf '%s' "$b" | sed 's/%/%25/g; s;/;%2F;g')
    # new does not push: no upstream (rule from the earlier new tests)
    if git -C "$d" rev-parse --abbrev-ref "@{u}" > /dev/null 2>&1; then
        FAIL=$((FAIL + 1))
        echo "FAIL: new $b: branch has an upstream"
    elif [ "$(git -C "$d" rev-parse --abbrev-ref HEAD)" != "$b" ]; then
        FAIL=$((FAIL + 1))
        echo "FAIL: new $b: branch not checked out"
    else
        PASS=$((PASS + 1))
        echo "ok: new $b: on branch, no upstream"
    fi
done

# 999: PR number that does not exist at all. Real gh prints its own
# error (the stub exits silently); gh-topic must fail, not create anything.
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
expect_fail "goto: unknown PR number dies" "no PR 999" goto 999
if [ -n "$(compgen -G "$T_ROOT/gh-topic/tako-*")" ]; then
    FAIL=$((FAIL + 1))
    echo "FAIL: unknown PR left a dir"
else
    PASS=$((PASS + 1))
    echo "ok: unknown PR number leaves no dir"
fi

# --- goto: branch arguments ---
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
expect_ok "goto: branch with a PR creates topic" goto fresh
expect_fail "goto: branch without a PR dies" "no PR for branch" goto no-such

# --- goto: an existing dir must be the topic, not a zombie ---
# a hand-made dir is not a topic at all
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT/gh-topic/tako-fresh"
expect_fail "goto: hand-made dir dies" \
    "is not checked out on fresh" \
    goto fresh
# an interrupted goto leaves a clone on its initial branch
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
git clone -q "$T_PARENT" "$T_ROOT/gh-topic/tako-fresh"
expect_fail "goto: interrupted clone dies" \
    "is not checked out on fresh" \
    goto fresh
# a real topic passes the check: create, then revisit
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
expect_ok "goto: second visit to an existing topic stays quiet" goto fresh
expect_ok "goto: third visit still fine" goto fresh

# --- gc ---
# build topics with a merged branch (my-topic), a closed one (other),
# an open one (fresh): only merged/closed should be removable
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
topic goto my-topic > /dev/null
topic goto other > /dev/null
topic goto fresh > /dev/null
expect_out "gc: dry-run lists merged and closed topics" "my-topic" gc --dry-run
expect_out "gc: dry-run lists both removable topics" "other" gc --dry-run
case $TOPIC_OUT in
    *fresh*)
        FAIL=$((FAIL + 1))
        echo "FAIL: gc wants to remove open topic"
        ;;
    *)
        PASS=$((PASS + 1))
        echo "ok: gc keeps open topics"
        ;;
esac

# gc also collects fork-PR topics: a merged fork PR's topic is
# removed, not silently leaked (241 is a merged fork PR)
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
topic goto 241 > /dev/null
expect_out "gc: dry-run lists fork-PR topic" "holmanb%2Fmerged-fork" gc --dry-run

# a merged cross-fork PR (242) whose commits reached no remote — the
# squash-merge shape — is kept as unmerged; --force collects it
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
topic goto 242 > /dev/null
expect_fail "gc: merged cross-fork topic kept as unmerged" \
    "unmerged changes" gc --dry-run
expect_out "gc: --force collects the merged cross-fork topic" \
    "gone-merged-fork" gc --force

# --- gc: ownership — only this repo's topics are collected ---
# a hand-made dir named after a merged PR's branch is not a topic:
# kept with a nonzero exit, its data intact, and no git noise about it
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT/gh-topic/tako-my-topic"
echo precious > "$T_ROOT/gh-topic/tako-my-topic/data"
expect_fail "gc: hand-made dir is kept" "not a topic" gc --dry-run
case $TOPIC_ERR in
    *fatal*)
        FAIL=$((FAIL + 1))
        echo "FAIL: gc: hand-made dir leaked git noise"
        ;;
    *)
        PASS=$((PASS + 1))
        echo "ok: gc: hand-made dir produces no git noise"
        ;;
esac
expect_fail "gc: --force keeps a hand-made dir" "not a topic" gc --force
if [ -f "$T_ROOT/gh-topic/tako-my-topic/data" ]; then
    PASS=$((PASS + 1))
    echo "ok: gc: hand-made dir's data survives --force"
else
    FAIL=$((FAIL + 1))
    echo "FAIL: gc: --force deleted a hand-made dir"
fi

# a foreign repo's topic (tako-2) collides with this repo's branch
# 2-feature (PR 244, merged): kept even with --force — gc never
# crosses repos, force or not
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
git clone -q "$T_FIXTURES/other.git" "$T_ROOT/gh-topic/tako-2-feature"
expect_fail "gc: foreign topic is kept" "belongs to tako-2" gc --dry-run
expect_fail "gc: --force keeps a foreign topic" "belongs to tako-2" gc --force
if [ -d "$T_ROOT/gh-topic/tako-2-feature" ]; then
    PASS=$((PASS + 1))
    echo "ok: gc: foreign topic survives --force"
else
    FAIL=$((FAIL + 1))
    echo "FAIL: gc: --force removed a foreign topic"
fi

# unknown flags are a usage error, as in every other subcommand
expect_fail "gc: unknown flag dies with usage" "usage:" gc --bogus

# a read-only topic root makes the clone fail inside clone_topic
RO=$T_FIXTURES/ro-root
rm -rf "$RO" && mkdir -p "$RO"
chmod 555 "$RO"
GH_TOPIC_ROOT=$RO expect_fail "new: clone failure dies" "cannot clone" new fail-clone
if [ -n "$(compgen -G "$RO/gh-topic/tako-*")" ]; then
    FAIL=$((FAIL + 1))
    echo "FAIL: failed clone left a dir"
else
    PASS=$((PASS + 1))
    echo "ok: failed clone leaves no dir"
fi
chmod 755 "$RO"

# --- rm ---
# removing one topic by branch: the dir goes, its neighbors stay
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
topic goto fresh > /dev/null
topic goto my-topic > /dev/null
expect_out "rm: removes the topic by branch" "removed" rm fresh
if [ ! -e "$T_ROOT/gh-topic/tako-fresh" ] && [ -d "$T_ROOT/gh-topic/tako-my-topic" ]; then
    PASS=$((PASS + 1))
    echo "ok: rm: only the named topic is gone"
else
    FAIL=$((FAIL + 1))
    echo "FAIL: rm: wrong set of dirs removed"
fi

# by PR number: the same topic, addressed the other way
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
topic goto fresh > /dev/null
expect_out "rm: removes the topic by PR number" "removed" rm 236
[ ! -e "$T_ROOT/gh-topic/tako-fresh" ] && {
    PASS=$((PASS + 1))
    echo "ok: rm: PR-numbered topic gone"
} ||
    {
        FAIL=$((FAIL + 1))
        echo "FAIL: rm: PR-numbered topic still there"
    }

# a new topic has no PR; rm must not require one
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
topic new crashed-topic > /dev/null
expect_ok "rm: removes a PR-less topic" rm crashed-topic
[ ! -e "$T_ROOT/gh-topic/tako-crashed-topic" ] && {
    PASS=$((PASS + 1))
    echo "ok: rm: PR-less topic gone"
} ||
    {
        FAIL=$((FAIL + 1))
        echo "FAIL: rm: PR-less topic still there"
    }

# a fork PR by number: the percent-encoded dir is derived from the
# branch, so the encoding path is exercised end to end
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
topic goto 237 > /dev/null
expect_ok "rm: removes a fork-PR topic by number" rm 237
[ ! -e "$T_ROOT/gh-topic/tako-holmanb%2Fsyschanger-digest-glob" ] && {
    PASS=$((PASS + 1))
    echo "ok: rm: fork topic gone"
} ||
    {
        FAIL=$((FAIL + 1))
        echo "FAIL: rm: fork topic still there"
    }

# a fork branch by name: same dir, addressed without gh at all
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
topic goto 241 > /dev/null
expect_ok "rm: removes a fork-branch topic by name" rm holmanb/merged-fork
[ ! -e "$T_ROOT/gh-topic/tako-holmanb%2Fmerged-fork" ] && {
    PASS=$((PASS + 1))
    echo "ok: rm: slashed branch topic gone"
} ||
    {
        FAIL=$((FAIL + 1))
        echo "FAIL: rm: slashed branch topic still there"
    }

# unknown names die before touching anything
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
expect_fail "rm: unknown topic dies" "no topic for" rm no-such
expect_fail "rm: unknown PR dies" "no PR 999" rm 999
expect_fail "rm: invalid branch name dies" "is not a valid branch name" rm "a..b"

# arg count: one topic per invocation
expect_fail "rm: no argument dies with usage" "usage:" rm
expect_fail "rm: two arguments die with usage" "usage:" rm fresh my-topic

# unmerged changes: the guard gc uses, applied to the named topic
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
topic goto fresh > /dev/null
git -C "$T_ROOT/gh-topic/tako-fresh" -c user.email=t@t -c user.name=t \
    commit -qm wip --allow-empty
expect_fail "rm: unmerged changes are refused" "unmerged changes" rm fresh
[ -d "$T_ROOT/gh-topic/tako-fresh" ] && {
    PASS=$((PASS + 1))
    echo "ok: rm: refused topic survives"
} ||
    {
        FAIL=$((FAIL + 1))
        echo "FAIL: rm: refused topic was removed anyway"
    }

# --force overrides, in either position
expect_ok "rm: --force removes despite unmerged changes" rm fresh --force
[ ! -e "$T_ROOT/gh-topic/tako-fresh" ] && {
    PASS=$((PASS + 1))
    echo "ok: rm: --force removed the topic"
} ||
    {
        FAIL=$((FAIL + 1))
        echo "FAIL: rm: --force left the topic"
    }
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
topic goto fresh > /dev/null
git -C "$T_ROOT/gh-topic/tako-fresh" -c user.email=t@t -c user.name=t \
    commit -qm wip --allow-empty
expect_ok "rm: --force before the name works" rm --force fresh
[ ! -e "$T_ROOT/gh-topic/tako-fresh" ] && {
    PASS=$((PASS + 1))
    echo "ok: rm: flag order does not matter"
} ||
    {
        FAIL=$((FAIL + 1))
        echo "FAIL: rm: --force before the name left the topic"
    }

# a foreign repo's topic is refused without --force: the namespace
# is shared, and only the flag overrides the explicit intent
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
git clone -q "$T_FIXTURES/other.git" "$T_ROOT/gh-topic/tako-2-feature"
expect_fail "rm: foreign topic is refused" \
    "not a topic of this repo" rm 2-feature
expect_ok "rm: --force removes a foreign topic" rm 2-feature --force
if [ ! -e "$T_ROOT/gh-topic/tako-2-feature" ]; then
    PASS=$((PASS + 1))
    echo "ok: rm: --force removed the foreign topic"
else
    FAIL=$((FAIL + 1))
    echo "FAIL: rm: --force left the foreign topic"
fi

# a cross-fork topic has no upstream — the pull ref is not a branch —
# so unmerged_changes compares against all remotes, and the PR head
# is on none of them; rm refuses without --force
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
topic goto 238 > /dev/null
expect_fail "rm: cross-fork PR head counts as unmerged" \
    "unmerged changes" rm 238
expect_ok "rm: --force removes a cross-fork topic" rm 238 --force
[ ! -e "$T_ROOT/gh-topic/tako-gone-fork-branch" ] && {
    PASS=$((PASS + 1))
    echo "ok: rm: --force removed the cross-fork topic"
} ||
    {
        FAIL=$((FAIL + 1))
        echo "FAIL: rm: --force left the cross-fork topic"
    }

# a hand-made dir is not a topic: rm must refuse, not delete user data
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT/gh-topic/tako-fresh"
echo precious > "$T_ROOT/gh-topic/tako-fresh/user-data"
expect_fail "rm: hand-made dir is refused" "is not a topic" rm fresh
[ -f "$T_ROOT/gh-topic/tako-fresh/user-data" ] && {
    PASS=$((PASS + 1))
    echo "ok: rm: hand-made dir survives"
} ||
    {
        FAIL=$((FAIL + 1))
        echo "FAIL: rm: hand-made dir was deleted"
    }

# an interrupted goto leaves a clone on its initial branch; rm is
# the recovery goto's error points at, so it must succeed
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
git clone -q "$T_PARENT" "$T_ROOT/gh-topic/tako-fresh"
expect_ok "rm: interrupted-goto clone is removable" rm fresh
[ ! -e "$T_ROOT/gh-topic/tako-fresh" ] && {
    PASS=$((PASS + 1))
    echo "ok: rm: interrupted clone gone"
} ||
    {
        FAIL=$((FAIL + 1))
        echo "FAIL: rm: interrupted clone still there"
    }

# the parent is never touched: rm removes a clone, not a worktree
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
topic goto fresh > /dev/null
topic rm fresh > /dev/null
if [ "$(git -C "$T_PARENT" rev-parse --abbrev-ref HEAD)" = main ] &&
    ! git -C "$T_PARENT" show-ref --verify --quiet refs/heads/fresh; then
    PASS=$((PASS + 1))
    echo "ok: rm: parent untouched"
else
    FAIL=$((FAIL + 1))
    echo "FAIL: rm: parent was modified"
fi

# --- ls ---
# empty root: no topics, no output, success
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
topic ls
if [ -z "$TOPIC_OUT" ] && [ "$TOPIC_RC" -eq 0 ]; then
    PASS=$((PASS + 1))
    echo "ok: ls: empty root prints nothing"
else
    FAIL=$((FAIL + 1))
    echo "FAIL: ls: empty root produced output or failed"
fi

# a new topic (no PR, no push) is listed with a dash for the PR —
# the crash-recovery scenario this command exists for. Padding is
# deterministic, so the exact line is asserted
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
topic new crashed-topic > /dev/null
topic ls
want="-  crashed-topic  $T_ROOT/gh-topic/tako-crashed-topic"
if [ "$TOPIC_OUT" = "$want" ]; then
    PASS=$((PASS + 1))
    echo "ok: ls: new topic shows dash PR, branch, dir"
else
    FAIL=$((FAIL + 1))
    echo "FAIL: ls: new topic line wrong: out=$TOPIC_OUT"
fi

# a base-repo PR topic shows the PR number
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
topic goto fresh > /dev/null
topic ls
want="236  fresh  $T_ROOT/gh-topic/tako-fresh"
if [ "$TOPIC_OUT" = "$want" ]; then
    PASS=$((PASS + 1))
    echo "ok: ls: base-PR topic shows PR number"
else
    FAIL=$((FAIL + 1))
    echo "FAIL: ls: base-PR topic line wrong: out=$TOPIC_OUT"
fi

# a fork-PR topic is found by gh pr list (headRefName matches the
# bare branch), so the PR number is shown — not a dash
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
topic goto 237 > /dev/null
topic ls
want="237  holmanb/syschanger-digest-glob  $T_ROOT/gh-topic/tako-holmanb%2Fsyschanger-digest-glob"
if [ "$TOPIC_OUT" = "$want" ]; then
    PASS=$((PASS + 1))
    echo "ok: ls: fork-PR topic shows PR number"
else
    FAIL=$((FAIL + 1))
    echo "FAIL: ls: fork-PR topic line wrong: out=$TOPIC_OUT"
fi

# multiple topics: one line each, columns padded to the widest cell
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
topic new no-pr > /dev/null
topic goto fresh > /dev/null
topic goto my-topic > /dev/null
topic ls
want="236  fresh     $T_ROOT/gh-topic/tako-fresh
234  my-topic  $T_ROOT/gh-topic/tako-my-topic
-    no-pr     $T_ROOT/gh-topic/tako-no-pr"
if [ "$TOPIC_OUT" = "$want" ]; then
    PASS=$((PASS + 1))
    echo "ok: ls: one line per topic, columns aligned"
else
    FAIL=$((FAIL + 1))
    echo "FAIL: ls: aligned lines wrong: out=$TOPIC_OUT; want=$want"
fi

# a hand-made dir is not a topic and is not listed; a foreign clone
# shares the namespace and is listed — a listing is not a removal
rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
topic goto fresh > /dev/null
mkdir -p "$T_ROOT/gh-topic/tako-handmade"
git clone -q "$T_FIXTURES/other.git" "$T_ROOT/gh-topic/tako-2-feature"
topic ls
want="244  2-feature  $T_ROOT/gh-topic/tako-2-feature
236  fresh      $T_ROOT/gh-topic/tako-fresh"
if [ "$TOPIC_OUT" = "$want" ]; then
    PASS=$((PASS + 1))
    echo "ok: ls: hand-made hidden, foreign clone listed"
else
    FAIL=$((FAIL + 1))
    echo "FAIL: ls: ownership filtering wrong: out=$TOPIC_OUT; want=$want"
fi

# extra arguments are a usage error, as in every other subcommand
expect_fail "ls: extra argument dies with usage" "usage:" ls extra

# --- fish wrapper, extracted from README (source of truth) ---
# a failing goto must not cd; a succeeding one must cd.
if command -v fish > /dev/null; then
    sed -n '/^```fish$/,/^```$/p' "$TESTS_DIR/../README.md" |
        sed '1d;$d' > "$T_FIXTURES/gh-from-readme.fish"
    # on failure the and-chain skips the cd, so pwd (via ;) shows the
    # shell is still in the parent
    out=$(fish -c "source $T_FIXTURES/gh-from-readme.fish
        cd $T_PARENT
        and gh topic goto no-such
        pwd" < /dev/null 2>&1 | tail -1)
    case $out in
        "$T_PARENT" | "$T_PARENT"*)
            PASS=$((PASS + 1))
            echo "ok: fish wrapper does not cd on failure"
            ;;
        *)
            FAIL=$((FAIL + 1))
            echo "FAIL: fish wrapper cd'd on failure: $out"
            ;;
    esac
    rm -rf "$T_ROOT" && mkdir -p "$T_ROOT"
    out=$(fish -c "source $T_FIXTURES/gh-from-readme.fish
        cd $T_PARENT
        and gh topic goto 237
        and pwd" < /dev/null 2>&1 | tail -1)
    case $out in
        *$T_ROOT/gh-topic/tako-holmanb%2Fsyschanger-digest-glob*)
            PASS=$((PASS + 1))
            echo "ok: fish wrapper cds into a created topic"
            ;;
        *)
            FAIL=$((FAIL + 1))
            echo "FAIL: fish wrapper did not cd into topic: $out"
            ;;
    esac
fi

echo
echo "pass=$PASS fail=$FAIL"
[ "$FAIL" -eq 0 ]
