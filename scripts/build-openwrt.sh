#!/usr/bin/env bash
set -euo pipefail

packages=(frpc frps luci-app-frpc luci-app-frps)
repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
if (( $# == 0 )); then
    set -- 24.10.8 25.12.6
fi

for version in "$@"; do
    case "$version" in
        24.10.8|25.12.6) ;;
        *) printf 'Unsupported SDK version: %s\n' "$version" >&2; exit 2 ;;
    esac
done

if [[ "$(uname -s)" != Linux || "$(uname -m)" != x86_64 ]]; then
    printf 'The OpenWrt SDK used here requires x86_64 Linux.\n' >&2
    exit 2
fi

arch=${FRP_ARCH:-x86_64}
case "$arch" in
    x86_64)             target=x86/64; goarch=amd64 ;;
    aarch64_generic)    target=armsr/armv8; goarch=arm64 ;;
    aarch64_cortex-a53) target=mediatek/filogic; goarch=arm64 ;;
    aarch64_cortex-a72) target=bcm27xx/bcm2711; goarch=arm64 ;;
    *) echo "Unsupported architecture: $arch" >&2; exit 2 ;;
esac

# Install the SDK prerequisites with apt, then run the build as a regular user.
if (( EUID == 0 )); then
    apt-get update -qq
    DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        build-essential bzip2 ca-certificates curl file gawk gettext git libncurses-dev \
        libssl-dev pkg-config python3 python3-setuptools rsync time unzip wget zlib1g-dev zstd
    if [[ $goarch == arm64 ]]; then
        apt-get install -y --no-install-recommends qemu-user-static
    fi
    workspace="$(mktemp -d)"
    trap 'rm -rf "$workspace"' EXIT
    cp -R "$repo/frp" "$repo/luci-app-frpc" "$repo/luci-app-frps" "$repo/scripts" "$repo/tests" "$workspace/"
    if [[ -d "$repo/dist/frp-assets" ]]; then
        mkdir -p "$workspace/dist"
        cp -R "$repo/dist/frp-assets" "$workspace/dist/"
    fi
    chown -R nobody "$workspace"
    runuser -u nobody -- env FRP_ARCH="$arch" HOME="$workspace" \
        bash "$workspace/scripts/build-openwrt.sh" "$@"
    mkdir -p "$repo/dist"
    cp -R "$workspace/dist/"openwrt-* "$repo/dist/"
    exit
fi

assets="$repo/dist/frp-assets"
python3 "$repo/scripts/frp-assets.py" "$assets" --arch "$goarch"
frp_version=$(sed -n 's/^PKG_VERSION:=//p' "$repo/frp/Makefile")
build_package() (
    version="$1"
    extension="$2"
    output="$repo/dist/openwrt-$version/$arch"
    url="https://downloads.openwrt.org/releases/$version/targets/$target"
    temp="$(mktemp -d)"
    trap 'rm -rf "$temp"' EXIT

    cd "$temp"
    curl --fail --silent --show-error --location --retry 3 "$url/sha256sums" -o sha256sums
    archive="$(awk -v sdk="${target/\//-}" -v version="$version" '
        { name = substr($2, 2) }
        index(name, "openwrt-sdk-" version "-" sdk "_") == 1 && name ~ /\.Linux-x86_64\.tar\.zst$/ {
            print name
            exit
        }
    ' sha256sums)"
    if [[ -z "$archive" ]]; then
        printf 'The OpenWrt %s SDK was not found in sha256sums.\n' "$version" >&2
        exit 1
    fi
    curl --fail --silent --show-error --location --retry 3 "$url/$archive" -o "$archive"
    awk -v name="*$archive" '$2 == name' sha256sums | sha256sum -c -
    tar --zstd -xf "$archive"
    cd "${archive%.tar.zst}"

    for package in luci-app-frpc luci-app-frps; do
        pkg_dir="package/$package"
        mkdir -p "$pkg_dir"
        cp -a "$repo/$package/Makefile" "$repo/$package/luasrc" "$repo/$package/root" "$pkg_dir/"
        chmod 0755 "$pkg_dir/root/etc/init.d/${package#luci-app-}"
        find "$pkg_dir" -name .DS_Store -delete
    done

    mkdir -p package/frp
    cp "$repo/frp/Makefile" package/frp/
    mkdir -p dl
    cp "$assets/frp_${frp_version}_linux_$goarch.tar.gz" dl/
    export FRP_SDK_GOARCH="$goarch"

    # Keep the SDK's feed revisions. The release-tagged base feed can use a shallow clone.
    awk '
        $1 == "src-git-full" && $2 == "base" && $3 ~ /;v[0-9]/ { $1 = "src-git" }
        $2 ~ /^(base|packages|luci)$/ || $3 == "base"
    ' feeds.conf.default > feeds.conf
    ./scripts/feeds update -a
    ./scripts/feeds install luci-base luci-compat luci-lua-runtime lua curl ca-bundle usign

    cat > .config <<EOF
CONFIG_TARGET_${target%/*}=y
CONFIG_TARGET_${target/\//_}=y
CONFIG_ALL_NONSHARED=n
CONFIG_ALL_KMODS=n
CONFIG_ALL=n
CONFIG_PACKAGE_frpc=m
CONFIG_PACKAGE_frps=m
CONFIG_PACKAGE_luci-app-frpc=m
CONFIG_PACKAGE_luci-app-frps=m
EOF
    make FRP_SDK_GOARCH="$goarch" defconfig
    grep -Fx "CONFIG_TARGET_${target/\//_}=y" .config
    for recipe in frp luci-app-frpc luci-app-frps; do
        make -j1 FRP_SDK_GOARCH="$goarch" "package/$recipe/compile" V=s
    done
    bash "$repo/scripts/test-sdk.sh" "$PWD/build_dir" "$frp_version" "$goarch"
    mkdir -p "$output"
    files=()
    for package in "${packages[@]}"; do
        grep -Fx "CONFIG_PACKAGE_${package}=m" .config
        mapfile -t artifacts < <(find "bin/packages/$arch" -type f -name "${package}[-_]*.$extension")
        if (( ${#artifacts[@]} != 1 )); then
            echo "Expected one $package.$extension" >&2
            exit 1
        fi
        if [[ "$extension" == ipk ]]; then
            tar -xOzf "${artifacts[0]}" ./control.tar.gz | tar -xOzf - ./control > "$temp/ipk-control"
            grep -Fx "Package: $package" "$temp/ipk-control"
        fi
        install -m 0644 "${artifacts[0]}" "$output/"
        files+=("${artifacts[0]##*/}")
    done
    apk_host="$PWD/staging_dir/host/bin/apk"
    cd "$output"
    if [[ "$extension" == apk ]]; then
        "$apk_host" mkndx --allow-untrusted -o frp-packages.adb "${files[@]}"
        files+=(frp-packages.adb)
    fi
    sha256sum "${files[@]}" > SHA256SUMS
    cat SHA256SUMS
)

for version in "$@"; do
    case "$version" in
        24.10.8) build_package "$version" ipk ;;
        25.12.6) build_package "$version" apk ;;
    esac
done
