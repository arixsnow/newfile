# SPDX-License-Identifier: BSD-3-Clause
# Copyright (c) 2026, Arka Mondal. All rights reserved.
# Use of this source code is governed by a BSD-style license that
# can be found in the LICENSE file.
# shellcheck shell=sh

# jobs.sh - each job tests/ci/run.sh can start

CONFIGS="default notmpfile portable nolink"

job_style() {
    as_tester make -s -C "$SRC" check-style || exit 1
}

job_test() {
    cc=$1
    printf '%-10s %-14s %s\n' build tester root
    for c in $CONFIGS; do
        build_config "$cc" "$c"
        user=$(check "$OUT/$cc-$c" /tmp "$cc-$c")
        root=$(check "$OUT/$cc-$c-root" /tmp "$cc-$c" root)
        printf '%-10s %-14s %s\n' "$c" "$(cell "$user")" "$(cell "$root")"
    done
    details
}

job_sanitize() {
    if ! setarch -R true 2>/dev/null; then
        echo "inside.sh: ASLR cannot be turned off for ThreadSanitizer" >&2
        exit 1
    fi
    build asan CC=gcc CFLAGS="-O1 -g -fno-omit-frame-pointer \
-fsanitize=address,undefined -fno-sanitize-recover=all -Wall -Wextra -Werror" \
        LDFLAGS="-fsanitize=address,undefined"
    build tsan CC=clang \
        CFLAGS="-O1 -g -fsanitize=thread -Wall -Wextra -Werror" \
        LDFLAGS="-fsanitize=thread"
    for b in asan tsan; do
        printf '%-10s %s\n' "$b" "$(cell "$(ASAN_OPTIONS=detect_leaks=1 \
            UBSAN_OPTIONS=halt_on_error=1:print_stacktrace=1 \
            TSAN_OPTIONS=halt_on_error=1 check "$OUT/$b" /tmp "$b")")"
    done
    details
}

job_faults() {
    printf '%-10s %-20s %s\n' build "tester runs/bad" "root runs/bad"
    for c in $CONFIGS; do
        build_config gcc "$c"
        user=$(faults "$OUT/$c-faults" /tmp "gcc-$c")
        root=$(faults "$OUT/$c-root-faults" /tmp "gcc-$c" root)
        printf '%-10s %-20s %s\n' "$c" "$(runs "$OUT/$c-faults")/$user" \
            "$(runs "$OUT/$c-root-faults")/$root"
    done
    details
}

job_fs() {
    need_vm
    BUILDS=
    for c in $CONFIGS; do
        build_config gcc "$c"
        BUILDS="$BUILDS gcc-$c"
    done
    BUILDS=${BUILDS# }
    run_container
    run_vm kernel
    report
}

job_release() {
    need_vm
    build_package
    as_tester env CFLAGS="${CFLAGS:-}" CPPFLAGS="${CPPFLAGS:-}" \
        LDFLAGS="${LDFLAGS:-}" make -s -C "$SRC" BUILDDIR="$BUILD_DIR/package" \
        check >"$OUT/package-make-check" 2>&1 || : >"$OUT/failed"
    {
        echo "package CFLAGS: ${CFLAGS:-}"
        echo "package LDFLAGS: ${LDFLAGS:-}"
        echo "package make check: $(tail -n 1 "$OUT/package-make-check")"
    } >"$OUT/package"
    BUILDS=package
    run_container
    run_vm kernel
    report
}

job_bench() {
    need_vm
    bench_prepare
    BUILDS=
    boot_bench_vm
    bench_report
    details
}
