# RTL9617C Build

用 GitHub Actions 编译 Realtek RTL9617C (Taurus) 的 ImmortalWrt 固件。

- **多机型**：每个机型独立 job，失败隔离，共享工具链缓存。
- **双源码**：`xxosdev` fork / `crysister` 上游，也支持自定义仓库。
- **双 feed**：`xxosdev` / `crysister` / 源码默认 / 自定义。
- **三层缓存**：工具链 + dl + 可选 ccache，Release 兜底，自动保活与轮换。
- **配置分层**：公共 config + 机型 config + 机型元数据，新增机型不改 workflow。
- **可扩展**：插件清单、hooks、patches、rootfs overlay、本地 packages。
- **先验证再编译**：`mode=validate` 只跑配置和断言，不浪费 runner 时间。

## 支持机型

| 机型 | Device ID | Profile | 说明 |
|---|---|---|---|
| 天邑 TYFZA1 2.5G | `tyfza1` | `tianyi_tyfza1_2p5g` | **默认主用**，Wi-Fi 6 WFO，含 FTTR/Cane FPGA |
| 友华 PT1500-H10 2.5G | `pt1500-h10` | `youhua_pt1500_h10_2p5g` | 带 FXS 电话口 |
| 友华 PT1500-H01 2.5G | `pt1500-h01` | `youhua_pt1500_h01_2p5g` | 无电话口 |

tyfza1 默认包含 FTTR 组件：`openwrt-fttr`、`luci-app-fttr`、`luci-i18n-fttr-zh-cn`、`kmod-tyfza1-cane-fpga`，以及 `autocore`、`squashfs-tools-unsquashfs`。

分组：`pt1500` = H10 + H01，`tyfza1-family` = TYFZA1 所有变体，`all` = 全部。

## 快速开始

1. Fork 本仓库。
2. 打开 **Actions**，启用 workflow。
3. 选择 **Build RTL9617C Firmware** → **Run workflow**。
4. 第一次建议先跑 `mode=validate`，确认配置无误。
5. 再跑 `mode=firmware`，完成后在 **Artifacts** 或 **Releases** 下载固件。

首次编译没有工具链缓存，通常需要 2 小时以上；之后命中缓存会快很多。

> 全量 3 台第一次冷编译时，3 个 job 会同时冷编工具链。建议先跑一次
> **Warm Build Cache**（`mode=toolchain`），再跑 firmware，可省 1~2 小时。

## 输入参数

| 参数 | 说明 | 默认 |
|---|---|---|
| `source` | `fork` / `upstream` / `custom` | `fork` |
| `source_repo` | `source=custom` 时的 `owner/repo` | 空 |
| `source_ref` | 分支 / Tag / SHA | `master` |
| `packages_source` | `fork` / `upstream` / `source-default` / `custom` | `fork` |
| `packages_repo` | `packages_source=custom` 时的 `owner/repo` | 空 |
| `device` | `all` / 分组 / 单机型 / 逗号组合 | `tyfza1` |
| `mode` | `firmware` / `validate` / `toolchain` | `firmware` |
| `plugins_mode` | `manifest` / `none` | `manifest` |
| `extra_packages` | 额外包，空格分隔；`-pkg` 表示关闭 | 空 |
| `ignore_cache` | 忽略缓存强制重编 | `false` |
| `release_backup` | 工具链缓存备份到 Release | `true` |
| `upload_release` | 发布固件到 Release | `true` |
| `use_ccache` | 启用 ccache 缓存 | `false` |
| `ssh` | 开启 SSH 调试（仅仓库所有者） | `false` |

`device` 示例：`tyfza1`（默认主用）、`all`、`pt1500`、`pt1500-h10`、`pt1500-h10,tyfza1`。

## 产物命名

固件文件名带型号（`FIRMWARE_NAME`，默认等于源码 profile）和编译日期：

