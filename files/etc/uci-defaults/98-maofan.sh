#!/bin/sh
# 首次启动把 MaoFan 设为默认 LuCI 主题；之后保留用户在 LuCI 中的选择。
# 主题未集成时直接跳过，不使用固件名或版本判断。

[ -f /www/luci-static/maofan/cascade.css ] || exit 0
[ -e /etc/maofan-theme-initialized ] && exit 0

uci -q set luci.themes.Maofan='/luci-static/maofan'

# 仅在仍为 Argon 默认值时切换，避免覆盖用户已选择的其它主题。
case "$(uci -q get luci.main.mediaurlbase)" in
    ''|/luci-static/argon)
        uci -q set luci.main.mediaurlbase='/luci-static/maofan'
        ;;
esac

uci -q commit luci
: > /etc/maofan-theme-initialized

# maofan-data 的 postinst 在镜像构建阶段被跳过，首次启动时补建开机链接。
[ -x /etc/init.d/maofan-collector ] && /etc/init.d/maofan-collector enable

exit 0
