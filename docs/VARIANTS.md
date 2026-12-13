# 机型变体：TYFZA1 四个版本

上游 `target/linux/rtl9617c/image/Makefile` 现在有 4 个 TYFZA1 profile：

| Device ID | Profile | DTS | 变体 | WiFi | FXS |
|---|---|---|---|---|---|
| `tyfza1` | `tianyi_tyfza1_2p5g` | `rtl9617c-tianyi-tyfza1-2p5g` | 2.5G | ✅ | ✅ |
| `tyfza1-4ge` | `tianyi_tyfza1_4ge` | `rtl9617c-tianyi-tyfza1-4ge` | 4GE | ✅ | ✅ |
| `tyfza1-2p5g-asic` | `tianyi_tyfza1_2p5g_asic` | `rtl9617c-tianyi-tyfza1-2p5g-asic` | 2.5G ASIC | ✅ | ✅ |
| `tyfza1-4ge-asic` | `tianyi_tyfza1_4ge_asic` | `rtl9617c-tianyi-tyfza1-4ge-asic` | 4GE ASIC | ✅ | ✅ |

四个变体共用：

```text
configs/devices/tyfza1-common.config
```

内容包含 WiFi（`wpad-mbedtls`、`kmod-rtw89-*`、`kmod-rtl9617c-wfo`）、FXS LuCI、FTTR/FPGA。各变体的 `devices/tyfza1*.conf` 通过：

```bash
COMMON_CONFIG=configs/devices/tyfza1-common.config
```

引入共享配置。

## 选择器

- `device=tyfza1`：只选 2.5G（设备 ID 优先于同名分组）。
- `device=tyfza1-4ge` / `tyfza1-2p5g-asic` / `tyfza1-4ge-asic`：单个变体。
- `device=tyfza1-family`：四个 TYFZA1 变体全选。
- `device=all`：9 款机型全选（含 TYFCA1）。

## TYFCA1 2.5G

上游新增 `tianyi_tyfca1_2p5g`，是独立的 WiFi-only 机型：

- Device ID：`tyfca1-2p5g`
- 共享配置：`configs/devices/tyfca1-common.config`
- 无 FXS、无 FTTR/FPGA、无 USB
- `GROUPS="tyfca1 wifi all"`

`configs/devices/tyfca1-2p5g.config` 只保留注释；上游 `DEVICE_PACKAGES` 已经带
`RTL9617C_COMMON_PACKAGES + RTL9617C_WIFI_PACKAGES`。

## 新增一个变体

如果上游再加 profile（例如 `tianyi_tyfza1_xxx`）：

1. 新建 `devices/tyfza1-xxx.conf`：

```bash
DEVICE_ID=tyfza1-xxx
DEVICE_LABEL="Tianyi TYFZA1 XXX"
PROFILE=tianyi_tyfza1_xxx
FIRMWARE_NAME=tianyi_tyfza1_xxx
TARGET=rtl9617c
SUBTARGET=generic
DTS=rtl9617c-tianyi-tyfza1-xxx
IMAGE=sysupgrade.itb
GROUPS="tyfza1-family wifi fxs all"
COMMON_CONFIG=configs/devices/tyfza1-common.config
KEY_PACKAGES="<参考现有 tyfza1-4ge.conf>"
FORBIDDEN_PACKAGES="luci-app-rtl9617c-qos uboot-envtools kmod-mt76-core kmod-mt7915e mt7981-wo-firmware kmod-rtl-ax-ap"
```

2. 新建 `configs/devices/tyfza1-xxx.config`，只写和共享配置不同的部分（通常为空）。

3. 可选：`boards/tyfza1-xxx/{files,patches,hooks}`。

4. 验证：

```text
mode=validate
device=tyfza1-xxx
```

5. 编译：

```text
mode=firmware
device=tyfza1-xxx
```

不需要改 workflow 或脚本。产物名是 `tianyi_tyfza1_xxx-<YYYYMMDD>-sysupgrade.itb`。

## 如果上游改成同一 profile 自动识别

如果上游把多个硬件合并回一个 profile/DTS，做运行时自动识别，那么不需要新增机型；保留一个 `devices/tyfza1.conf` 即可。如果希望文件名不写死某个变体，把 `FIRMWARE_NAME` 改成家族名：

```bash
FIRMWARE_NAME=tianyi_tyfza1
```

`PROFILE` 保持上游值，不影响编译。

## 命名规则

```text
<FIRMWARE_NAME>-<YYYYMMDD>-sysupgrade.itb
```

`FIRMWARE_NAME` 在 `devices/<id>.conf` 显式配置，通常等于 `PROFILE`。这样上游改 profile 名或合并变体时，只改一个字段。