```text
<FIRMWARE_NAME>-<YYYYMMDD>-sysupgrade.itb
```

例如 `tianyi_tyfza1_2p5g-20261205-sysupgrade.itb`、
`youhua_pt1500_h10_2p5g-20261205-sysupgrade.itb`。

## tyfza1 双版本

当前 `tyfza1` 是 **2.5G** 版本，profile 为 `tianyi_tyfza1_2p5g`。上游全千兆版本还在开发，处理方式已经预留：

- **上游新增 profile**：新增 `devices/tyfza1-giga.conf` + `configs/devices/tyfza1-giga.config` 即可，不改 workflow。`PROFILE`、`DTS`、`FIRMWARE_NAME` 按上游实际值填。
- **上游同一 profile 自动识别**：保持一个 `devices/tyfza1.conf`，必要时把 `FIRMWARE_NAME` 改成 `tianyi_tyfza1`（家族名），不需要新增机型。
- 当前 `device=tyfza1` 只选 2.5G；要同时编两个变体用 `device=all` 或 `device=tyfza1,tyfza1-giga`。

详细步骤见 [`docs/VARIANTS.md`](docs/VARIANTS.md)。

## 插件

默认启用：

- **PassWall2**：只编译 LuCI 壳子，不编译 Go 核心。构建时下载官方 arm64 二进制：
  - Xray `v26.11.9` → `/usr/bin/xray`
  - Geoview `0.2.9` → `/usr/bin/geoview`
  - `geoip.dat` / `geosite.dat` → `/usr/share/v2ray/`
- **EasyTier**：`luci-app-easytier` 壳子 + `easytier-noweb` 核心，版本固定 `2.7.0`。
  - 核心包本身下载官方 `easytier-linux-aarch64-v2.7.0.zip`，不编译 Rust。

版本在 `plugins/luci-app-passwall2.sh` 和 `plugins/easytier-noweb.sh` 里固定。PassWall2 的透明代理依赖（`dnsmasq-full`、`chinadns-ng`、`ipset` 等）没有自动选中；需要时用 `extra_packages` 加。

> 需要把全量 `.apk` 打包成 zip 时，把 `build.yml` 里 `PACKAGE_ZIP` 改成 `'true'`。

## 目录结构

```text
.github/workflows/
  build.yml              主入口（也可被 warm-cache 调用）
  warm-cache.yml         工具链预热
  cache-keepalive.yml    每 3 天保活缓存
  cache-clean.yml        每周轮换 / 手动清理
configs/
  common.config          公共 diffconfig
  feeds.conf             feed 列表（packages_source != source-default 时使用）
  devices/<id>.config    机型 diffconfig
devices/<id>.conf        机型元数据（profile / DTS / 关键包 / 禁止包）
boards/<id>/             机型专属 files / patches / hooks
files/common/            公共 rootfs overlay
patches/common/          公共源码补丁
packages/                本地包
plugins/plugins.conf     插件清单
hooks/                   公共钩子
scripts/                 共享脚本
docs/                    详细文档
```

## 改配置

- 公共包和全局选项：`configs/common.config`
- 机型包：`configs/devices/<id>.config`
- 一次性加包：workflow 输入 `extra_packages`
- 不要手写 `CONFIG_TARGET_DEVICE_*`，它由 `devices/<id>.conf` 自动生成

配置流程是：公共 config → 机型 config → 生成单机型选择 → `make defconfig`
→ 再追加 → 再 `defconfig` → 断言 profile、关键包、DEVICE_PACKAGES 闭包、禁止包。
`make defconfig` 静默丢包会在这里直接失败，不会等到打包阶段。

## 加机型

1. 新建 `devices/<id>.conf`，参考现有文件填 `PROFILE`、`DTS`、`KEY_PACKAGES` 等。
2. 新建 `configs/devices/<id>.config`，写机型专属包。
3. 可选：在 `boards/<id>/` 放 `files/`、`patches/`、`hooks/`。
4. 跑一次 `mode=validate`，再跑 `mode=firmware`。

