# Lenovo Tab M10 HD (`lenovo-tbx505f`)

SDM429 (Snapdragon 429) tablet: 2 GB RAM, Adreno 505, 800×1280 IPS, Wi-Fi only.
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

## Screen scale

The panel is 800×1280 and `cheip-session` scales every screen to 360 points
across (`800/360 = 2.2222`), which draws the phone interface 2.2× too big; the
shell calls a device a tablet only from 600 points on the shorter side
(`shell/src/controller.rs`). `device-lenovo-tbx505f/shell.env` sets
`SLINT_SCALE_FACTOR=1.3333` — 600 points across — and the device package
installs it as `/var/lib/cheip/shell.env`, which `cheip-session` sources.

## GPU (Adreno 505)

`pmaports/linux-postmarketos-qcom-msm89x7/0001-arm64-dts-qcom-sdm429-lenovo-tbx505x-enable-the-gpu.patch`
turns the GPU node on. `msm8937.dtsi` leaves `gpu@1c00000` disabled and the board
file never enables it, so the Adreno never probed and nothing bound. Nothing
else has to change: `sdm439.dtsi` already redefines `adreno_smmu` at `1c48000`
(user context only — `sdm429.dtsi` drops the secure one), the clocks and the
OXILI GDSC come from the GCC, and `a530_pm4.fw`/`a530_pfp.fw` are in the image
(`firmware-qcom-adreno-a530`). a505 has no zap shader, so on first use the
driver switches itself out of secure mode with `SECVID_TRUST_CNTL`.

`device-lenovo-tbx505f/cheip-gpu-tbx505f` loads the driver 15 s after the shell
started, once per boot:

```
modprobe msm separate_gpu_kms=1
```

`separate_gpu_kms` gives the GPU a DRM device of its own: `/dev/dri/renderD128`
and a card node with no connectors. Without it `adreno_probe` registers itself
as a component and waits for an MDSS master that never comes — MDSS and both
DSI controllers stay disabled, so the panel keeps running on the framebuffer
lk2nd hands over and a GPU failure cannot black out the screen. `msm` is no
longer in `modules-initfs` for the same reason: the option only counts while
the module is loading. What the attempt found is in `/var/log/cheip-gpu.txt`
(the shell shows it in its diagnostics); a marker in
`/var/lib/cheip/gpu-trying` skips the GPU on the next boot if an attempt ever
hangs the tablet.

This gives Linux apps hardware acceleration through Mesa's freedreno (EGL/GLES)
and turnip (Vulkan) on the render node, and the shell its own GPU renderer
through `femtovg-swpresent` in the vendored `i-slint-backend-linuxkms`:

- `renderer/femtovg_swpresent.rs` draws the UI with FemtoVG/OpenGL ES on a
  linear gbm surface backed by `/dev/dri/renderD128`, calls `glFinish` before
  swapping so Adreno has finished writing, then locks the front buffer and
  copies its pixels into the `swdisplay` simpledrm framebuffer. `lib.rs` and
  `calloop_backend.rs` register it as `SLINT_BACKEND=linuxkms-femtovg-swpresent`.
- `device-lenovo-tbx505f/shell.env` selects that backend and sets
  `FD_MESA_DEBUG=inorder` — Adreno 505 (a5xx) draws glyphs out of order without
  it. It falls back to `linuxkms-software` when `/dev/dri/renderD128` is missing
  (the GPU appears 15 s after the shell starts), when `/var/lib/cheip/gpu-ui-off`
  exists, after two GPU starts in a row that died within two minutes
  (`cheip-session`'s crash counters), or when the installed shell binary does
  not contain the renderer.
- `cheip-gpu-tbx505f` tests surfaceless EGL with `eglinfo -B`, scoped to its
  `Surfaceless platform:` section and rejecting a `llvmpipe`/`softpipe`/`swrast`
  fallback. When it passes it clears the stale `gpu-ui-off` left by the older
  CPU-only bring-up (once, guarded by `gpu-ui-off-upgraded`), writes
  `gpu-ui-planned` in the shell user's `/run/user/$uid` and restarts
  `cheip-shell` so the switch is not counted as a crash. A `gpu-ui-off` written
  afterwards still forces the CPU renderer.

To check a boot: `/var/log/cheip-gpu.txt` has the driver probe, EGL result and
`interface:` line; `/var/log/cheip-shell.log` has the shell start and the
`Using FemtoVG OpenGL renderer on the GPU with a CPU copy to the framebuffer`
line; `$XDG_RUNTIME_DIR/cheip-frames.txt` records the `femtovg-readback` frame
times. This path is wired in the tree but has not been built or run on hardware
yet; it still needs a CI image and a boot on the tablet to prove it.

## What is here

- `device.json`, `install.json` — metadata and the installer's steps.
- `device-lenovo-tbx505f/` — the device package: its own `deviceinfo` (board DTB,
  boot image to `boot`, system to `userdata`), `modules-initfs`, the `shell.env`
  above and the `cheip-gpu-tbx505f*` bring-up script, OpenRC service and
  post-install hook.
- `pmaports/` — `linux-postmarketos-qcom-msm89x7` 7.1.3-r1 with its kernel
  config and one local patch (the GPU node, see below), plus `soc-qcom-msm89x7`
  and `firmware-qcom-msm89x7`, vendored from the
  [Nura pmaports fork](https://gitlab.nura.eco/nura/pmaports) so the build does
  not need that fork. No vendor binaries.
- `build/prepare-aports.sh` — copies the four packages into the aports tree.
- `build.sh` — runs it, prefetches the pinned kernel tarball and builds both
  packages. The *Port images* workflow calls it, so **no Linux machine is needed
  to build this port**.
- `kernel/` — empty: what changes the kernel for this tablet lives in the
  vendored package, next to the config it patches.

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

Bring-up order after the first boot: GPU (in the tree since the patch and the
bring-up above, unproven on hardware) → panel driver for the BOE ICNL9706 (then
brightness) → battery gauge → audio → camera.
