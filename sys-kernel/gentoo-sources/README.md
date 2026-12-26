# sys-kernel/gentoo-sources

Held on 7.2 for release engineering. ::gentoo dropped 7.2.15 when the 7.2
series reached end of life and has moved on to 7.3 and 7.4. Do not bump this to
a newer series to match ::gentoo.

It was restored on 2026-11-22 because `sys-fs/zfs-2.4.4` supports kernels up to
7.2 (`MODULES_KERNEL_MAX`) and dies in `pkg_setup` on 7.3. `zfs-2.4.5` raises
that to 7.3, so ZFS alone no longer needs 7.2.

The ebuild is ::gentoo's last 7.2.15, unmodified, with genpatches 7.2-16. 7.2 is
end of life and gets no more upstream security fixes.

Drop the package when release engineering moves off 7.2.
