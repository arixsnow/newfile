#!/bin/sh
# SPDX-License-Identifier: BSD-3-Clause
# Copyright (c) 2026, Arka Mondal. All rights reserved.
# Use of this source code is governed by a BSD-style license that
# can be found in the LICENSE file.

# run_bench.sh - benchmarks, run from the top of the tree

set -u

NEWFILE="${NEWFILE:-./build/newfile}"
NEWFILE_OLD="${NEWFILE_OLD:-}"
NEWFILE_NEW="${NEWFILE_NEW:-}"
BENCH_SRCDIR="${BENCH_SRCDIR:-}"
REPS="${REPS:-5}"
SIZE_MB="${SIZE_MB:-256}"
MANY_N="${MANY_N:-500}"

if [ "$(date +%N)" = "%N" ]; then
    echo "bench: date(1) here has no nanosecond field" >&2
    exit 1
fi

WORK=$(mktemp -d "${BENCHDIR:-${TMPDIR:-/tmp}}/newfile-bench.XXXXXX") || exit 1
SRC="$WORK"
if [ -n "$BENCH_SRCDIR" ]; then
    SRC=$(mktemp -d "$BENCH_SRCDIR/newfile-src.XXXXXX") || exit 1
fi
# shellcheck disable=SC2329
cleanup() {
    rm -rf "$WORK"
    [ "$SRC" = "$WORK" ] || rm -rf "$SRC"
}
trap cleanup EXIT
trap 'exit 129' HUP
trap 'exit 130' INT
trap 'exit 143' TERM

