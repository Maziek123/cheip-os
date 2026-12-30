# Lenovo Tab M10 HD (`lenovo-tbx505f`)

SDM429 (Snapdragon 429) tablet: 2 GB RAM, Adreno 504, 800×1280 IPS, Wi-Fi only.
The LTE sibling **TB-X505X** shares the board, so both use the mainline device
tree `qcom/sdm429-lenovo-tbx505x`.

## Status

`port`, nothing proven yet: Cheip OS has not booted on this tablet. `device.json`
lists no `works` for that reason. What *is* known comes from the generic
[qcom-msm89x7](https://wiki.nura.eco/wiki/Qualcomm_MSM89x7_(qcom-msm89x7))
postmarketOS port, which reports USB networking, eMMC, microSD, touch, Wi-Fi and
Bluetooth working, the screen working only through `simple-framebuffer` (no
brightness), and GPU, audio, battery, camera and GPS broken.

## How it boots

`fastboot flash dtbo dtbo-lenovo-tbx505x.img`
([dtbo-lk2nd releases](https://github.com/barni2000/dtbo-lk2nd/releases/)) puts
lk2nd 23.1 where the stock bootloader loads it. lk2nd is a **hard dependency**:
it selects the panel and passes the device tree to the kernel, so without it the
tablet boots to a black screen. lk2nd then boots the Android boot image in the
`boot` slot and offers fastboot, which is how the system reaches userdata.

Fastboot is **Volume Down + Power**; recovery is Volume Up + Power.

## What is here

- `device.json`, `install.json` — metadata and the installer's steps.
- `device-lenovo-tbx505f/` — the device package: its own `deviceinfo` (board DTB,
  boot image to `boot`, system to `userdata`) and `modules-initfs`.
- `pmaports/` — `linux-postmarketos-qcom-msm89x7` 7.1.3-r1 with its kernel
  config, plus `soc-qcom-msm89x7` and `firmware-qcom-msm89x7`, vendored from the
  [Nura pmaports fork](https://gitlab.nura.eco/nura/pmaports) so the build does
  not need that fork. No vendor binaries.
- `build/prepare-aports.sh` — copies the four packages into the aports tree.
- `build.sh` — runs it, prefetches the pinned kernel tarball and builds both
  packages. The *Port images* workflow calls it, so **no Linux machine is needed
  to build this port**.
- `kernel/` — empty until bring-up needs patches.

## Boot path, as read out of lk2nd 23.1

Verified against the lk2nd sources rather than guessed, because the stock `boot`
partition turned out to be useless as a reference: it holds no `ANDROID!` header,
no gzip stream and no QCDT page in its first 9 MB, so there are no vendor boot
parameters to copy.

- The kernel DTB must reach Linux somehow. `linux-postmarketos-qcom-msm89x7`
  installs the board DTB as a separate `/boot/dtbs/qcom/*.dtb` and has no
  `CONFIG_BUILD_ARM64_APPENDED_DTB_IMAGE`, so the `Image` alone carries none.
  In the Android boot image path lk2nd reads the appended-DTB pointer at
  `Image + 0x2C` (`platform/msm_shared/include/dev_tree.h`) and otherwise fails
  outright with `dtb not found` (`app/aboot/aboot.c`). Hence
  `append_dtb="true"`, plus `generate_extlinux_config` as a second route: lk2nd
  also looks for `/extlinux/extlinux.conf` on the boot partition (at a 512 KiB
  offset) and finds the DTB through `lk2nd,dtb-files = "sdm429-lenovo-tbx505x"`,
  which is what the generic Nura port relies on.
- The `deviceinfo_flash_offset_*` values are **ignored by the bootloader**:
  `project/msm8952.mk` sets `ABOOT_IGNORE_BOOT_HEADER_ADDRS=1`, and lk2nd then
  forces kernel to `DDR_START+0x8000` (adjusted by the arm64 `text_offset`),
  tags to `+0x3400000` and ramdisk to `+0x3600000`. They are kept for
  boot-deploy and boot.img tooling only, so a wrong value there is not a
  black-screen risk.
- `dtbo.img` on the device is a real DTBO table — its first word is
  `0xD7B7AB1E`, which is lk2nd's `DTBO_TABLE_MAGIC`. `Documentation/devices.md`
  lists this tablet as "requires flashing minimal DTBO overlay", and the flashed
  `lk2nd:version: 23.1` plus `lk2nd:panel:qcom,mdss_dsi_boe_icnl9706_800p_video`
  confirm the shim is in place and the panel is driven by the bootloader.

Still unconfirmed on hardware: whether lk2nd prefers the boot.img or the
extlinux config when both are present, and the RNDIS function name in the
cmdline that lk2nd assembles.

## Known unknowns

Bring-up order after the first boot: panel driver for the BOE ICNL9706 (then
brightness) → GPU (freedreno a3xx) → battery gauge → audio → camera.
