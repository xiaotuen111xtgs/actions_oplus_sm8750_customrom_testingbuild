# Lineage Hide kernel patches

Vendored from [3515615107/Lineage_Hide](https://github.com/3515615107/Lineage_Hide)
(`scripts/kernel_patch/`), licensed GPL-2.0 (see each script's SPDX header).

## Requirements

Lineage Hide's kernel-side support requires:

- **BakaSU** (KernelSU `main` branch with `selinux_hide`), and
- **SUSFS** (`CONFIG_KSU_SUSFS`).

The build workflows apply these patches only when `ksu_type == BakaSU` and
`SUSFS == true`; other root managers print a warning and continue without them.

## Patches

| Script | Effect |
|---|---|
| `add_sus_lineage_hide.sh` | Procfs path rewriting (`fs/proc/base.c`, `fs/seq_file.c`), `include/linux/lineage_hide.h`, and `CONFIG_KSU_SUSFS_LINEAGE_HIDE` in `KernelSU/kernel/Kconfig`. |
| `selinux_hide_expand.sh` | Guards in `KernelSU/kernel/feature/selinux_hide/selinux_hide_auto.c` and `CONFIG_KSU_SELINUX_HIDE_EXPAND`. |

Both patchers are semantic and idempotent; they also support `--check` and
`--revert`.  The workflows append the two config options to `gki_defconfig`.

## Local adaptation

`add_sus_lineage_hide.sh` is upstream with one change: when
`scripts/setlocalversion` does not contain a dirty-suffix marker it is treated
as `skipped` rather than an error.  These workflows already suppress the SCM
suffix (`-dirty`) when producing the kernel release, so no change is needed
there.

## Applying manually

```sh
sh patches/lineage_hide/add_sus_lineage_hide.sh /path/to/kernel
sh patches/lineage_hide/selinux_hide_expand.sh /path/to/kernel
```
