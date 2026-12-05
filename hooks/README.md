# Hooks

Hooks are optional shell scripts run by `scripts/wf-hooks.sh` at fixed points:

| Directory | When |
|---|---|
| `hooks/pre-feeds/` | after clone/cache restore, before `feeds update` |
| `hooks/post-feeds/` | after feeds/plugins/overlay, before `.config` |
| `hooks/post-config/` | after defconfig and assertions, before download/build |
| `hooks/post-build/` | after a successful build, before image verification |

Device-specific hooks live in `boards/<device>/hooks/<same phase>/` and run after
the common hooks. Scripts are executed in filename order with `bash`.

Environment available to hooks:

- `WRT_DIR` — source tree
- `DEVICE_ID`
- `PROFILE`
- `CONFIG_FILE` — `$WRT_DIR/.config`

Most customisation should use `files/`, `patches/`, `configs/`, or
`plugins/plugins.conf`. Hooks are for cases those cannot express.