abspath() {
    case "$1" in
        /*) echo "$1" ;;
        *) echo "$PWD/$1" ;;
    esac
}

time_case() {
    label="$1"
    bin="$2"
    fn="$3"
    reset="${4:-:}"
    : >"$WORK/times"
    i=0
    while [ "$i" -lt "$REPS" ]; do
        "$reset"
        sync
        sleep 0.3
        start=$(date +%s%N)
        if ! "$fn" "$bin"; then
            echo "bench: $label failed with $bin" >&2
            exit 1
        fi
        sync
        end=$(date +%s%N)
        echo $(( (end - start) / 1000000 )) >>"$WORK/times"
        i=$((i + 1))
    done
    printf '  %-36s %7s ms\n' "$label" \
        "$(sort -n "$WORK/times" |
           awk '{a[NR]=$1} END {print a[int((NR+1)/2)]}')"
}

report_space() {
    printf '  %-36s %7s KiB on disk\n' "$1" "$(du -k "$2" | cut -f1)"
}

reset_plain() {
    rm -rf "$WORK/plain"
    mkdir -p "$WORK/plain"
}

reset_tpl() {
    rm -rf "$WORK/tplmany"
    mkdir -p "$WORK/tplmany"
}

reset_parents() {
    rm -rf "$WORK/parents"
    mkdir -p "$WORK/parents/a/b/c"
}

case_pipe() {
    dd if="$SRC/src_dense" bs=65536 2>/dev/null |
        "$@" -f --template=- "$WORK/out"
}

case_pipe_four() {
    dd if="$SRC/src_dense" bs=65536 2>/dev/null |
        "$@" -f --template=- "$WORK/out" "$WORK/out2" "$WORK/out3" \
            "$WORK/out4"
}

case_tpl_dense() {
    "$@" -f --template="$SRC/src_dense" "$WORK/out"
}

case_tpl_sparse() {
    "$@" -f --template="$SRC/src_sparse" "$WORK/out"
}

case_fill() {
    "$@" -f -s "${SIZE_MB}M" "$WORK/out"
}

case_fill_sparse() {
    "$@" -f -s "${SIZE_MB}M" --sparse "$WORK/out"
}

case_many() {
    xargs "$@" -f -s 8 <"$WORK/manylist"
}

case_plain() {
    xargs "$@" -s 8 <"$WORK/plainlist"
}

case_tpl_many() {
    xargs "$@" --template="$SRC/src_small" <"$WORK/tpllist"
}

case_parents() {
    xargs "$@" -p <"$WORK/parentlist"
}

trace_case() {
    echo "  $1"
    "${4:-:}"
    "$3" strace -f -c -o "$WORK/trace" -e trace="$2" "$target" \
        >/dev/null 2>&1
    sed -n '3,12p' "$WORK/trace" | sed 's/^/    /'
}

trace_all() {
    target=$(abspath "$1")
    echo
    echo "$2: syscall counts, one run each"
    trace_case "template from a pipe" \
        read,write,splice,copy_file_range,sendfile case_pipe
    trace_case "template from a pipe, 4 operands" \
        read,write,splice,copy_file_range,sendfile case_pipe_four
    trace_case "template, 4K source, $MANY_N operands" \
        openat,close,linkat,fsync,copy_file_range,sendfile case_tpl_many \
        reset_tpl
    trace_case "-f across $MANY_N operands" fsync,openat,linkat,rename \
        case_many
    trace_case "-p, $MANY_N operands, parents exist" \
        mkdir,mkdirat,newfstatat,statx case_parents reset_parents
}

make_source() {
    if ! dd if=/dev/urandom "$@" 2>/dev/null; then
        echo "bench: cannot write the source files in $SRC" >&2
        exit 1
    fi
}

make_source of="$SRC/src_dense" bs=1048576 count="$SIZE_MB"
make_source of="$SRC/src_sparse" bs=4096 count=1
make_source of="$SRC/src_sparse" bs=4096 count=1 \
    seek=$((SIZE_MB * 256 - 1)) conv=notrunc
make_source of="$SRC/src_small" bs=4096 count=1

make_list() {
    mkdir -p "$1"
    i=1
    while [ "$i" -le "$MANY_N" ]; do
        echo "$1/f$i"
        i=$((i + 1))
    done >"$2"
}

make_list "$WORK/many" "$WORK/manylist"
make_list "$WORK/plain" "$WORK/plainlist"
make_list "$WORK/tplmany" "$WORK/tpllist"
make_list "$WORK/parents/a/b/c" "$WORK/parentlist"

fstype=$(df -PT "$WORK" 2>/dev/null | awk 'NR == 2 {print $2}')
srcfs=$(df -PT "$SRC" 2>/dev/null | awk 'NR == 2 {print $2}')
echo "reps=$REPS size=${SIZE_MB}M operands=$MANY_N"
echo "dir=$WORK fs=${fstype:-unknown}"
echo "sources=$SRC fs=${srcfs:-unknown}"

for slot in OLD NEW PLAIN; do
    case "$slot" in
        OLD) bin="$NEWFILE_OLD" ;;
        NEW) bin="$NEWFILE_NEW" ;;
        PLAIN)
            if [ -n "$NEWFILE_OLD" ] || [ -n "$NEWFILE_NEW" ]; then
                continue
            fi
            bin="$NEWFILE"
            ;;
    esac

    [ -n "$bin" ] || continue
    bin=$(abspath "$bin")
    if [ ! -x "$bin" ]; then
        echo "bench: $bin is not executable" >&2
        exit 1
    fi

    echo
    echo "$slot: $bin"
    while IFS='|' read -r label fn reset space; do
        time_case "$label" "$bin" "$fn" "${reset:-:}" </dev/null
        if [ -n "$space" ]; then
            report_space "$label" "$WORK/out"
        fi
    done <<EOF
template from a pipe|case_pipe||
template from a pipe, 4 operands|case_pipe_four||
template, dense source|case_tpl_dense||
template, sparse source|case_tpl_sparse||space
template, 4K source, $MANY_N operands|case_tpl_many|reset_tpl|
-s ${SIZE_MB}M|case_fill||
-s ${SIZE_MB}M --sparse|case_fill_sparse||space
-f across $MANY_N operands|case_many||
$MANY_N operands, no -f|case_plain|reset_plain|
-p, $MANY_N operands, parents exist|case_parents|reset_parents|
EOF
done

if ! command -v strace >/dev/null 2>&1; then
    exit 0
fi

if [ -n "$NEWFILE_OLD" ]; then
    trace_all "$NEWFILE_OLD" OLD
fi
if [ -n "$NEWFILE_NEW" ]; then
    trace_all "$NEWFILE_NEW" NEW
elif [ -z "$NEWFILE_OLD" ]; then
    trace_all "$NEWFILE" PLAIN
fi
