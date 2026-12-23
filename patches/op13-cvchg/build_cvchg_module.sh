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
[ -f "$CVCHG/src/cvchg.c" ] || { echo "error: '$CVCHG/src/cvchg.c' missing" >&2; exit 1; }
[ -f "$CVCHG/src/cvchg.symvers" ] || { echo "error: '$CVCHG/src/cvchg.symvers' missing" >&2; exit 1; }
[ -x "$LLVM_BIN/clang" ] || { echo "error: '$LLVM_BIN/clang' not found" >&2; exit 1; }

# `make Image` emits vmlinux.symvers; Module.symvers is normally produced by a
# full `make modules` run.  Seed Module.symvers from vmlinux.symvers so the
# external module build can resolve vmlinux exports without building every
# in-tree module.
if [ ! -f "$KOUT/Module.symvers" ]; then
    if [ -f "$KOUT/vmlinux.symvers" ]; then
        cp "$KOUT/vmlinux.symvers" "$KOUT/Module.symvers"
        echo "== Seeded $KOUT/Module.symvers from vmlinux.symvers =="
    else
        echo "error: neither '$KOUT/Module.symvers' nor '$KOUT/vmlinux.symvers' found; build the kernel first" >&2
        exit 1
    fi
fi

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

# `make Image` does not generate scripts/module.lds; modules_prepare does.
echo "== Preparing module build tree =="
make -C "$KDIR" O="$KOUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 LOCALVERSION= modules_prepare

# Kbuild needs the same O= tree as the kernel build so that Module.symvers,
# generated headers and compiler flags match the resulting Image.
EXTRA_SYMVERS_ARG=()
if ! grep -q $'\talt_cb_patch_nops\t' "$KOUT/Module.symvers"; then
    # Fallback for trees whose Module.symvers was generated from abi.stg and
    # does not list the GKI core symbols.  When vmlinux.symvers already carries
    # alt_cb_patch_nops, passing the override as well triggers duplicate-export
    # errors in modpost.
    EXTRA_SYMVERS_ARG=(KBUILD_EXTRA_SYMBOLS="$CVCHG/src/cvchg.symvers")
fi
make -C "$KDIR" O="$KOUT" ARCH=arm64 LLVM=1 LLVM_IAS=1 LOCALVERSION= \
    "${EXTRA_SYMVERS_ARG[@]}" \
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
