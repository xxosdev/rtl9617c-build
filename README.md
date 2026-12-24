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
| 天邑 TYFZA1 2.5G | `tyfza1` | `tianyi_tyfza1_2p5g` | **主力机型**，Wi-Fi 6 WFO + FXS + FTTR |
| 天邑 TYFZA1 4GE | `tyfza1-4ge` | `tianyi_tyfza1_4ge` | Wi-Fi 6 WFO + FXS + FTTR |
| 天邑 TYFZA1 2.5G ASIC | `tyfza1-2p5g-asic` | `tianyi_tyfza1_2p5g_asic` | Wi-Fi 6 WFO + FXS + FTTR |
| 天邑 TYFZA1 4GE ASIC | `tyfza1-4ge-asic` | `tianyi_tyfza1_4ge_asic` | Wi-Fi 6 WFO + FXS + FTTR |
| 友华 PT1570-H10-CU 2.5G | `pt1570-h10-cu` | `youhua_pt1570_h10_cu_2p5g` | Wi-Fi + FXS（联通变体） |
| 友华 PT1570-H10-CT 2.5G | `pt1570-h10-ct` | `youhua_pt1570_h10_ct_2p5g` | Wi-Fi + FXS（电信变体） |
| 友华 PT1570-R10 4GE | `pt1570-r10` | `youhua_pt1570_r10_4ge` | Wi-Fi，无 FXS |
| 天邑 TYFCA1 2.5G | `tyfca1-2p5g` | `tianyi_tyfca1_2p5g` | Wi-Fi；无 FXS/FTTR/USB |
| 友华 PT1500-H10 2.5G | `pt1500-h10` | `youhua_pt1500_h10_2p5g` | 无 Wi-Fi，带 FXS 电话口 |
| 友华 PT1500-H01 2.5G | `pt1500-h01` | `youhua_pt1500_h01_2p5g` | 无 Wi-Fi，无电话口 |

PT1570-H10 分为 CU / CT 两个硬件变体，两个都带 Wi-Fi + FXS；PT1500-H10 / H01 是另一款无 Wi-Fi 机型。

TYFZA1 四个变体默认包含 FTTR 组件：`openwrt-fttr`、`luci-app-fttr`、`luci-i18n-fttr-zh-cn`、`kmod-tyfza1-cane-fpga`，以及 `autocore`、`squashfs-tools-unsquashfs`。

分组：`pt1500` = H10 + H01，`pt1570` = H10-CU + H10-CT + R10，`pt1570-h10` = H10-CU + H10-CT，`tyfza1-family` = 四个 TYFZA1 变体，`tyfca1` = TYFCA1，`wifi` = 所有带 WiFi 的机型，`fxs` = 所有带 FXS 的机型，`all` = 全部 10 款。

USB 网络共享（Android RNDIS / CDC-ECM / CDC-NCM）只加到有 USB host 的机型：PT1570-H10-CU、PT1570-H10-CT、PT1570-R10 和四个 TYFZA1。PT1500 / TYFCA1 没有 USB 节点，不添加。

同一批 USB 机型还加了 USB 存储内核驱动：`kmod-usb-storage`、`kmod-usb-storage-uas`、`kmod-fs-ext4`、`kmod-fs-exfat`、`kmod-fs-ntfs3`、`kmod-fs-vfat`、`kmod-nls-utf8`、`kmod-nls-cp437`、`kmod-nls-iso8859-1`，以及 `block-mount`（挂载点/开机/热插拔挂载管理）。不含格式化/修复工具（需要时自行用 `extra_packages` 加）。

## 快速开始

1. Fork 本仓库。
2. 打开 **Actions**，启用 workflow。
3. 选择 **Build RTL9617C Firmware** → **Run workflow**。
4. 第一次建议先跑 `mode=validate`，确认配置无误。
5. 再跑 `mode=firmware`，完成后在 **Artifacts** 或 **Releases** 下载固件。

首次编译没有工具链缓存，通常需要 2 小时以上；之后命中缓存会快很多。

> 全量机型第一次冷编译时，每个 job 会同时冷编工具链。建议先跑一次
> **Warm Build Cache**（`mode=toolchain`），再跑 firmware，可省 1~2 小时。

## 输入参数

