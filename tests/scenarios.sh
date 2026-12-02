# SPDX-License-Identifier: BSD-3-Clause
# Copyright (c) 2026, Arka Mondal. All rights reserved.
# Use of this source code is governed by a BSD-style license that
# can be found in the LICENSE file.
# shellcheck shell=sh disable=SC2034

# scenarios.sh - the runs tests/faults.sh fails one system call at a time

OTHER_UID=61000

sc_plain() {
    ARGS="a"
}

sc_template() {
    printf 'template\n' >t
    ARGS="--template=t a"
}

sc_holes() {
    truncate -s 1048575 t
    printf x >>t
    ARGS="--template=t a b"
}

sc_size() {
    ARGS="-s 64K a"
}

sc_sparse() {
    ARGS="-s 64K --sparse a"
}

sc_exact() {
    printf 'template\n' >t
    ARGS="-A -m 4755 --template=t a"
}

sc_owner() {
    ARGS="-o $(id -u) a"
}

sc_owner_other() {
    printf 'template\n' >t
    ARGS="-o $OTHER_UID -m 4755 --template=t a"
}

sc_force() {
    printf 'template\n' >t
    printf old >a
    ARGS="-f --template=t a"
}

sc_numbered() {
    printf old >a
    printf older >a.~1~
    ARGS="-f --backup=numbered -s 3 a"
}

sc_simple() {
    printf old >a
    printf older >a~
    ARGS="-f --backup=simple -s 3 a"
}

sc_simplelink() {
    printf old >a
    ln a a~
    ARGS="-f --backup=simple -s 3 a"
}

sc_existing() {
    printf old >a
    ARGS="-f --backup=existing -s 3 a"
}

sc_parents() {
    printf 'template\n' >t
    ARGS="-p --template=t x/y/a"
}

sc_batch() {
    printf 'template\n' >t
    printf old >b
    ARGS="--template=t a b c a"
}

sc_fbatch() {
    printf 'template\n' >t
    printf old >b
    ARGS="-f -b --template=t a b c"
}

sc_pipe() {
    printf 'piped\n' >in
    PIPE=in
    ARGS="--template=- a b"
}

sc_verbose() {
    ARGS="-v a b"
}
