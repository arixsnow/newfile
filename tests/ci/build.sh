# SPDX-License-Identifier: BSD-3-Clause
# Copyright (c) 2026, Arka Mondal. All rights reserved.
# Use of this source code is governed by a BSD-style license that
# can be found in the LICENSE file.
# shellcheck shell=sh

# build.sh - the four builds, and the build with a distribution's package flags

flags() {
    case $1 in
        notmpfile) echo "-DNEWFILE_NO_TMPFILE" ;;
        portable)  echo "-DNEWFILE_NO_FASTIO -DNEWFILE_NO_THREADS" ;;
        nolink)    echo "-DNEWFILE_NO_FASTIO -DNEWFILE_NO_THREADS" \
                        "-DNEWFILE_NO_LINK -DNEWFILE_NO_SEEKHOLE" ;;
        *)         echo "" ;;
    esac
}

build() {
    name=$1
    shift
    if ! as_tester env "$@" make -s -C "$SRC" BUILDDIR="$BUILD_DIR/$name" \
            all helpers >"$OUT/build-$name" 2>&1; then
        echo "build $name failed:"
        cat "$OUT/build-$name"
        exit 1
    fi
}

build_config() {
    build "$1-$2" CC="$1" CPPFLAGS="$(flags "$2")" WERROR=-Werror
}

build_package() {
    case $(sed -n 's/^ID=//p' /etc/os-release) in
        fedora) pkg_env=$(rpm --eval '%{set_build_flags}') ;;
        ubuntu) pkg_env=$(dpkg-buildflags --export=sh 2>/dev/null) ;;
        *) echo "no package flags for this image"; exit 1 ;;
    esac || exit 1
    eval "$pkg_env"
    build package CC=gcc CFLAGS="${CFLAGS:-}" CPPFLAGS="${CPPFLAGS:-}" \
        LDFLAGS="${LDFLAGS:-}"
}
