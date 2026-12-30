#!/bin/sh
# Build Cheip OS for lenovo-tbx505f inside a Linux VM, step for step the way
# .github/workflows/port-images.yml does it, so a local image and a CI image
# differ in nothing but the machine that compiled them.
#
#   sh vm-build.sh [REPO_DIR]      REPO_DIR default: ~/cheip-os
#
# Run as a normal user with sudo. Re-runnable: pmbootstrap keeps $WORK, so a
# second run only rebuilds what changed (the kernel stays compiled).
set -e

DEV=lenovo-tbx505f
PMDEV=lenovo-tbx505f
ARCH=aarch64
BRANCH=device/lenovo-tbx505f
FORK=https://github.com/Maziek123/cheip-os.git
PASSWORD=147147
REPO=${1:-$HOME/cheip-os}

if [ "$(uname -s)" != "Linux" ]; then
	echo "this needs Linux (systemd-nspawn + loop devices), not $(uname -s)" >&2
	exit 1
fi

[ -d "$REPO/.git" ] || git clone --branch "$BRANCH" "$FORK" "$REPO"
cd "$REPO"
test -d "devices/$DEV" || { echo "no devices/$DEV on this branch" >&2; exit 1; }

if ! command -v pmbootstrap >/dev/null; then
	if ! command -v sudo >/dev/null; then
		echo "run this as a normal user with sudo installed" >&2
		exit 1
	fi
	# Debian/MX names: kpartx ships in multipath-tools, newuidmap/newgidmap in
	# uidmap. systemd-container is not needed - pmbootstrap chroots with the
	# plain util-linux chroot binary, no systemd-nspawn.
	sudo apt-get update -qq
	sudo apt-get install -y -qq git python3 openssl multipath-tools xz-utils \
		uidmap qemu-user-static binfmt-support ca-certificates
	git clone --depth 1 https://gitlab.postmarketos.org/postmarketOS/pmbootstrap.git "$HOME/pmbootstrap"
	mkdir -p "$HOME/.local/bin"
	ln -sf "$HOME/pmbootstrap/pmbootstrap.py" "$HOME/.local/bin/pmbootstrap"
	export PATH="$HOME/.local/bin:$PATH"
	echo "add 'export PATH=\$HOME/.local/bin:\$PATH' to your shell profile"
fi
export PATH="$HOME/.local/bin:$PATH"

echo "== init =="
sudo modprobe loop || true
yes "" | pmbootstrap init || true
pmbootstrap config user cheip
pmbootstrap config hostname cheip-os
WORK=$(pmbootstrap config work | tail -n 1)
APORTS=$(pmbootstrap config aports | tail -n 1)
VER=$(tr -d ' \n' < RELEASE)
echo "WORK=$WORK APORTS=$APORTS VER=$VER"

echo "== signing key (throwaway, same fallback the CI uses) =="
mkdir -p "$WORK/config_abuild" "$WORK/config_apk_keys"
if [ ! -f "$WORK/config_abuild/cheip-os.rsa" ]; then
	openssl genrsa -out "$WORK/config_abuild/cheip-os.rsa" 2048
	openssl rsa -in "$WORK/config_abuild/cheip-os.rsa" -pubout -out keys/cheip-os.rsa.pub
fi
cp keys/cheip-os.rsa.pub "$WORK/config_abuild/cheip-os.rsa.pub"
cp keys/cheip-os.rsa.pub "$WORK/config_apk_keys/cheip-os.rsa.pub"
echo 'PACKAGER_PRIVKEY="/home/pmos/.abuild/cheip-os.rsa"' > "$WORK/config_abuild/abuild.conf"
chmod 600 "$WORK/config_abuild/cheip-os.rsa"
sudo chown -R 12345:12345 "$WORK/config_abuild"

echo "== cheip + device aports =="
mkdir -p "$APORTS/cheip"
rm -rf "$APORTS/cheip/cheip-shell" "$APORTS/cheip/postmarketos-ui-cheip"
cp -r packaging/cheip-shell packaging/postmarketos-ui-cheip "$APORTS/cheip/"
sed -i "s/^pkgver=.*/pkgver=$VER/" "$APORTS/cheip/cheip-shell/APKBUILD" "$APORTS/cheip/postmarketos-ui-cheip/APKBUILD"
git archive --format=tar.gz --prefix="cheip-os-$VER/" -o "$APORTS/cheip/cheip-shell/cheip-os-$VER.tar.gz" HEAD
cp keys/cheip-os.rsa.pub "$APORTS/cheip/postmarketos-ui-cheip/"
rm -rf "$APORTS/device/testing/device-$PMDEV"
cp -r "devices/$DEV/device-$PMDEV" "$APORTS/device/testing/"
sh "devices/$DEV/build/prepare-aports.sh" "$APORTS" "$PWD"

pmbootstrap config device "$PMDEV"
pmbootstrap config ui cheip
pmbootstrap checksum cheip-shell postmarketos-ui-cheip
pmbootstrap build --arch "$ARCH" cheip-shell postmarketos-ui-cheip

echo "== kernel + device package (longest step) =="
sh "devices/$DEV/build.sh" "$APORTS" "$PWD"

echo "== install + export =="
pmbootstrap -y install --zap --password "$PASSWORD"
EXP=$(mktemp -d)
pmbootstrap export "$EXP"
ls -l "$EXP"
echo
echo "artifacts in $EXP"
echo "  boot.img and $PMDEV.img  -> copy these to the macOS host and flash there"
echo "  (fastboot on the host: /opt/local/bin/fastboot)"
