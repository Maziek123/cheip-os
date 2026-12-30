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

## Known unknowns

The generic Nura port boots through an extlinux boot filesystem; this folder
instead generates an Android boot image, because that is what Cheip OS's image
pipeline exports and what the other Qualcomm ports do. The `boot` image offsets
are the usual MSM89x7 ones and have **not been confirmed on hardware** — they are
the first thing to look at if the tablet boots to a black screen or does not boot
at all. Reading them off a working boot image, or switching the deviceinfo to
`generate_extlinux_config`, is the fallback.

Bring-up order after the first boot: panel driver for the BOE ICNL9706 (then
brightness) → GPU (freedreno a3xx) → battery gauge → audio → camera.