| 参数 | 说明 | 默认 |
|---|---|---|
| `source` | `fork` / `upstream` / `custom` | `fork` |
| `source_repo` | `source=custom` 时的 `owner/repo` | 空 |
| `source_ref` | 分支 / Tag / SHA | `master` |
| `packages_source` | `fork` / `upstream` / `source-default` / `custom` | `fork` |
| `packages_repo` | `packages_source=custom` 时的 `owner/repo` | 空 |
| `device` | `all` / 分组 / 单机型 / 逗号组合 | `all` |
| `mode` | `firmware` / `validate` / `toolchain` | `firmware` |
| `plugins_mode` | `manifest` / `none` | `manifest` |
| `extra_packages` | 额外包，空格分隔；`-pkg` 表示关闭 | 空 |
| `ignore_cache` | 忽略缓存强制重编 | `false` |
| `release_backup` | 工具链缓存备份到 Release | `true` |
| `upload_release` | 发布固件到 Release | `true` |
| `use_ccache` | 启用 ccache 缓存 | `false` |
| `ssh` | 开启 SSH 调试（仅仓库所有者） | `false` |

`device` 示例：`all`（默认）、`tyfza1`（主力机型）、`tyfza1-family`、`tyfca1-2p5g`、`pt1570`、`pt1570-h10`、`wifi`、`fxs`、`pt1500-h10,tyfza1`。

## 产物命名

固件文件名带型号（`FIRMWARE_NAME`，默认等于源码 profile）和编译日期：

```text
<FIRMWARE_NAME>-<YYYYMMDD>-sysupgrade.itb
```

例如 `tianyi_tyfza1_2p5g-20261205-sysupgrade.itb`、
`youhua_pt1500_h10_2p5g-20261205-sysupgrade.itb`。

LuCI 概览页的 Firmware Version 会追加构建标识：

```text
ImmortalWrt SNAPSHOT r0-683c49d / LuCI (HEAD detached at 6839c87) branch 26.328.10257~r10-35732 Build 2026.12.22-683c49d by Xx
```

格式是 `Build <YYYY.MM.DD>-<源码 commit 前 7 位> by Xx`，日期按 Asia/Shanghai 计算，由 `hooks/post-feeds/10-build-version.sh` 修改 LuCI 的 `status/include/10_system.js` 前端注入；`Xx` 为纯文本。

Release 页面的信息表包含 `Source Commit`、`Packages`、`Packages Commit`。每次 firmware 构建还会在 `bundle` job 里把所有机型的固件打成一个 `firmware-all-<run_id>.zip`：既上传为 Artifact，也会发布一个 `all-...` Release（`upload_release=true` 时），里面按机型分目录。

## tyfza1 四个变体

上游现在有 4 个 TYFZA1 profile：

- `tyfza1` / `tianyi_tyfza1_2p5g`
- `tyfza1-4ge` / `tianyi_tyfza1_4ge`
- `tyfza1-2p5g-asic` / `tianyi_tyfza1_2p5g_asic`
- `tyfza1-4ge-asic` / `tianyi_tyfza1_4ge_asic`

共享包放在 `configs/devices/tyfza1-common.config`（WiFi + FXS + FTTR），各变体通过 `devices/<id>.conf` 里的 `COMMON_CONFIG` 引入。

- `device=tyfza1` 只选 2.5G；`device=tyfza1-family` 选全部 4 个；`device=all` 选 10 款。
- 以后上游再加变体：加 `devices/tyfza1-xxx.conf` + `configs/devices/tyfza1-xxx.config`，`COMMON_CONFIG` 指共享配置即可，不改 workflow。

TYFCA1 是独立的 WiFi-only 机型，共享包在 `configs/devices/tyfca1-common.config`，没有 FXS/FTTR/USB。

详细步骤见 [`docs/VARIANTS.md`](docs/VARIANTS.md)。

## 插件

默认启用：

- **PassWall2**：只编译 LuCI 壳子，不编译 Go 核心。构建时下载官方 arm64 二进制：
  - Xray `v26.11.9` → `/usr/bin/xray`
  - Geoview `0.2.9` → `/usr/bin/geoview`
  - `geoip.dat` / `geosite.dat` → `/usr/share/v2ray/`
- **EasyTier**：`luci-app-easytier` 壳子 + `easytier-noweb` 核心，版本固定 `2.7.0`。
  - 核心包本身下载官方 `easytier-linux-aarch64-v2.7.0.zip`，不编译 Rust。
- **ddns-go**：`ddns-go` 核心（Go 源码编译，6.17.1）+ `luci-app-ddns-go` 壳子。
- **Lumen**：`luci-app-lumen`，纯 C 边缘网关（DDNS / ACME / 反代 / 端口转发）。
- **XxStyle**：四件套 `luci-theme-xxstyle`、`luci-app-xxstyle`、`xxstyle-data`、`xxstyle-stun`。
  - 首次启动会把默认 LuCI 主题切到 XxStyle；只强制一次，之后手动切换的主题会保留。
