# sys-kernel/oubliette-kernel

A fork of `sys-kernel/gentoo-kernel`, for running 7.4 before ::gentoo packages
it. The reason is PerfOpt, new in 7.4: integrated AMD GPUs bypass the IOMMU for
system memory, which helps LLM work on the Framework Desktop a little.

Differences from ::gentoo's 7.3.11 ebuild:

- Linux 7.4.0, with the dist-kernel project's 7.3 patches and config. It has
  none for 7.4 yet; switch when it does.
- amd64 only.
- The release is `-oubliette-dist`, so it installs beside `gentoo-kernel` and
  the old kernel stays bootable.
- No dependency on `virtual/dist-kernel`, which does not know this package.
  Forking the virtual would let any ~amd64 host with this overlay be switched
  to this kernel by an update. Out-of-tree modules with `USE=dist-kernel` are
  therefore not rebuilt for it. `sys-fs/zfs` does not support 7.4 yet anyway.

Keep `gentoo-kernel` installed as the fallback. PerfOpt has no switch in 7.4;
going without it means booting an older kernel.

Drop the package when ::gentoo has `gentoo-kernel` 7.4.
