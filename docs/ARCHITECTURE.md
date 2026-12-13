# 架构说明

## 1. 目标

把“源码选择、机型差异、插件、缓存、校验、发布”拆成独立层，新增机型或插件时
只改数据文件，不改 workflow。

## 2. 分层

```text
devices/<id>.conf        机型元数据（唯一事实来源）
configs/common.config    公共 diffconfig
configs/key-packages.conf 公共关键包断言清单
configs/devices/<id>.config  机型 diffconfig
boards/<id>/             机型专属 files / patches / hooks
files/common/            公共 rootfs overlay
patches/common/          公共源码补丁
plugins/plugins.conf     插件清单
hooks/<phase>/           公共钩子
scripts/                 流程实现
```

`devices/<id>.conf` 同时驱动：

- workflow matrix
- `CONFIG_TARGET_<target>_<subtarget>_DEVICE_<profile>=y`
- 关键包 / 禁止包断言
- 发布标签与机型说明

## 3. 构建流程

```text
resolve
  ├─ 解析 source / packages / device 选择
  ├─ 读取 devices/*.conf
  └─ 输出 matrix JSON

build (per device)
  1. checkout
  2. 释放磁盘 + 安装依赖 + 8G swap
  3. clone 源码，记录 commit
  4. 计算缓存 key
  5. restore 工具链 / dl / ccache
  6. cache prepare（mtime、stamp、musl 头）
  7. pre-feeds hooks
  8. 应用 patches
  9. feeds update/install
 10. 插件 + 本地包
 11. rootfs overlay
 12. post-feeds hooks
 13. 写 .config → defconfig ×2 → 断言
 14. post-config hooks
 15. 工具链编译（缓存未命中时）
 16. 保存 early 缓存
 17. make download → make
 18. 镜像校验
 19. post-build hooks
 20. 保存 full 缓存 + Release 备份
 21. artifact / Release
```

## 4. 配置顺序

空 `.config` 直接 `defconfig` 会选中默认 target（例如 `mediatek/filogic`），
把无关包写成显式选择，后续切到 `rtl9617c` 时会互相覆盖。因此顺序固定为：

1. `rm -f .config`
2. 追加 `configs/common.config`
3. 追加家族共享配置 `COMMON_CONFIG`（可选）
4. 追加 `configs/devices/<id>.config`
5. 追加生成的单机型选择
6. `make defconfig`
7. 再追加 2-5
8. `make defconfig`
9. 断言 profile / 关键包 / 禁止包 / DEVICE_PACKAGES 闭包
   - 关键包 = `configs/key-packages.conf` 的公共清单 + `devices/<id>.conf` 的
     `KEY_PACKAGES`
10. 可选 `extra_packages` + `defconfig`

## 5. 缓存

### Key

- 工具链：`rtl9617c-tc-v1-<source>-<branch>-<commit12>`
- dl：`rtl9617c-dl-v1-<source>-<branch>-<week>`
- ccache：`rtl9617c-cc-v1-<source>-<branch>-<commit12>-<config12>`

源码仓库和分支进入 key，避免 fork/上游互相污染。工具链在同一 commit 下被所有
机型共享。

### 恢复与保存

- restore 使用前缀回退：`restore-keys: <prefix>`。
- 工具链编完立即保存 `-early`。
- 完整编译成功后保存精确 key。
- ccache 默认关闭，避免挤占 10 GB 配额。

### 假命中修复

`wf-cache.sh prepare` 做四件事：

1. 把源码 mtime 调到 2020，让缓存里的 stamp 更新。
2. touch `build_dir` / `staging_dir` 里的 stamp 文件。
3. 写 `tmp/.build`。
4. 如果工具链缓存缺 `stdio.h`，删掉工具链目录重建。

`wf-cache.sh fix-info` 在 defconfig 后用 `.config` 的 `CONFIG_GCC_VERSION`
修正 `toolchain/info.mk`，避免 `libgcc1-unknown-r5.apk`。

### 备份与维护

- `cache-backup` Release：`.tar.zst`，每族只留最新，超过 2 GiB 跳过。
- `restore-backup`：actions/cache 未命中时，从 `cache-backup` 下载并解压。
- `warm-cache.yml`：`mode=toolchain` 预热。
- `cache-keepalive.yml`：每 3 天 restore 最新 key。
- `cache-clean.yml`：每周 rollover，手动支持 prefix / all / runs。

## 6. 插件

`plugins/plugins.conf` 每行：

```text
name|repo|branch|subdir|enabled|devices
```

脚本会：

1. 过滤 `enabled` 和 `devices`。
2. clone 到临时目录。
3. 复制仓库根或 `subdir` 到 `package/custom/<name>`。
4. 校验 `Makefile` 存在。
5. 如果存在 `plugins/<name>.sh`，执行它做特殊修补。

本地 `packages/*` 始终复制，适合放自维护包。

## 7. 校验

编译前：

- profile 存在
- 关键包 `=y`（公共 `configs/key-packages.conf` + 机型 `KEY_PACKAGES`）
- 禁止包不存在
- `Target-Profile-Packages` 闭包

编译后：

- 镜像存在且非空
- `sha256sums`
- manifest 包含关键包、不包含禁止包
- rootfs 包含 overlay 文件
- rootfs 包含内核模块

`mode=validate` 只跑编译前部分，并上传 `.config`、`defconfig.log`、
`targetinfo`、`packageinfo`。

## 8. 发布

- Tag：`<device>-<source>-<YYYYMMDD-HHMMSS>`
- 固件文件：`<FIRMWARE_NAME>-<YYYYMMDD>-sysupgrade.itb`
- 资产：`*.itb`、`*.manifest`、`sha256sums` 等
- 正文：机型、profile、源码、commit、编译时间、SHA256、刷机提醒
- 每个机型保留最近 10 个 release
- Artifact 保留 14 天
