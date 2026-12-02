# SPDX-License-Identifier: BSD-3-Clause
# Copyright (c) 2026, Arka Mondal. All rights reserved.
# Use of this source code is governed by a BSD-style license that
# can be found in the LICENSE file.
# shellcheck shell=sh

# suite.sh - running tests/check.sh and tests/faults.sh and reading their counts

CHECK_RE='^=== \([0-9]*\) passed, \([0-9]*\) failed, \([0-9]*\) skipped ===$'
FAULTS_RE='^# \([0-9]*\) runs, \([0-9]*\) violations$'

failed_in() {
    echo "$1" | cut -d' ' -f2
}

check() {
    as_user "${4:-tester}" env TMPDIR="$2" NEWFILE="$BUILD_DIR/$3/newfile" \
        GAPCHECK="$BUILD_DIR/$3/gapcheck" sh "$SRC/tests/check.sh" >"$1" 2>&1
    counts=$(sed -n "s/$CHECK_RE/\\1 \\2 \\3/p" "$1")
    if [ -z "$counts" ]; then
        counts="0 1 0"
    fi
    if [ "$(failed_in "$counts")" -ne 0 ]; then
        : >"$OUT/failed"
    fi
    echo "$counts"
}

faults() {
    scenarios=
    if [ "${4:-}" = root ]; then
        scenarios=owner_other
    fi
    as_user "${4:-tester}" env TMPDIR="$2" NEWFILE="$BUILD_DIR/$3/newfile" \
        FAULTS_SCENARIOS="$scenarios" sh "$SRC/tests/faults.sh" >"$1" 2>&1
    bad=$(sed -n "s/$FAULTS_RE/\\2/p" "$1")
    if [ -z "$bad" ]; then
        bad=1
    fi
    if [ "$bad" -ne 0 ]; then
        : >"$OUT/failed"
    fi
    echo "$bad"
}

runs() {
    sed -n "s/$FAULTS_RE/\\1/p" "$1"
}

cell() {
    read -r passed failed skipped <<EOF
$1
EOF
    if [ "$skipped" -eq 0 ]; then
        printf '%s/%s' "$passed" "$((passed + failed))"
    else
        printf '%s/%s+%s' "$passed" "$((passed + failed))" "$skipped"
    fi
}

probe() {
    if ! p=$(as_tester mktemp -d "$1/probe.XXXXXX"); then
        echo "? ?"
        return
    fi
    as_tester sh -c "printf 'new\n' > '$p/tpl' && printf 'old\n' > '$p/bk'"

    trace=$(cd "$p" && as_tester timeout -k 5 60 strace -f -a0 \
        -e trace=openat,linkat,link,renameat2,rename \
        "$BUILD_DIR/$2/newfile" --template=tpl out 2>&1 >/dev/null)
    case $trace in
        *'/proc/self/fd/'*'"out"'*'= 0'*) create="unnamed" ;;
        *'"out", RENAME_NOREPLACE) = 0'*) create="noreplace" ;;
        *'link(".newfile.'*'"out") = 0'*) create="link" ;;
        *'"out", O_WRONLY|O_CREAT|O_EXCL|O_CLOEXEC, 0600)'*)
            create="placeholder" ;;
        *) create="?" ;;
    esac

    trace=$(cd "$p" && as_tester timeout -k 5 60 strace -f -a0 \
        -e trace=link,renameat2,rename \
        "$BUILD_DIR/$2/newfile" -f --backup=numbered --template=tpl bk \
        2>&1 >/dev/null)
    case $trace in
        *'RENAME_EXCHANGE) = 0'*) backup="exchange" ;;
        *'rename(".newfile.'*'"bk") = 0'*) backup="flush+rename" ;;
        *) backup="?" ;;
    esac

    rm -rf "$p"
    echo "$create $backup"
}

suite() {
    fs=$1
    dir=$2
    want=$3
    got=$(findmnt -n -o FSTYPE --target "$dir")
    if [ "$got" != "$want" ]; then
        fail "$fs" "$dir is on '$got', not $want"
        return
    fi
    row=$(printf '%-7s %-19s' "$fs" "$got")
    rootfail=0
    violations=0

    for b in $BUILDS; do
        say "running: $fs $b"
        counts=$(check "$OUT/$fs-$b" "$dir" "$b")
        row="$row $(printf '%-12s' "$(cell "$counts")")"
        counts=$(check "$OUT/$fs-$b-root" "$dir" "$b" root)
        rootfail=$((rootfail + $(failed_in "$counts")))
        violations=$((violations + $(faults "$OUT/$fs-$b-faults" "$dir" "$b")))
        violations=$((violations + \
            $(faults "$OUT/$fs-$b-root-faults" "$dir" "$b" root)))
    done

    probed=$(probe "$dir" "${BUILDS%% *}")
    case $probed in
        *'?'*) : >"$OUT/failed" ;;
    esac
    echo "$row $(printf '%-5s %-7s' "$rootfail" "$violations") $probed" \
        >>"$OUT/table"
}
