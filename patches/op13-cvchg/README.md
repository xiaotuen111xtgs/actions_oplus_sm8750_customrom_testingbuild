# op13-cvchg build helper

[op13-cvchg](https://github.com/aapplle/op13-cvchg) is a KernelSU/Magisk module
for OnePlus/OPPO/realme constant-voltage charging control.  It is **not** an
in-tree kernel patch:

- the userspace controller is a Rust static binary shipped in the module zip;
- the kernel side is an out-of-tree `cvchg.ko` helper which hooks
  `oplus_chg_v2` symbols at runtime;
- no new GKI symbols are added and no kernel source file needs to be modified.

## What the workflows do

When `cvchg_enable` is set, the workflows:

1. clone `aapplle/op13-cvchg` at the pinned `v2.4.1` tag;
2. cross-compile the Rust controller for `aarch64-unknown-linux-musl`;
3. run `build_cvchg_module.sh` to compile `cvchg.ko` against the kernel tree
   that was just built, which gives it the matching vermagic and CRCs;
4. run `./src/build.sh --pack-only` to verify the module and package
   `cvchg-<version>.zip` (including the freshly built `cvchg.ko`);
5. upload the flashable module zip as a workflow artifact.

`build_cvchg_module.sh` usage:

```sh
build_cvchg_module.sh <kernel-src> <kernel-out> <cvchg-src> <llvm-bin> <kmi>
```

The ko is installed into the cvchg checkout at
`产物/cvchg/bin/ko/<kmi>.ko` (for this kernel: `6.6-android15-8-4k`).
The same module is also written to the legacy fallback `bin/cvchg.ko` because
the custom localversion (`-palaziks-ShiftPorts`) does not contain the GKI
`android<N>-<gen>` tokens and therefore forces cvchg's legacy path.
