# 排错

## 先看哪里

1. Actions 运行页的失败步骤。
2. Artifact `build-logs-<device>-<run>` 里的 `out/build.log`。
3. `out/defconfig.log`（validate 模式也会上传）。
4. `out/Config-<device>.txt`。

## 常见错误

### `device profile not selected`

`devices/<id>.conf` 的 `PROFILE` 与源码 image Makefile 不一致，或源码没有该
机型。检查 `target/linux/rtl9617c/image/Makefile`。

### `key package not enabled`

feed 里没有该包，或依赖不满足。看 `defconfig.log` 里的 warning；必要时从
`KEY_PACKAGES` 移除，或调整 `configs/devices/<id>.config`。

### `device packages not selected`

`Target-Profile-Packages` 里有包没被选中。通常是 feed 未更新成功或包名变更。
在 `Config-<device>.txt` 里搜索该包，确认 `CONFIG_PACKAGE_<pkg>` 状态。

### `forbidden package enabled`

源码默认包或依赖带入了禁止包。用 `Config-<device>.txt` 搜索，再在机型 config
里显式关闭；如果是合理依赖，调整 `FORBIDDEN_PACKAGES`。

### `make download failed`

网络抖动或上游文件 404。脚本会重试 3 次并清理 0 字节文件。仍失败时看
`build.log` 里具体 URL。

### 编译失败但日志里没有明显错误

脚本会解析 `ERROR: <subdir> failed to build`，单独用 `V=s` 重跑该子目录。
看 `build.log` 末尾的 `candidate error lines` 和 `V=s` 输出。

### 缓存命中但工具链仍重编

检查：

- `staging_dir/toolchain-*/aarch64-openwrt-linux-musl/include/stdio.h` 是否存在
- `staging_dir/toolchain-*/info.mk` 的 `GCC_VERSION` 是否为 `unknown`
- `tmp/.build` 是否写入

仍异常时用 `ignore_cache=true` 跑一次。

### `libgcc1-unknown-r5.apk` / invalid version

工具链 `info.mk` 的 `GCC_VERSION=unknown`。`wf-config.sh` 会从 `.config` 的
`CONFIG_GCC_VERSION` 修正；如果仍出现，确认缓存是否被旧版本脚本写入。

### Release 上传失败

- 缓存备份超过 2 GiB：脚本会跳过并 warning，不影响固件。
- 权限不足：workflow 需要 `contents: write`。
- 同名 tag 已存在：换一次运行或删除旧 release。

### 6 小时超时

- 先跑 `warm-cache.yml` 预热工具链。
- 单机型跑，不要 `all`。
- 确认 `use_ccache` 是否需要开启。

### packages feed 子模块不是我的 fork

`rtl9617c-packages` 的子模块地址在它自己的 `.gitmodules`。在 packages fork 里
改 `.gitmodules` 并提交，构建时 `feeds update` 会按新地址拉取。

## 本地复现

```bash
# 只解析矩阵
GITHUB_WORKSPACE="$PWD" GITHUB_OUTPUT=/tmp/out \
INPUT_SOURCE=fork INPUT_SOURCE_REF=master INPUT_DEVICE=all \
bash scripts/wf-resolve.sh

# 语法检查
for f in scripts/*.sh; do bash -n "$f"; done
```