- **ZMesh**：全机型启用（无 Wi-Fi 机型也可作为纯主控），协议源码不做本地修改。
  - 包：`zmeshd`、`zmeshd-ir`、`zmesh-ctl`、`luci-app-zmesh`、`zmesh-agent`，依赖 `ip-bridge`、`rpcd-mod-ucode`。
  - `xxosdev/zmesh` 固定 `4a84313c87c1f824418e927561188ee29e909e30`，`xxosdev/zmesh-agent` 固定 `aa90ef09e730b22ee92ce7ad6ee6135744c1143c`。
  - 默认 `/etc/config/zmesh`：`enabled '0'`、`mobility_domain '5878'`、`mesh_id 'XxMesh-11S-BACKHAUL'`。
  - `CONFIG_ZMESH_BUILD_FULL=y` 内置 8 个协议模块（`easymesh`、`tplink_tpds`、`zte_oem`、`zml2`、`zmesh_ext`、`owrt_ubus`、`aimesh`、`xxeasymesh`）；`zmesh-ctl` 实际路径为 `/usr/bin/zmesh-ctl`。

版本在 `plugins/luci-app-passwall2.sh`、`plugins/easytier-noweb.sh` 和 `plugins/plugins.conf` 里固定。PassWall2 的透明代理依赖（`dnsmasq-full`、`chinadns-ng`、`ipset` 等）没有自动选中；需要时用 `extra_packages` 加。

常用网络/共享包默认已开：`miniupnpd` + `luci-app-upnp`、`samba4-server` + `luci-app-samba4` + `wsdd2`、`pbr` + `luci-app-pbr`、`ttyd` + `luci-app-ttyd`、`vlmcsd` + `luci-app-vlmcsd`、`etherwake` + `luci-app-wol`、`luci-proto-wireguard`、`luci-proto-gre`、`kmod-gre` / `kmod-gre6`、`kmod-nft-queue`、`luci-app-filemanager`、`kmod-sched-bpf` / `kmod-veth`（honk 内核依赖）、内核 BTF（`CONFIG_KERNEL_DEBUG_INFO` / `CONFIG_KERNEL_DEBUG_INFO_BTF`，honk eBPF CO-RE 依赖）。

RTL9617C 业务插件默认已开：

- `luci-app-rtl9617c-iptv-v2`：IPTV v2 融合控制中心，依赖自动带入 `rtl9617c-iptv-msd`、`rtl9617c-iptv-m2u-joiner`、`rtp2httpd`、`msd_lite`、`udpxy`、`omcproxy`。
- `luci-app-rtl9617c-multiwan`：多宽带业务总控、端口/VLAN 绑定与策略分流，依赖自动带入 `kmod-macvlan`。
- 两个插件的中文包是包内手写的，不走 `luci.mk` 的 `LUCI_LANG_zh_Hans` 默认规则，因此显式写了 `luci-i18n-*-zh-cn`。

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
  key-packages.conf      公共关键包断言清单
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
- 家族共享包：`configs/devices/<family>-common.config`，由 `devices/<id>.conf` 的 `COMMON_CONFIG` 引入
- 机型包：`configs/devices/<id>.config`
- 一次性加包：workflow 输入 `extra_packages`
- 不要手写 `CONFIG_TARGET_DEVICE_*`，它由 `devices/<id>.conf` 自动生成

配置流程是：公共 config → 家族共享 config → 机型 config → 生成单机型选择 → `make defconfig`
→ 再追加 → 再 `defconfig` → 断言 profile、关键包、DEVICE_PACKAGES 闭包、禁止包。
`make defconfig` 静默丢包会在这里直接失败，不会等到打包阶段。

## 加机型

1. 新建 `devices/<id>.conf`，参考现有文件填 `PROFILE`、`FIRMWARE_NAME`、`DTS`、`KEY_PACKAGES` 等。
2. 新建 `configs/devices/<id>.config`，写机型专属包；同家族可复用 `COMMON_CONFIG`。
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

**中文语言包要手动写吗？**
标准 LuCI app 的 `luci-i18n-<app>-zh-cn` 是 `HIDDEN` 包，定义里带
`DEFAULT:=LUCI_LANG_zh_Hans` 且依赖对应 app。我们已经全局开了
`CONFIG_LUCI_LANG_zh_Hans=y`，所以 app 被选中时中文包会默认装上。
`configs/common.config` 里仍显式写了 `luci-i18n-samba4-zh-cn`、
`luci-i18n-upnp-zh-cn`、`luci-i18n-ddns-go-zh-cn`，只是为了 manifest 校验稳定。

**新增公共包后怎么保证没被 defconfig 丢掉？**
公共包清单在 `configs/key-packages.conf`，`wf-config.sh` 会逐项断言
`CONFIG_PACKAGE_<pkg>=y`，`wf-verify.sh` 还会检查镜像 manifest。机型专属包继续写在
`devices/<id>.conf` 的 `KEY_PACKAGES`。

**编译超时？**
先用 `warm-cache.yml` 预热，再单机型跑。全量机型并行时每个 job 都有独立 runner。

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
