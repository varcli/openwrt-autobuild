#!/bin/bash
INCLUDE_DOCKER="${INCLUDE_DOCKER:-no}"
source shell/build-common.sh
# Log file for debugging
# 目前支持少部分第三方软件apk 通过打开shell/apk-custom-packages.sh的注释来集成
source shell/apk-custom-packages.sh
echo "第三方apk软件包: $CUSTOM_PACKAGES"
LOGFILE="/tmp/uci-defaults-log.txt"
echo "Starting 99-custom.sh at $(date)" >> $LOGFILE
echo "编译固件大小为: $ROOTFS_PARTSIZE MB"
echo "Include Docker: $INCLUDE_DOCKER"

if [ -z "$CUSTOM_PACKAGES" ]; then
  echo "⚪️ 未选择 任何第三方软件包"
else
  # ============= 同步第三方插件库==============
  # 同步第三方软件仓库run/apk
  echo "🔄 正在同步第三方软件仓库 Cloning run file repo..."
  clone_repository https://github.com/wukongdaily/apk.git /tmp/store-apk-repo

  # 拷贝 run/x86 下所有 run 文件和apk文件 到 extra-packages 目录
  mkdir -p /home/build/immortalwrt/extra-packages
  cp -r /tmp/store-apk-repo/run/x86/* /home/build/immortalwrt/extra-packages/

  echo "✅ Run files copied to extra-packages:"
  # 解压并拷贝apk到packages目录
  sh shell/apk-prepare-packages.sh
  ls -lah /home/build/immortalwrt/packages/
fi

# 使用 ImageBuilder 自带 apk-tools，把上游 ipk 转成原生 apk。
# 必须放在第三方包整理之后，避免 prepare-packages 清理刚生成的包。
bash shell/build-maofan.sh apk amd64 "$BUILD_TMP_DIR"

if echo "$CUSTOM_PACKAGES" | grep -q 'luci-app-online-upgrade'; then
    source shell/build-online-upgrade.sh
fi


# 输出调试信息
echo "$(date '+%Y-%m-%d %H:%M:%S') - 开始构建固件..."

# ============= imm仓库内的插件==============
# 定义所需安装的包列表 下列插件你都可以自行删减
PACKAGES=""
PACKAGES="$PACKAGES luci-theme-maofan"
PACKAGES="$PACKAGES luci-app-maofan"
PACKAGES="$PACKAGES maofan-data"
PACKAGES="$PACKAGES qemu-ga"
PACKAGES="$PACKAGES curl"
PACKAGES="$PACKAGES luci-i18n-diskman-zh-cn"
PACKAGES="$PACKAGES luci-i18n-firewall-zh-cn"
PACKAGES="$PACKAGES luci-theme-argon"
PACKAGES="$PACKAGES luci-app-argon-config"
PACKAGES="$PACKAGES luci-i18n-argon-config-zh-cn"
#25.12
PACKAGES="$PACKAGES luci-i18n-package-manager-zh-cn"
PACKAGES="$PACKAGES luci-i18n-ttyd-zh-cn"
PACKAGES="$PACKAGES openssh-sftp-server"

# 文件管理器
PACKAGES="$PACKAGES luci-i18n-filemanager-zh-cn"
# ======== shell/apk-custom-packages.sh =======
# 合并imm仓库以外的第三方插件 暂时注释
PACKAGES="$PACKAGES $CUSTOM_PACKAGES"


# 判断是否需要编译 Docker 插件
if [ "$INCLUDE_DOCKER" = "yes" ]; then
    PACKAGES="$PACKAGES luci-i18n-dockerman-zh-cn"
    echo "Adding package: luci-i18n-dockerman-zh-cn"
fi

# 若构建openclash 则添加内核
if echo "$PACKAGES" | grep -q "luci-app-openclash"; then
    echo "✅ 已选择 luci-app-openclash，添加 openclash core"
    mkdir -p files/etc/openclash/core
    # Download clash_meta
    META_URL="https://raw.githubusercontent.com/vernesong/OpenClash/core/master/meta/clash-linux-amd64-v1.tar.gz"
    install_core "$META_URL" files/etc/openclash/core/clash_meta tar.gz
    # Download GeoIP and GeoSite
    download_file https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geoip.dat files/etc/openclash/GeoIP.dat
    download_file https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/geosite.dat files/etc/openclash/GeoSite.dat
    # Download latest openclash Client
    download_file https://api.github.com/repos/vernesong/OpenClash/releases/latest "$BUILD_TMP_DIR/openclash-release.json"
    URL=$(sed -n 's/.*"browser_download_url": *"\([^"]*\.apk\)".*/\1/p' "$BUILD_TMP_DIR/openclash-release.json" | sed -n '1p')
    if [ -z "$URL" ]; then
        echo "错误：OpenClash 最新发布中没有找到 apk 下载地址" >&2
        exit 1
    fi
    echo "OpenClash latest apk: $URL"
    download_file "$URL" "/home/build/immortalwrt/packages/${URL##*/}"
