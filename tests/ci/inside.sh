#!/bin/sh
# SPDX-License-Identifier: BSD-3-Clause
# Copyright (c) 2026, Arka Mondal. All rights reserved.
# Use of this source code is governed by a BSD-style license that
# can be found in the LICENSE file.

# inside.sh - the jobs tests/ci/run.sh starts inside a test image

set -u

JOB=${1:-}
SRC=/src

# shellcheck source=tests/ci/common.sh
. "$SRC/tests/ci/common.sh"
# shellcheck source=tests/ci/build.sh
. "$SRC/tests/ci/build.sh"
# shellcheck source=tests/ci/suite.sh
. "$SRC/tests/ci/suite.sh"
# shellcheck source=tests/ci/matrix.sh
. "$SRC/tests/ci/matrix.sh"
# shellcheck source=tests/ci/vm.sh
. "$SRC/tests/ci/vm.sh"
# shellcheck source=tests/ci/bench.sh
. "$SRC/tests/ci/bench.sh"
# shellcheck source=tests/ci/jobs.sh
. "$SRC/tests/ci/jobs.sh"

case $JOB in
    kernel)
        shift
        BUILDS=$*
        run_kernel
        exit 0 ;;
    bench_vm)
        run_bench_vm
        exit 0 ;;
    style|test|sanitize|faults|fs|release|bench) ;;
    *)
        echo "usage: $0 style|test CC|sanitize|faults|fs|release|bench" >&2
        exit 2 ;;
esac

start
case $JOB in
    style)    job_style ;;
    test)     job_test "${2:-gcc}" ;;
    sanitize) job_sanitize ;;
    faults)   job_faults ;;
    fs)       job_fs ;;
    release)  job_release ;;
    bench)    job_bench ;;
esac
