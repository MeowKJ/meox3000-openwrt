#!/bin/bash
# Build OpenWrt for the Meow MEOX3000 (RY7981B-3K module, MT7981) on this machine.
#
# Usage: ./build.sh [branch] [packages to add] [packages to remove]
#
# The resulting sysupgrade image is written to firmware/ and verified against
# the expected port map before it is published by the release workflow.
set -euo pipefail

BRANCH="${1:-meow-meox3000-support}"
EXTRA="${2:-}"
REMOVE="${3:-kmod-phy-aquantia}"
REPO="${OPENWRT_REPO:-https://github.com/MeowKJ/openwrt.git}"

ROOT="$(cd "$(dirname "$0")" && pwd)"
TREE="$ROOT/build/openwrt"

if [ ! -d "$TREE/.git" ]; then
	mkdir -p "$ROOT/build"
	for attempt in 1 2 3 4 5; do
		if git clone --depth=1 --branch "$BRANCH" "$REPO" "$TREE"; then
			break
		fi
		rm -rf "$TREE"
		[ "$attempt" = 5 ] && { echo "clone failed" >&2; exit 1; }
		sleep 10
	done
fi

cd "$TREE"

# video feed 只托管在 github.com，本机访问不稳定；本配置不用它的任何包
sed -i 's|^src-git video|#src-git video|' feeds.conf.default

# local/ 是本机私有的镜像覆盖层（含 WiFi 密钥与校园网账号），不进仓库
if [ -d "$ROOT/local" ]; then
	rm -rf files
	cp -a "$ROOT/local" files
fi

./scripts/feeds update -a
./scripts/feeds install -a

cp "$ROOT/config/meox3000.config" .config
for p in $EXTRA; do
	echo "CONFIG_PACKAGE_$p=y" >> .config
done
for p in $REMOVE; do
	echo "# CONFIG_PACKAGE_$p is not set" >> .config
done
make defconfig

make download -j"$(nproc)"
make -j"$(nproc)"

mkdir -p "$ROOT/firmware"
rm -f "$ROOT"/firmware/*.bin "$ROOT"/firmware/*.sha256
cp bin/targets/mediatek/filogic/*squashfs-sysupgrade.bin "$ROOT/firmware/"

python3 "$ROOT/board/verify_image.py" "$ROOT"/firmware/*squashfs-sysupgrade.bin
( cd "$ROOT/firmware" && sha256sum ./*.bin > sha256sums && cat sha256sums )