else
    echo "⚪️ 未选择 luci-app-openclash"
fi

# Clashoo 自带核心，仅预置其运行数据；放在 OpenClash 之后以复用相同的数据下载。
if [[ " $PACKAGES " == *" luci-app-clashoo "* ]]; then
    CLASHOO_DATA='files/etc/clashoo'
    mkdir -p "$CLASHOO_DATA"
    # 与 Clashoo 默认 geoip_source=3（Loyalsoldier）保持一致。
    for name in GeoSite.dat geoip.dat; do
        case "$name" in
            GeoSite.dat) source=GeoSite.dat ;;
            geoip.dat) source=GeoIP.dat ;;
        esac
        if [ -s "files/etc/openclash/$source" ]; then
            cp "files/etc/openclash/$source" "$CLASHOO_DATA/$name"
        else
            download_file "https://github.com/Loyalsoldier/v2ray-rules-dat/releases/latest/download/${name,,}" "$CLASHOO_DATA/$name"
        fi
    done
    download_file 'https://raw.githubusercontent.com/Loyalsoldier/geoip/release/Country.mmdb' "$CLASHOO_DATA/Country.mmdb"
    download_file 'https://github.com/xishang0128/geoip/releases/download/latest/GeoLite2-ASN.mmdb' "$CLASHOO_DATA/GeoLite2-ASN.mmdb"

    # 拦截空文件、明显截断、错误页及缺少格式标记的 MMDB。
    for name in Country.mmdb GeoSite.dat geoip.dat GeoLite2-ASN.mmdb; do
        minimum=1024
        case "$name" in Country.mmdb|GeoSite.dat) minimum=2000000 ;; esac
        if [ "$(wc -c < "$CLASHOO_DATA/$name")" -lt "$minimum" ] ||
            head -c 256 "$CLASHOO_DATA/$name" | LC_ALL=C grep -aiEq '<!doctype[[:space:]]+html|<html'; then
            echo "错误：Clashoo 预置数据无效：$name" >&2
            exit 1
        fi
        case "$name" in
            *.mmdb)
                LC_ALL=C grep -aFq 'MaxMind.com' "$CLASHOO_DATA/$name" || {
                    echo "错误：Clashoo MMDB 数据缺少格式标记：$name" >&2
                    exit 1
                }
                ;;
        esac
        chmod 0644 "$CLASHOO_DATA/$name"
    done
    # mihomo 使用小写文件名；Clashoo 更新界面同时维护大写兼容文件名。
    ln -sfn GeoSite.dat "$CLASHOO_DATA/geosite.dat"
    # mihomo 的 IP-ASN 规则读取 ASN.mmdb，不能只预置更新脚本使用的长文件名。
    cp "$CLASHOO_DATA/GeoLite2-ASN.mmdb" "$CLASHOO_DATA/ASN.mmdb"
    echo '✅ Clashoo GeoIP、GeoSite、Country 和 ASN 数据已预置'
fi

if echo "$PACKAGES" | grep -q "luci-app-ssr-plus"; then
    echo "✅ 已选择 luci-app-ssr-plus，添加 mihomo core"
    mkdir -p files/usr/bin
    # Download mihomo
    MIHOMO_URL="https://github.com/MetaCubeX/mihomo/releases/download/v1.19.24/mihomo-linux-amd64-compatible-v1.19.24.gz"
    mkdir -p files/usr/bin
    install_core "$MIHOMO_URL" files/usr/bin/mihomo gz
    echo "✅ 已下载 mihomo core"
    ls -lah files/usr/bin
else
    echo "⚪️ 未选择 luci-app-ssr-plus"
fi

# 构建镜像
echo "$(date '+%Y-%m-%d %H:%M:%S') - Building image with the following packages:"
echo "$PACKAGES"

if ! make image PROFILE="$PROFILE" PACKAGES="$PACKAGES" FILES="/home/build/immortalwrt/files" ROOTFS_PARTSIZE="$ROOTFS_PARTSIZE"; then
    echo "$(date '+%Y-%m-%d %H:%M:%S') - Error: Build failed!"
    exit 1
fi

echo "$(date '+%Y-%m-%d %H:%M:%S') - Build completed successfully."