不需要改 workflow。详见 [`docs/ADD-DEVICE.md`](docs/ADD-DEVICE.md)。

## 加插件

1. 在 `plugins/plugins.conf` 加一行：
   ```text
   luci-app-lucky|https://github.com/gdy666/luci-app-lucky|main||true|all
   ```
2. 在 `configs/common.config` 或机型 config 里加 `CONFIG_PACKAGE_luci-app-lucky=y`。
3. 需要特殊修补时，加 `plugins/luci-app-lucky.sh`，拉取后自动执行。
4. 跑 `mode=validate` 确认包被选中。

本地包直接放 `packages/<name>/`，会自动复制到 `package/custom/`。

## 自定义脚本

- 改 rootfs 文件：`files/common/` 或 `boards/<id>/files/`
- 改源码：`patches/common/` 或 `boards/<id>/patches/`
- 需要在特定阶段执行逻辑：`hooks/<phase>/` 或 `boards/<id>/hooks/<phase>/`
- 阶段：`pre-feeds`、`post-feeds`、`post-config`、`post-build`

## 缓存

| 缓存 | Key | 说明 |
|---|---|---|
| 工具链 | `rtl9617c-tc-v1-<source>-<branch>-<commit>` | 同 commit 下所有机型共享 |
| dl | `rtl9617c-dl-v1-<source>-<branch>-<week>` | 每周一代 |
| ccache | `rtl9617c-cc-v1-<source>-<branch>-<commit>-<config>` | 默认关闭 |

- 工具链编完先存一份 `-early`，整轮失败也不白跑。
- `cache-backup` Release 保存 `.tar.zst`，防止 7 天未访问被回收；单文件超过 2 GiB 会跳过。
- `warm-cache.yml` 每周一 03:17 UTC 预热工具链，也可手动跑。
- `cache-keepalive.yml` 每 3 天刷新缓存访问时间。
- `cache-clean.yml` 每周一 04:20 UTC 轮换，每族只留最新一代；手动 `mode=all` 会连
  `cache-backup` Release 一起删除，慎用。

## 常见问题

**`make defconfig` 后包被丢掉？**
用 `mode=validate`，看 `Config-<device>.txt` 和 `defconfig.log`。关键包写在
`devices/<id>.conf` 的 `KEY_PACKAGES`，缺失会直接失败。

**缓存命中但工具链还在重编？**
缓存恢复后脚本会调老源码 mtime、touch stamp、修 `toolchain/info.mk` 的
`GCC_VERSION`；缺 musl 头会丢弃工具链缓存重建。仍异常时用 `ignore_cache=true`。

**Release 上传失败？**
先看是不是缓存备份超过 2 GiB；脚本会跳过并告警。固件本身通常远小于限制。

**编译超时？**
先用 `warm-cache.yml` 预热，再单机型跑。全量 3 台并行时每台都有独立 runner。

**packages feed 的子模块不是我的 fork？**
`rtl9617c-packages` 的子模块地址写在它自己的 `.gitmodules` 里。要换成你的
fork，需要在 packages fork 里同步 `.gitmodules`；本仓库只负责切换 feed 仓库地址。

## 上游与致谢

- [ImmortalWrt](https://github.com/immortalwrt/immortalwrt)
- [crysister/rtl9617c-immortalwrt](https://github.com/crysister/rtl9617c-immortalwrt)
- [crysister/rtl9617c-packages](https://github.com/crysister/rtl9617c-packages)
- [lyq1996/rtl9617c-openwrt](https://github.com/lyq1996/rtl9617c-openwrt)

源码与版权归各上游作者所有。

## License

GPL-2.0-only. See [LICENSE](LICENSE).

详细设计见 [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)，排错见
[`docs/TROUBLESHOOTING.md`](docs/TROUBLESHOOTING.md)。
