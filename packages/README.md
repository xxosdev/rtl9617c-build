# Local packages

Put self-maintained OpenWrt packages here, one directory per package:

```text
packages/luci-app-my-tool/Makefile
packages/luci-app-my-tool/...
```

`scripts/wf-plugins.sh` copies every directory under `packages/` into
`package/custom/` before the build. Enable the package in
`configs/common.config` or the device config.
