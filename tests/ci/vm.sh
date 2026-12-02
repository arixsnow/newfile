# SPDX-License-Identifier: BSD-3-Clause
# Copyright (c) 2026, Arka Mondal. All rights reserved.
# Use of this source code is governed by a BSD-style license that
# can be found in the LICENSE file.
# shellcheck shell=sh

# vm.sh - booting the image's own kernel with virtme-ng

VM_TIMEOUT=18000
VM_CPUS=8

need_vm() {
    if [ ! -r /dev/kvm ] || [ ! -w /dev/kvm ]; then
        echo "no usable /dev/kvm in the container"
        exit 1
    fi
    for tool in vng strace findmnt bindfs fuse-overlayfs fusermount3 \
            mkfs.ext4 mkfs.xfs mkfs.btrfs mkfs.f2fs \
            exportfs rpc.mountd rpc.nfsd; do
        if ! command -v "$tool" >/dev/null 2>&1; then
            echo "$tool is missing from the image"
            exit 1
        fi
    done
}

show_progress() {
    stop=no
    trap 'stop=yes' TERM
    shown=0
    while :; do
        last=$stop
        total=0
        if [ -r "$OUT/progress" ]; then
            total=$(wc -l <"$OUT/progress")
        fi
        if [ "$total" -gt "$shown" ]; then
            sed -n "$((shown + 1)),${total}p" "$OUT/progress"
            shown=$total
        fi
        if [ "$last" = yes ]; then
            return
        fi
        sleep 5
    done
}

run_vm() {
    vmjob=$1
    qemu_opts=${2:-}
    kver=$(ls /usr/lib/modules)
    cpus=$(getconf _NPROCESSORS_ONLN)
    if [ "$cpus" -gt "$VM_CPUS" ]; then
        cpus=$VM_CPUS
    fi
    echo "running: vm"
    : >"$OUT/progress"
    cd / || exit 1
    timeout -k 30 "$VM_TIMEOUT" vng --verbose --run "$kver" --memory 2G \
        --cpus "$cpus" --rwdir "$OUT" ${qemu_opts:+--qemu-opts="$qemu_opts"} \
        --exec "sh $SRC/tests/ci/inside.sh $vmjob $BUILDS" \
        >"$OUT/vng" 2>&1 &
    vm=$!
    show_progress &
    shower=$!
    trap 'kill "$vm" 2>/dev/null' HUP INT TERM
    wait "$vm"
    rc=$?
    while kill -0 "$vm" 2>/dev/null; do
        wait "$vm"
        rc=$?
    done
    trap - HUP INT TERM
    kill "$shower" 2>/dev/null
    wait "$shower"
    if [ "$rc" -ne 0 ]; then
        fail vm "virtme-ng failed"
    fi
    booted=$(cat "$OUT/kernel" 2>/dev/null)
    if [ "$booted" != "$kver" ]; then
        fail vm "booted '$booted', not $kver"
    fi
    if [ ! -e "$OUT/vm-finished" ]; then
        fail vm "ended before the last filesystem"
    fi
}
