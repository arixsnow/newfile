# SPDX-License-Identifier: BSD-3-Clause
# Copyright (c) 2026, Arka Mondal. All rights reserved.
# Use of this source code is governed by a BSD-style license that
# can be found in the LICENSE file.
# shellcheck shell=sh

# common.sh - paths, users, logging and timeouts shared by the CI jobs

BUILD_DIR=/home/tester/build
OUT=/tmp/ci-out
SETUP_TIMEOUT=300

as_tester() {
    runuser -u tester -- "$@"
}

as_user() {
    who=$1
    shift
    if [ "$who" = root ]; then
        "$@"
    else
        as_tester "$@"
    fi
}

say() {
    echo "$1"
    echo "$1" >>"$OUT/progress"
}

fail() {
    if ! printf '%-7s %s\n' "$1" "$2" >>"$OUT/table" ||
            ! : >"$OUT/failed"; then
        echo "inside.sh: cannot record a failure in $OUT: $1 $2" >&2
        exit 1
    fi
}

setup() {
    timeout -k 5 "$SETUP_TIMEOUT" "$@"
    setup_rc=$?
    case $setup_rc in
        124|137) echo "timed out after $SETUP_TIMEOUT seconds: $*" >&2 ;;
    esac
    return "$setup_rc"
}

oneline() {
    tr -s ' \n' ' ' <"$1"
}

own() {
    chown tester:tester "$1"
    chmod 0755 "$1"
}

unmount() {
    what=$1
    shift
    if ! setup "$@" >"$OUT/unmount-$what" 2>&1; then
        fail "$what" "unmount: $(oneline "$OUT/unmount-$what")"
    fi
}

start() {
    if ! { mkdir -p "$OUT" "$BUILD_DIR" && chmod 0777 "$OUT" &&
            chown tester:tester "$BUILD_DIR" && : >"$OUT/table" &&
            rm -f "$OUT/failed" "$OUT/vm-finished"; }; then
        echo "inside.sh: cannot prepare $OUT and $BUILD_DIR" >&2
        exit 1
    fi
}

details() {
    if ! echo finished >"$OUT/writable"; then
        echo "inside.sh: $OUT stopped taking writes, results are incomplete"
        return 1
    fi
    if [ ! -e "$OUT/failed" ]; then
        return 0
    fi
    for log in "$OUT"/*; do
        if grep -q '^--- failures' "$log" 2>/dev/null; then
            echo
            echo "--- $(basename "$log")"
            sed -n '/^--- failures/,/^$/p' "$log"
        fi
        if grep -q '^not ok' "$log" 2>/dev/null; then
            echo
            echo "--- $(basename "$log")"
            sed -n '/^not ok/,/^ok/p' "$log" | grep -v '^ok'
        fi
    done
    if [ -s "$OUT/vng" ]; then
        echo
        echo "--- kernel log"
        tail -n 60 "$OUT/vng"
    fi
    return 1
}
