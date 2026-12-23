#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0
#
# Build the op13-cvchg kernel helper (cvchg.c) as an out-of-tree module against
# an already-built kernel tree, and install it into the cvchg KSU zip checkout
# as 产物/cvchg/bin/ko/<kmi>.ko.
#
# Usage:
#   build_cvchg_module.sh <kernel-src> <kernel-out> <cvchg-src> <llvm-bin> <kmi>
#
# op13-cvchg is a KernelSU/Magisk module, not an in-tree kernel patch.  Its
# kernel side is a standalone module which dynamically locates the oplus_chg_v2
# symbols at load time, so compiling it against this kernel produces a matching
# vermagic and symbol CRCs without modifying the kernel source.
set -euo pipefail

if [ "$#" -ne 5 ]; then
    echo "usage: $0 <kernel-src> <kernel-out> <cvchg-src> <llvm-bin> <kmi>" >&2
    exit 2
fi

KDIR="$(cd "$1" && pwd)"
KOUT="$(cd "$2" && pwd)"
CVCHG="$(cd "$3" && pwd)"
LLVM_BIN="$4"
KMI="$5"

[ -f "$KDIR/Makefile" ] || { echo "error: '$KDIR' is not a kernel source tree" >&2; exit 1; }
[ -f "$KOUT/Module.symvers" ] || { echo "error: '$KOUT/Module.symvers' missing; build the kernel first" >&2; exit 1; }
[ -f "$CVCHG/src/cvchg.c" ] || { echo "error: '$CVCHG/src/cvchg.c' missing" >&2; exit 1; }
[ -f "$CVCHG/src/cvchg.symvers" ] || { echo "error: '$CVCHG/src/cvchg.symvers' missing" >&2; exit 1; }
[ -x "$LLVM_BIN/clang" ] || { echo "error: '$LLVM_BIN/clang' not found" >&2; exit 1; }

BUILD="$(mktemp -d "${TMPDIR:-/tmp}/cvchg-build.XXXXXX")"
trap 'rm -rf "$BUILD"' EXIT

cp "$CVCHG/src/cvchg.c" "$BUILD/cvchg.c"
printf 'obj-m := cvchg.o\n' > "$BUILD/Makefile"

export PATH="$LLVM_BIN:$PATH"

echo "== Building op13-cvchg kernel helper =="
echo "   kernel src : $KDIR"
echo "   kernel out : $KOUT"
echo "   llvm bin   : $LLVM_BIN"
echo "   kmi        : $KMI"

# Kbuild needs the same O= tree as the kernel build so that Module.symvers,
# generated headers and compiler flags match the resulting Image.
make -C "$KDIR" O="$KOUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 LOCALVERSION= \
    KBUILD_EXTRA_SYMBOLS="$CVCHG/src/cvchg.symvers" \
    M="$BUILD" modules

KO="$BUILD/cvchg.ko"
[ -f "$KO" ] || { echo "error: cvchg.ko was not produced" >&2; exit 1; }

if command -v llvm-strip >/dev/null 2>&1; then
    llvm-strip --strip-debug "$KO"
fi

DEST_DIR="$CVCHG/产物/cvchg/bin/ko"
mkdir -p "$DEST_DIR"
DEST="$DEST_DIR/$KMI.ko"
cp "$KO" "$DEST"
chmod 0644 "$DEST"
# The kernel release contains the custom localversion (-palaziks-ShiftPorts), so
# cvchg's KMI parser may not be able to derive a GKI KMI key.  Keep the legacy
# bin/cvchg.ko fallback in sync so the controller still loads the matching
# module as long as major.minor matches.
LEGACY="$CVCHG/产物/cvchg/bin/cvchg.ko"
cp "$KO" "$LEGACY"
chmod 0644 "$LEGACY"

if command -v modinfo >/dev/null 2>&1; then
    echo "   vermagic   : $(modinfo -F vermagic "$DEST" 2>/dev/null || true)"
fi
echo "   installed  : $DEST ($(stat -c%s "$DEST") bytes)"
echo "   legacy     : $LEGACY ($(stat -c%s "$LEGACY") bytes)"
sha256sum "$DEST"
