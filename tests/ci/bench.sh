# SPDX-License-Identifier: BSD-3-Clause
# Copyright (c) 2026, Arka Mondal. All rights reserved.
# Use of this source code is governed by a BSD-style license that
# can be found in the LICENSE file.
# shellcheck shell=sh

# bench.sh - bench/run_bench.sh, and how long -f -b holds signals, on a disk
# image with added delays per request

BENCH_IMG=/bench/disk.img
BENCH_SIZE=2147483648
BENCH_SERIAL=newfile-bench
BENCH_FS="ext4 xfs btrfs f2fs"
BENCH_DELAYS="0 1 5 10"
BENCH_DM=newfile-delay
HOLD_FILES=510

bench_prepare() {
    for tool in bpftrace mountpoint; do
        if ! command -v "$tool" >/dev/null 2>&1; then
            echo "$tool is missing from the image"
            exit 1
        fi
    done
    build new CC=gcc WERROR=-Werror
    if ! as_tester make -s -C /base BUILDDIR="$BUILD_DIR/old" all \
            >"$OUT/build-old" 2>&1; then
        echo "build old failed:"
        cat "$OUT/build-old"
        exit 1
    fi
    if ! truncate -s "$BENCH_SIZE" "$BENCH_IMG"; then
        echo "cannot create $BENCH_IMG"
        exit 1
    fi
}

boot_bench_vm() {
    drive="file=$BENCH_IMG,format=raw,if=none,id=bench"
    disk="virtio-blk-pci,drive=bench,serial=$BENCH_SERIAL"
    run_vm bench_vm "-drive $drive -device $disk"
}

find_bench_disk() {
    for d in /sys/block/vd*; do
        if [ ! -r "$d/serial" ]; then
            continue
        fi
        if [ "$(cat "$d/serial")" = "$BENCH_SERIAL" ] &&
                [ "$(cat "$d/device/vendor")" = 0x1af4 ] &&
                [ "$(cat "$d/device/device")" = 0x0002 ] &&
                [ "$(($(cat "$d/size") * 512))" = "$BENCH_SIZE" ]; then
            echo "/dev/${d##*/}"
            return 0
        fi
    done
    echo "no virtio disk $BENCH_SERIAL of $BENCH_SIZE bytes"
    return 1
}

delay_disk() {
    if [ "$2" = 0 ]; then
        echo "$1"
        return 0
    fi
    setup modprobe dm-delay || return 1
    setup dmsetup create "$BENCH_DM" \
        --table "0 $(blockdev --getsz "$1") delay $1 0 $2" || return 1
    echo "/dev/mapper/$BENCH_DM"
}

hold_run() {
    if ! mkdir "$1"; then
        return 1
    fi
    own "$1"
    # shellcheck disable=SC2016
    as_tester sh -c '
        cd "$1" || exit 1
        binary=$2
        limit=$3
        count=$4
        shift 4
        n=1
        while [ "$n" -le "$count" ]; do
            printf old >"f$n" || exit 1
            set -- "$@" "f$n"
            n=$((n + 1))
        done
        if [ -n "$limit" ]; then
            ulimit -n "$limit" || exit 1
        fi
        exec "$binary" -f --backup=numbered -s 8 "$@"
    ' sh "$@" "$HOLD_FILES" </dev/null >"$OUT/hold-run" 2>&1
}

measure_hold() {
    hold_fs=$1
    trace=/tmp/hold-trace-$hold_fs
    bpftrace "$SRC/tests/ci/signal_hold.bt" >"$trace" 2>&1 &
    tracer=$!
    n=0
    while ! grep -q '^Attached [0-9]* probes$' "$trace" 2>/dev/null; do
        n=$((n + 1))
        if [ "$n" -gt 60 ] || ! kill -0 "$tracer" 2>/dev/null; then
            fail "$hold_fs" "bpftrace: $(oneline "$trace")"
            kill "$tracer" 2>/dev/null
            wait "$tracer"
            return
        fi
        sleep 1
    done

    if ! hold_run /tmp/mnt/bench/hold-old "$BUILD_DIR/old/newfile" "" ||
            ! hold_run /tmp/mnt/bench/hold-new-64 \
                "$BUILD_DIR/new/newfile" 132 ||
            ! hold_run /tmp/mnt/bench/hold-new "$BUILD_DIR/new/newfile" ""
    then
        fail "$hold_fs" "signal hold run: $(oneline "$OUT/hold-run")"
    fi

    kill -TERM "$tracer"
    wait "$tracer"
    cp "$trace" "$OUT/"
    if grep -qi 'lost event' "$trace"; then
        fail "$hold_fs" "bpftrace lost events: $(grep -i 'lost event' "$trace")"
        return
    fi
    if ! {
        printf '%-20s %9s %6s %12s %10s\n' run exchanges holds "longest ms" \
            "total ms"
        sort -n -k2,2 "$trace" | awk -v exchange=2 -v setmask=2 \
            -v files="$HOLD_FILES" \
            -v names="old|new, ulimit -n 132|new, full batch" '
            BEGIN { split(names, name, "|") }
            $1 == "rename" { flags[$4] = $5 }
            $1 == "renamed" && flags[$4] == exchange && $5 == 0 {
                exchanges[$3]++
                if (!($3 in start)) start[$3] = $2
            }
            $1 == "mask" && ($3 in start) && $4 == setmask && $5 == 0 {
                hold = ($2 - start[$3]) / 1000000
                holds[$3]++
                total[$3] += hold
                if (hold > longest[$3]) longest[$3] = hold
                delete start[$3]
            }
            $1 == "exit" {
                runs++
                printf "%-20s %9d %6d %12.3f %10.3f\n", name[runs],
                    exchanges[$3], holds[$3], longest[$3], total[$3]
                if (exchanges[$3] != files) incomplete = 1
            }
            END { exit (runs != 3 || incomplete) }'
    } >"$OUT/hold-$hold_fs"; then
        fail "$hold_fs" "signal hold trace is incomplete"
    fi
}

