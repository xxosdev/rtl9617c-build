# 机型变体：tyfza1 2.5G / 全千兆

当前仓库的 `tyfza1` 对应 **2.5G** 版本：

```text
DEVICE_ID=tyfza1
PROFILE=tianyi_tyfza1_2p5g
FIRMWARE_NAME=tianyi_tyfza1_2p5g
```

上游的全千兆版本还在开发，可能出现两种形态。下面分别处理，都不需要改 workflow 或脚本。

## 情况 A：上游新增一个 profile

例如上游新增 `tianyi_tyfza1_giga`（具体名字以源码 `target/linux/rtl9617c/image/Makefile` 为准）。

新增一个机型目录：

1. `devices/tyfza1-giga.conf`

```bash
DEVICE_ID=tyfza1-giga
DEVICE_LABEL="Tianyi TYFZA1 Gigabit"
PROFILE=tianyi_tyfza1_giga
FIRMWARE_NAME=tianyi_tyfza1_giga
TARGET=rtl9617c
SUBTARGET=generic
DTS=<上游 DTS 名>
IMAGE=sysupgrade.itb
GROUPS="tyfza1-family all"

KEY_PACKAGES="fitblk rtl9617c-pon-control luci-app-rtl9617c-pon luci-app-rtl9617c-qos-v2 luci-app-rtl9617c-pe rtl9617c-pe-offload kmod-rtl9617c-wfo wpad-mbedtls"

FORBIDDEN_PACKAGES="luci-app-rtl9617c-qos uboot-envtools kmod-mt76-core kmod-mt7915e mt7981-wo-firmware kmod-rtl-ax-ap"
```

2. `configs/devices/tyfza1-giga.config`

按上游 profile 的差异写，通常和 `configs/devices/tyfza1.config` 相同；如果全千兆版本没有 WiFi/WFO，就去掉 `wpad-mbedtls`、`kmod-rtw89-*`、`kmod-rtl9617c-wfo`。

3. 可选：`boards/tyfza1-giga/{files,patches,hooks}`

4. 验证：

```text
mode=validate
device=tyfza1-giga
```

5. 编译：

```text
mode=firmware
device=tyfza1-giga
```

产物名会是 `tianyi_tyfza1_giga-<YYYYMMDD>-sysupgrade.itb`。

## 情况 B：上游同一 profile 自动识别

如果上游在 `tianyi_tyfza1_2p5g` 这一个 profile/DTS 里做硬件自动识别，那么**不需要新增机型**，现有 `tyfza1` 构建同时覆盖两种硬件。

如果希望文件名不再写死 2.5G，只改一行：

```bash
# devices/tyfza1.conf
FIRMWARE_NAME=tianyi_tyfza1
```

产物名变成 `tianyi_tyfza1-<YYYYMMDD>-sysupgrade.itb`。`PROFILE` 仍然保持上游的 `tianyi_tyfza1_2p5g`，不影响编译。

## 选择器说明

- `device=tyfza1`：只选当前 2.5G 机型（设备 ID 优先于同名分组）。
- `device=tyfza1-giga`：只选全千兆变体。
- `device=tyfza1-family`：选该分组下所有变体（新增变体时把 `GROUPS` 写成 `tyfza1-family all`）。
- `device=all`：所有机型。

## 命名规则

固件文件名统一为：

```text
<FIRMWARE_NAME>-<YYYYMMDD>-sysupgrade.itb
```

`FIRMWARE_NAME` 在 `devices/<id>.conf` 里显式配置，默认可以等于 `PROFILE`。这样即使上游改 profile 名或做自动识别，也只改一个字段，不影响 workflow。
