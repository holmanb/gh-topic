#!/usr/bin/env bash
# Test harness helpers for the gh-topic suite. Sourced by run-tests.sh.
# Runs commands in the CURRENT shell so counters propagate.
# topic() captures stdout, stderr, and rc of a gh-topic invocation into
# TOPIC_OUT / TOPIC_ERR / TOPIC_RC, emitted from the parent clone.

GT=${GH_TOPIC_SCRIPT:?}
TESTS_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
T_ROOT=${GH_TOPIC_TEST_ROOT:-/tmp/gh-topic-tests/t-root}
T_PARENT=${GH_TOPIC_TEST_PARENT:-/tmp/gh-topic-tests/t-parent}
T_FIXTURES=${GH_TOPIC_TEST_FIXTURES:-/tmp/gh-topic-tests/fixtures}

# parent clone whose origin points at the fork (the user's topology).
# main is seeded from the fixture's own commit so the parent's HEAD is
# always on origin: a fresh commit could land in another second and
# differ from fork.git's main, making every new-topic's branch tip
# unreachable from any remote — unmerged_changes would then report
# the init commit as work, and rm/gc tests would flake on timing
mk_parent() {
    rm -rf "$T_PARENT" "$T_ROOT"
    mkdir -p "$T_PARENT" "$T_ROOT"
    git init -q -b main "$T_PARENT"
    git -C "$T_PARENT" config user.email t@t
    git -C "$T_PARENT" config user.name t
    git -C "$T_PARENT" remote add origin "$T_FIXTURES/fork.git"
    git -C "$T_PARENT" fetch -q origin main
    git -C "$T_PARENT" reset -q --hard FETCH_HEAD
}

# a parent whose shape a local clone cannot inherit, printed; kind:
# shallow | partial | alternates | sha256. Each carries origin → the
# fork fixture, so the script's startup resolves and the death
# lands in require_cloneable_parent, before any dir is created
mk_bad_parent() {
    local kind=$1
    local dir=$T_FIXTURES/bad-$kind
    rm -rf "$dir"
    case $kind in
        # --depth bites only through the file:// transport
        shallow) git clone -q --depth 1 "file://$T_PARENT" "$dir" ;;
        partial)
            git clone -q "$T_PARENT" "$dir" &&
                git -C "$dir" config remote.origin.promisor true
            ;;
        alternates)
            git clone -q "$T_PARENT" "$dir" &&
                mkdir -p "$dir/.git/objects/info" &&
                echo "$T_PARENT/.git/objects" > "$dir/.git/objects/info/alternates"
            ;;
        # an empty repo suffices: the format is a property of the
        # object database, and the refusal precedes any fetch
        sha256) git init -q -b main --object-format=sha256 "$dir" ;;
    esac
    if git -C "$dir" remote get-url origin > /dev/null 2>&1; then
        git -C "$dir" remote set-url origin "$T_FIXTURES/fork.git"
    else
        git -C "$dir" remote add origin "$T_FIXTURES/fork.git"
    fi
    echo "$dir"
}

env_exports() {
    export PATH="$TESTS_DIR/stub:$PATH"
    export GH_STUB_FORK=fork/tako
    export GH_STUB_FORK_URL="$T_FIXTURES/fork.git"
    export GH_STUB_BASE=canonical/tako
    export GH_STUB_BASE_URL="$T_FIXTURES/base.git"
    export GH_STUB_FOREIGN=other/tako-2
    export GH_STUB_FOREIGN_URL="$T_FIXTURES/other.git"
    export GH_STUB_PRS="$T_FIXTURES/prs.txt"
    export GH_STUB_EDITOR_LOG="$T_FIXTURES/editor.log"
    export HOME=${GH_TOPIC_TEST_HOME:-/tmp/gh-topic-tests/home}
    export GH_TOPIC_ROOT=$T_ROOT
    mkdir -p "$HOME"
}

topic() {
    local out rc
    out=$("$GT" "$@" 2> "$T_FIXTURES/last-err") && rc=0 || rc=$?
    TOPIC_OUT=$out
    TOPIC_RC=$rc
    TOPIC_ERR=$(cat "$T_FIXTURES/last-err")
}

expect_ok() { # name, args...
    local name=$1
    shift
    topic "$@"
    if [ "$TOPIC_RC" -eq 0 ]; then
        PASS=$((PASS + 1))
        echo "ok: $name"
    else
        FAIL=$((FAIL + 1))
        echo "FAIL: $name - rc=$TOPIC_RC; err: $TOPIC_ERR"
    fi
}

expect_out() { # name, substring, args...
    local name=$1 want=$2
    shift 2
    topic "$@"
    case $TOPIC_OUT in
        *"$want"*)
            PASS=$((PASS + 1))
            echo "ok: $name"
            ;;
        *)
            FAIL=$((FAIL + 1))
            echo "FAIL: $name - rc=$TOPIC_RC, out=$TOPIC_OUT, err=$TOPIC_ERR"
            ;;
    esac
}

expect_fail() { # name, substring-in-stderr, args...
    local name=$1 want=$2
    shift 2
    topic "$@"
    if [ "$TOPIC_RC" -eq 0 ]; then
        FAIL=$((FAIL + 1))
        echo "FAIL: $name - unexpectedly succeeded: $TOPIC_OUT"
        return
    fi
    case $TOPIC_ERR in
        *"$want"*)
            PASS=$((PASS + 1))
            echo "ok: $name"
            ;;
        *)
            FAIL=$((FAIL + 1))
            echo "FAIL: $name - rc=$TOPIC_RC, wanted '$want', got: $TOPIC_ERR"
            ;;
    esac
}
