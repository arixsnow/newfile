/* SPDX-License-Identifier: BSD-3-Clause */
/*
 * Copyright (c) 2026, Arka Mondal. All rights reserved.
 * Use of this source code is governed by a BSD-style license that
 * can be found in the LICENSE file.
 */

/* newfile.h - what every source file includes first */

/*
 * Unless its comment says otherwise, a function returning int returns 0 on
 * success, or -1 with errno set.
 */

#ifndef NEWFILE_H
#define NEWFILE_H

#ifndef _XOPEN_SOURCE
#define _XOPEN_SOURCE 700
#endif

#ifndef _FILE_OFFSET_BITS
#define _FILE_OFFSET_BITS 64
#endif

#ifndef VERSION
#define VERSION "unknown"
#endif

#define BUG_URL "https://github.com/arixsnow/newfile/issues"

/* INR_OPEN_CUR, the kernel's initial soft RLIMIT_NOFILE. */
#define NEWFILE_FD_CAP 1024

/*
 * Largest batch.  A batch of B files holds at most 2B + 1 descriptors: each
 * file, each file's directory, and one opened and closed within one step.
 */
#define NEWFILE_BATCH ((NEWFILE_FD_CAP - 1) / 2)

#ifdef __GNUC__
#define ATTR_NORETURN __attribute__((__noreturn__))
#define ATTR_PRINTF(fmt, args) \
    __attribute__((__format__(__printf__, fmt, args)))
#define ATTR_UNUSED __attribute__((__unused__))
#else
#define ATTR_NORETURN
#define ATTR_PRINTF(fmt, args)
#define ATTR_UNUSED
#endif

#endif
