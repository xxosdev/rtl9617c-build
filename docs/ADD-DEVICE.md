# 新增机型

以新增 `my-device` 为例。

## 1. 确认源码支持

在源码仓库的 `target/linux/rtl9617c/image/Makefile` 里找到：

```make
define Device/my_device_profile
  ...
endef
TARGET_DEVICES += my_device_profile
```

记下：

- `PROFILE`：`my_device_profile`
- `DTS`：`rtl9617c-my-device`（对应 `target/linux/rtl9617c/dts/<DTS>.dts`）
- `DEVICE_PACKAGES`：机型默认包

## 2. 新建 devices/my-device.conf

```bash
DEVICE_ID=my-device
DEVICE_LABEL="Vendor Model 2.5G"
PROFILE=my_device_profile
FIRMWARE_NAME=my_device_profile
TARGET=rtl9617c
SUBTARGET=generic
DTS=rtl9617c-my-device
IMAGE=sysupgrade.itb
GROUPS="my-group all"
# 可选：同家族共享配置
COMMON_CONFIG=configs/devices/my-family-common.config

KEY_PACKAGES="fitblk rtl9617c-pon-control luci-app-rtl9617c-pon luci-app-rtl9617c-qos-v2 luci-app-rtl9617c-pe rtl9617c-pe-offload"

FORBIDDEN_PACKAGES="luci-app-rtl9617c-qos uboot-envtools"
```

- `GROUPS` 用于 workflow 的分组选择。
- `FIRMWARE_NAME` 用于固件文件名（`<FIRMWARE_NAME>-<YYYYMMDD>-sysupgrade.itb`），通常等于 `PROFILE`；同一机型有多个硬件变体时可单独调整。
- `COMMON_CONFIG` 可选，指向家族共享 config；`wf-config.sh` 会在机型 config 之前追加它。
- `KEY_PACKAGES` 是编译前必须 `=y` 的机型专属包；公共包清单在
  `configs/key-packages.conf`，不用重复写。
- `FORBIDDEN_PACKAGES` 是镜像里不能出现的包。无 WiFi 机型可加
  `kmod-mac80211 kmod-cfg80211 wpad-mbedtls` 等；无 USB 机型可加
  `kmod-usb-net kmod-usb-net-cdc-ether kmod-usb-net-cdc-ncm kmod-usb-net-rndis`。

## 3. 新建 configs/devices/my-device.config

只写机型差异，例如：

```text
CONFIG_PACKAGE_kmod-rtl9617c-fxs=y
CONFIG_PACKAGE_luci-app-rtl9617c-fxs=y
```

不需要写 `CONFIG_TARGET_*`，脚本会生成。

## 4. 可选：机型资产

```text
boards/my-device/
  files/           rootfs overlay
  patches/         源码补丁
  hooks/           阶段钩子
```

## 5. 验证

先跑：

```text
mode=validate
device=my-device
```

检查 artifact 里的：

- `Config-my-device.txt`
- `defconfig.log`
- `targetinfo.txt`

确认 profile、关键包、DEVICE_PACKAGES 闭包都通过，再跑 `mode=firmware`。

## 6. 常见问题

**profile 不存在**
`PROFILE` 与源码 image Makefile 不一致。注意大小写和下划线。

**DTS 不存在**
`DTS` 与 `target/linux/rtl9617c/dts/<DTS>.dts` 不一致。

**关键包没启用**
feed 里没有该包，或依赖不满足被 defconfig 降级。看 `defconfig.log` 里的
`WARNING` / `ERROR`。

**禁止包出现**
通常是源码默认包或某个依赖带进来的。用 `Config-my-device.txt` 搜索该包，
再在机型 config 里显式关闭，或调整 `FORBIDDEN_PACKAGES`。