bench_fs() {
    fs=$1
    label=$1-$2ms
    fs_dev=$3
    shift 3
    say "running: bench $fs, $label"
    if ! setup "$@" "$fs_dev" >"$OUT/mkfs-$label" 2>&1; then
        fail "$label" "mkfs: $(oneline "$OUT/mkfs-$label")"
        return
    fi
    mkdir -p /tmp/mnt/bench
    if ! setup mount -t "$fs" "$fs_dev" /tmp/mnt/bench \
            >"$OUT/mount-$label" 2>&1; then
        fail "$label" "mount: $(oneline "$OUT/mount-$label")"
        return
    fi
    own /tmp/mnt/bench
    if ! as_tester env BENCHDIR=/tmp/mnt/bench \
            NEWFILE_OLD="$BUILD_DIR/old/newfile" \
            NEWFILE_NEW="$BUILD_DIR/new/newfile" \
            REPS=5 SIZE_MB=64 MANY_N=500 \
            sh "$SRC/bench/run_bench.sh" >"$OUT/bench-$label" 2>&1; then
        fail "$label" "bench: $(tail -n 1 "$OUT/bench-$label")"
    fi
    measure_hold "$label"
    unmount "$label" umount /tmp/mnt/bench
}

run_bench_vm() {
    uname -r >"$OUT/kernel"
    if ! base_dev=$(find_bench_disk 2>&1); then
        fail vm "disk: $base_dev"
    elif ! { mountpoint -q /sys/kernel/tracing ||
            mount -t tracefs tracefs /sys/kernel/tracing; } \
            >"$OUT/tracefs" 2>&1; then
        fail vm "tracefs: $(oneline "$OUT/tracefs")"
    elif mountpoint -q /sys/kernel/debug &&
            ! umount -R /sys/kernel/debug >"$OUT/debugfs" 2>&1; then
        fail vm "debugfs: $(oneline "$OUT/debugfs")"
    else
        for delay in $BENCH_DELAYS; do
            if ! target=$(delay_disk "$base_dev" "$delay" \
                    2>"$OUT/dm-create"); then
                fail "${delay}ms" "delay: $(oneline "$OUT/dm-create")"
                break
            fi
            for fs in $BENCH_FS; do
                case $fs in
                    ext4) bench_fs "$fs" "$delay" "$target" mkfs.ext4 -q -F ;;
                    xfs) bench_fs "$fs" "$delay" "$target" mkfs.xfs -q -f ;;
                    btrfs) bench_fs "$fs" "$delay" "$target" mkfs.btrfs -q -f ;;
                    f2fs) bench_fs "$fs" "$delay" "$target" mkfs.f2fs -q -f ;;
                esac
            done
            if [ "$target" != "$base_dev" ] &&
                    ! setup dmsetup remove "$BENCH_DM" \
                    >"$OUT/dm-remove" 2>&1; then
                fail "${delay}ms" "delay: $(oneline "$OUT/dm-remove")"
                break
            fi
        done
    fi
    : >"$OUT/vm-finished"
}

bench_report() {
    printf 'vm kernel: %s\n' "$(cat "$OUT/kernel" 2>/dev/null)"
    for delay in $BENCH_DELAYS; do
        for fs in $BENCH_FS; do
            echo
            echo "--- $fs, $delay ms per request"
            cat "$OUT/bench-$fs-${delay}ms" 2>/dev/null
            echo
            cat "$OUT/hold-$fs-${delay}ms" 2>/dev/null
        done
    done
    cat "$OUT/table"
}
