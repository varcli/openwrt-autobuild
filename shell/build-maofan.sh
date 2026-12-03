#!/bin/bash
# 将 MaoFan 主题三件套转换为目标包格式；临时目录由 build-common.sh 管理。
# 上游只发布 ipk，x86 目标需要解包后用 ImageBuilder 自带 apk-tools 重新打包。
set -eo pipefail

maofan_format="${1:?需要指定 apk 或 ipk}"
maofan_arch="${2:?需要指定 STUN 架构 amd64 或 arm64}"
maofan_temporary="${3:?需要指定构建临时目录}"

case "$maofan_format" in
    apk|ipk) ;;
    *) echo '错误：MaoFan 包格式仅支持 apk/ipk' >&2; exit 1 ;;
esac
case "$maofan_arch" in
    amd64|arm64) ;;
    *) echo '错误：MaoFan STUN 架构仅支持 amd64/arm64' >&2; exit 1 ;;
esac

maofan_version='1.0.0-r1'
maofan_tag='v1.0.0'
maofan_base="https://github.com/huladabang/luci-theme-maofan/releases/download/$maofan_tag"
maofan_work="$maofan_temporary/maofan"
maofan_packages='maofan-data luci-app-maofan luci-theme-maofan'

mkdir -p "$maofan_work" packages

fetch_maofan() {
    local url="$1" destination="$2" temporary
    temporary=$(mktemp "$maofan_work/download.XXXXXX")
    if ! curl --fail --location --show-error --silent \
        --connect-timeout 20 --max-time 300 --retry 3 --retry-delay 2 \
        --retry-all-errors --output "$temporary" "$url"; then
        rm -f "$temporary"
        echo "错误：下载失败：$url" >&2
        return 1
    fi
    if [ ! -s "$temporary" ]; then
        rm -f "$temporary"
        echo "错误：下载文件为空：$url" >&2
        return 1
    fi
    mv "$temporary" "$destination"
}

# 与上游 SHA256SUMS.txt 逐项比对，缺少条目同样视为失败。
verify_maofan() {
    local name="$1" expected actual
    expected=$(awk -v file="$name" '$2 == file { print $1; exit }' "$maofan_work/SHA256SUMS.txt")
    if [ -z "$expected" ]; then
        echo "错误：SHA256SUMS.txt 中缺少 $name" >&2
        return 1
    fi
    actual=$(sha256sum "$maofan_work/$name" | awk '{ print $1 }')
    if [ "$expected" != "$actual" ]; then
        echo "错误：$name 的 SHA256 校验失败" >&2
        return 1
    fi
}

fetch_maofan "$maofan_base/SHA256SUMS.txt" "$maofan_work/SHA256SUMS.txt"

for package in $maofan_packages; do
    ipk="${package}_${maofan_version}_all.ipk"
    fetch_maofan "$maofan_base/$ipk" "$maofan_work/$ipk"
    verify_maofan "$ipk"
    unpack="$maofan_work/$package"
    mkdir -p "$unpack/control" "$unpack/root"
    tar -xzf "$maofan_work/$ipk" -C "$unpack"
    tar -xzf "$unpack/control.tar.gz" -C "$unpack/control"
    tar -xzf "$unpack/data.tar.gz" -C "$unpack/root"
done

# 仪表盘的 NAT 探测优先使用上游静态二进制，缺失时才回退 ucode-mod-socket。
stun_asset="maofan-stun-linux-$maofan_arch"
fetch_maofan "$maofan_base/$stun_asset" "$maofan_work/$stun_asset"
verify_maofan "$stun_asset"
mkdir -p "$maofan_work/maofan-data/root/usr/libexec"
install -m 0755 "$maofan_work/$stun_asset" "$maofan_work/maofan-data/root/usr/libexec/maofan-stun"

for package in $maofan_packages; do
    unpack="$maofan_work/$package"
    case "$package" in
        maofan-data)
            depends='ucode ucode-mod-fs ucode-mod-ubus ucode-mod-uci rpcd'
            description='MaoFan telemetry collector, STUN NAT probe and static IP backend'
            ;;
        luci-app-maofan)
            depends='luci-base maofan-data'
            description='MaoFan home network dashboard for LuCI'
            ;;
        luci-theme-maofan)
            depends='luci-base'
            description='MaoFan modern minimalist LuCI theme'
            ;;
    esac

    case "$maofan_format" in
        apk)
            output="packages/${package}-${maofan_version}.apk"
            staging_dir/host/bin/apk mkpkg \
                --info "name:$package" \
                --info "version:$maofan_version" \
                --info 'arch:noarch' \
                --info 'license:Apache-2.0' \
                --info "description:$description" \
                --info "origin:$package" \
                --info 'url:https://github.com/huladabang/luci-theme-maofan' \
                --info "depends:$depends" \
                --files "$unpack/root" \
                --output "$output"
            ;;
        ipk)
            cp -a "$unpack/control/." "$unpack/root/CONTROL/"
            bash scripts/ipkg-build "$unpack/root" "$(pwd)/packages"
            output="packages/${package}_${maofan_version}_all.ipk"
            ;;
    esac

    if [ ! -s "$output" ]; then
        echo "错误：MaoFan 安装包不存在或为空：$output" >&2
        exit 1
    fi
    echo "✅ 已生成 $output"
done
