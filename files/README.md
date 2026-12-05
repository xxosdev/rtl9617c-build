# Rootfs overlay (common)

Files under `files/common/` are copied into the firmware rootfs for every device.
The directory layout mirrors the rootfs, for example:

```text
files/common/etc/uci-defaults/99-my-default
files/common/etc/config/my-service
files/common/usr/bin/my-tool
```

Scripts in `etc/uci-defaults/`, `etc/init.d/`, `usr/libexec/rpcd/` and `sbin/`
are made executable automatically.

Device-specific overlays go to `boards/<device>/files/`.
