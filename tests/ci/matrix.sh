# SPDX-License-Identifier: BSD-3-Clause
# Copyright (c) 2026, Arka Mondal. All rights reserved.
# Use of this source code is governed by a BSD-style license that
# can be found in the LICENSE file.
# shellcheck shell=sh

# matrix.sh - the filesystems the suite runs on, in the container and in the VM

NFS_MOUNT_TIMEOUT=120

fuse() {
    name=$1
    shift
    fstype=fuse.$1
    mkdir -p "/mnt/$name"
    if setup "$@" "/mnt/$name" >"$OUT/mount-$name" 2>&1; then
        own "/mnt/$name"
        suite "$name" "/mnt/$name" "$fstype"
        unmount "$name" fusermount3 -u "/mnt/$name"
    else
        fail "$name" "mount: $(oneline "$OUT/mount-$name")"
    fi
}

run_container() {
    mkdir -p /work/overlay
    own /work/overlay
    suite overlay /work/overlay overlay

    own /mnt/tmpfs
    suite tmpfs /mnt/tmpfs tmpfs

    mkdir -p /work/bindfs
    own /work/bindfs
    fuse bindfs bindfs -o allow_other /work/bindfs

    fo=/work/fo
    mkdir -p "$fo/lower" "$fo/upper" "$fo/work"
    fuse fuseovl fuse-overlayfs \
        -o "allow_other,lowerdir=$fo/lower,upperdir=$fo/upper,workdir=$fo/work"
}

loop_up() {
    name=$1
    fstype=$2
    dir=$3
    shift 3
    img=/tmp/$name.img

    truncate -s 512M "$img"
    if ! setup "$@" "$img" >"$OUT/mkfs-$name" 2>&1; then
        fail "$name" "mkfs: $(oneline "$OUT/mkfs-$name")"
        rm -f "$img"
        return 1
    fi

    mkdir -p "$dir"
    if ! setup mount -t "$fstype" -o loop "$img" "$dir" \
            >"$OUT/mount-$name" 2>&1; then
        dmesg | tail -n 5 >>"$OUT/mount-$name"
        fail "$name" "mount: $(oneline "$OUT/mount-$name")"
        rm -f "$img"
        return 1
    fi
}

loop_down() {
    unmount "$1" umount "$2"
    rm -f "/tmp/$1.img"
}

loopfs() {
    fs=$1
    shift
    mnt=/tmp/mnt/$fs
    if loop_up "$fs" "$fs" "$mnt" "$@"; then
        own "$mnt"
        suite "$fs" "$mnt" "$fs"
        loop_down "$fs" "$mnt"
    fi
}

nfs_up() {
    setup modprobe nfsd &&
    setup mount -t nfsd nfsd /proc/fs/nfsd &&
    setup mount -t tmpfs tmpfs /var/lib/nfs &&
    mkdir -p /var/lib/nfs/v4recovery &&
    setup exportfs -r &&
    setup exportfs -o rw,sync,no_root_squash,no_subtree_check,insecure,fsid=0 \
        "127.0.0.1:$1" &&
    setup rpc.mountd -N 2 -N 3 &&
    setup rpc.nfsd -N 3 8
}

nfs_mount() {
    deadline=$(($(date +%s) + NFS_MOUNT_TIMEOUT))
    while :; do
        left=$((deadline - $(date +%s)))
        if [ "$left" -le 0 ]; then
            echo "no NFS mount within $NFS_MOUNT_TIMEOUT seconds"
            return 1
        fi
        if timeout -k 5 "$left" \
                mount -t nfs4 -o retry=0 127.0.0.1:/ "$1"; then
            return 0
        fi
        sleep 1
    done
}

run_nfs() {
    export=/tmp/export
    mnt=/tmp/mnt/nfs

    if ! loop_up nfs ext4 "$export" mkfs.ext4 -q -F; then
        return
    fi
    own "$export"
    mkdir -p "$mnt"

    if ! nfs_up "$export" >"$OUT/nfsd" 2>&1; then
        dmesg | tail -n 5 >>"$OUT/nfsd"
        fail nfs "server: $(oneline "$OUT/nfsd")"
    elif ! nfs_mount "$mnt" >"$OUT/nfs-client" 2>&1; then
        dmesg | tail -n 5 >>"$OUT/nfs-client"
        fail nfs "client: $(oneline "$OUT/nfs-client")"
    else
        suite nfs "$mnt" nfs4
        unmount nfs umount "$mnt"
    fi

    setup rpc.nfsd 0 2>/dev/null
    setup exportfs -ua 2>/dev/null
    loop_down nfs "$export"
}

vm_ready() {
    echo 1 >/proc/sys/fs/protected_hardlinks &&
    ip link set lo up &&
    setup modprobe loop &&
    setup modprobe fuse
}

run_kernel() {
    uname -r >"$OUT/kernel"
    if vm_ready >"$OUT/vm-ready" 2>&1; then
        loopfs ext4 mkfs.ext4 -q -F
        loopfs xfs mkfs.xfs -q -f
        loopfs btrfs mkfs.btrfs -q -f
        loopfs f2fs mkfs.f2fs -q -f
        run_nfs
    else
        fail vm "setup: $(oneline "$OUT/vm-ready")"
    fi
    : >"$OUT/vm-finished"
}

report() {
    cat "$OUT/package" 2>/dev/null
    printf 'vm kernel: %s\n' "$(cat "$OUT/kernel" 2>/dev/null)"
    printf '%-7s %-19s' fs type
    for b in $BUILDS; do
        printf ' %-12s' "$b"
    done
    printf ' %-5s %-7s %s %s\n' root faults create backup
    cat "$OUT/table"
    details
}
