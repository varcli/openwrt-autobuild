# luci-app-online-upgrade — 本仓库 x86 适配版

页面使用细边框面板，颜色和控件沿用当前 LuCI 主题，不单独定义浅色或深色配色。
样式在自身 `root/www/luci-static/resources/online-upgrade/style.css` 中维护，不依赖其他插件。

## 构建

仅由 x86 工作流挂载到 ImageBuilder 的 `package-sources/`。
`shell/build-online-upgrade.sh` 使用 ImageBuilder 自带的 `staging_dir/host/bin/apk mkpkg`
生成原生 apk，再由 `make image PACKAGES=...` 安装。无需 SDK 或源码编译固件。
仓库的 `packages/` 为插件源码，容器的 `packages/` 为成品 apk，禁止将它们挂载到同一路径。

## 更新协议

- 构建信息保存在 `/usr/share/online-upgrade/build.json`，不从 UCI 中读取当前构建号。
- UCI 设置 GitHub 仓库与下载加速，默认使用构建所在仓库并直连，支持 Fork。
- GitHub API 返回最近 100 条 Release，页面过滤 x86 squashfs EFI 镜像并按发布时间排序。
- 默认选择最新可用构建，可以手动选择历史版本、重装或切换 Docker 配置，不维护额外更新通道。
- 每个 Release 保存自己的 `x86-64-update.json`，镜像 URL 固定指向该 Release。
- 清单包含目标、EFI/squashfs 类型、构建编号、容量、Docker 配置和 SHA256。
- 没有清单的旧 Release 仅列出，不能在线刷写。所选标签必须来自本次查询，清单也必须对应该标签。
- Docker 标识只描述目标固件，不阻止切换；仍拒绝架构、启动方式或文件系统不匹配的镜像。
- 下载绑定标签，确认刷写绑定标签和哈希；回退旧构建时提示兼容性并默认不保留配置。

## GitHub 加速

GitHub 加速可选直连、`ghfast.top`、`gh-proxy.org` 和自定义 HTTPS 前缀，统一作用于 API 版本列表、Release 清单和镜像。
加速服务须同时支持 GitHub API 和 Release 下载，不支持时可换服务或关闭加速。
`https://gh-proxy.org/` 同时支持 API 和 Release 文件，见[服务文档](https://gh-proxy.com/docs/github-accelerator)。
请求在路由器自身执行；DNS 失败须先修复设备的上游 DNS，单独更换镜像无效。
日志记录实际请求地址及 curl 错误，页面直接显示失败原因，区分 DNS、HTTP 拒绝与超时。
后台任务通过系统 `start-stop-daemon` 启动，脱离 rpcd 请求后立即返回；PID 文件用于并发检查和过期锁恢复。
自定义地址按 `前缀/完整原始URL` 拼接，支持前缀路径，末尾斜杠可选。
例如 `https://mirror.example.com/proxy/` 会得到 `https://mirror.example.com/proxy/https://github.com/...`。
地址不接受 HTTP、账号密码、查询参数或 URL 片段；无需且不发送 GitHub Token。

配置项沿用 `download_mirror=direct|ghfast|ghproxy|custom` 和 `custom_mirror`，避免丢失原有镜像选择。
旧 `api_mirror` 不再读取，页面保存时移除。
修改后保存并重新检查；每个后台任务启动时读取设置，运行中页面禁止修改。
不改写更新清单中的 GitHub 原始 URL，也不取消标签、仓库、哈希或系统校验。
下载失败不会静默切换服务。镜像可能同时转发清单和固件，SHA256 不能证明镜像独立可信。

## 执行边界

页面通过认证后的 LuCI/rpcd 调用固定后端脚本，没有独立 CGI，也没有上传恢复或强制升级入口。
检查、下载和刷写分开；下载完成后必须手动确认是否保留配置，再次校验后交给系统 sysupgrade。
SHA256 用于验证与 GitHub HTTPS 更新清单的一致性，不是独立的固件签名体系。

后端有任务锁、HTTPS 下载超时及重试、临时空间、压缩文件、实际解压容量、启动磁盘容量、
系统镜像校验和 `sysupgrade --test` 检查。检测到分区布局变化时页面明确提示。
不使用 `--force`，不承诺保留额外分区、Docker 数据或整个 overlay。

配置保留由系统备份清单处理，附带保留 OpenClash 和 Clashoo 的常用配置目录，不包含代理内核、
GeoIP/GeoSite 数据或所有运行时文件。新增自定义文件需自行维护 `/etc/sysupgrade.conf`。
第一次须手动刷入带本插件的固件，后续才可在“系统 → GitHub 固件更新”中升级。
