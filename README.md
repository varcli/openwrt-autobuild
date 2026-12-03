# OpenWrt AutoBuild

基于 GitHub Actions 与 ImmortalWrt ImageBuilder 的固件自动构建项目。
根据识别到的网口数量应用网络默认配置，适用于单网口旁路由和多网口主路由场景。

[构建工作流](https://github.com/varcli/openwrt-autobuild/actions) · [固件下载](https://github.com/varcli/openwrt-autobuild/releases)

## 功能概览

- **自动构建与发布**：通过 GitHub Actions 生成固件并上传至 Releases。
- **识别网口数量**：单网口采用静态旁路由配置，多网口设置主路由 LAN 管理地址。
- **MaoFan 主题**：默认启用 MaoFan 主题与家庭网络仪表盘，Argon 主题仍可切回。
- **按需集成插件**：通过插件清单选择代理、文件管理、流量监控等功能，可选集成 Docker。

## 支持的设备

| 项目 | x86-64 | 斐讯 N1 |
| --- | --- | --- |
| ImmortalWrt 版本 | 25.12.2 | 24.10.6 |
| 软件包格式 | apk | ipk / opkg |
| 适用环境 | x86 设备、虚拟机 | 斐讯 N1 |
| 工作流 | `build-x86-64` | `build-phicomm-n1` |
| 默认集成 Docker | 否，可选开启 | 是，可选关闭 |
| 固件产物 | `*-squashfs-combined-efi.img.gz` 等镜像 | N1 `.img.gz` 镜像 |

版本以仓库当前配置为准，两个目标分别维护。

## 网络模式

首次启动时，脚本统计具有设备关联、名称以 `eth` 或 `en` 开头的网口，并按数量应用以下配置。

| 默认设置 | 单网口：旁路由 | 多网口：主路由 |
| --- | --- | --- |
| LAN 管理地址 | `192.168.123.2` | `192.168.100.1` |
| 子网掩码 | `255.255.255.0` | `255.255.255.0` |
| 默认网关 | `192.168.123.1` | 按 WAN 配置获取或设置 |
| 设备 DNS | `192.168.123.1` | 按系统及 WAN 配置 |
| LAN DHCPv4 | 关闭 | 沿用系统默认配置 |
| dnsmasq 唯一授权 | 关闭 | 沿用系统默认配置 |
| LAN DHCPv6 / RA / NDP | 关闭 | 沿用系统默认配置 |
| DNS 服务 | 保留 | 保留 |

默认登录用户名为 `root`，密码为空。登录后可自行设置密码和网络参数。

### 单网口旁路由

将设备接入主路由所在的局域网，主路由默认地址为 `192.168.123.1`。
打开 [192.168.123.2](http://192.168.123.2) 访问管理页面。

由主路由分配客户端地址，或手动配置同网段地址。仅在需要使用旁路由的客户端上修改：

| 客户端设置 | 配置值 |
| --- | --- |
| 网关 | `192.168.123.2` |
| DNS | 需要 DNS 经旁路由处理时，设为 `192.168.123.2` |

主路由的地址池应避免分配 `192.168.123.2`，其余客户端可继续通过主路由上网。
旁路由本身不向局域网分配地址。

### 多网口主路由

连接 LAN 后，打开 [192.168.100.1](http://192.168.100.1) 访问管理页面。
在网络设置中确认 WAN / LAN 对应的实际接口，并根据接入方式配置 WAN。

网口识别用于选择默认配置分支，不包含自动判断上联端口或自动填写宽带拨号信息。
多网口分支保留系统原有的 DHCP 与 IPv6 服务配置。

以上配置在全新刷入后的首次启动时应用。保留配置升级可能继续使用旧设置。
单网口关闭 IPv6 通告不会关闭整个局域网的 IPv6；手动设置 IPv4 网关也不会改变客户端的 IPv6 路由。

## 构建固件

1. Fork 本仓库，在自己的仓库中启用 GitHub Actions，并确保工作流具有发布 Release 的权限。
2. 打开 **Actions**，选择 `build-x86-64` 或 `build-phicomm-n1`。
3. 点击 **Run workflow**，按需设置参数后启动。
4. 构建成功后，在 **Releases** 下载对应设备的固件。

| 参数 | 说明 | 默认值 |
| --- | --- | --- |
| `rootfs_partsize` | ImageBuilder 软件包分区容量，正整数，单位 MB | `1024` |
| `include_docker` | 是否集成 Docker 插件，选择 `yes` / `no` | x86-64：`no`；N1：`yes` |
| `openwrt_kernel` | N1 打包使用的内核系列组合 | `6.1.y_6.6.y` |

容量参数不等于压缩固件文件大小，N1 最终磁盘布局由后续打包步骤决定。
工作流也支持 `repository_dispatch` 触发，无手动输入时采用上述默认值。

## 界面主题

固件默认使用 [MaoFan（猫点饭）](https://github.com/huladabang/luci-theme-maofan) 主题，
并集成其家庭网络仪表盘，入口为左侧 **主页**。
主题、仪表盘和后台采集分别由 `luci-theme-maofan`、`luci-app-maofan`、`maofan-data` 三个包提供，
均可在包管理器中查询和升级。

- 首次启动把 MaoFan 设为默认主题；已手动切换过主题的设备再次升级时保留原有选择。
- Argon 主题与 Argon 配置保留在固件中，可在 **系统 → 系统 → 语言和界面** 中切回。
- 仪表盘展示 CPU、内存、存储、温度、WAN 与 IPv6 信息、客户端连接和 NAT 类型；
  未安装 `nlbwmon` 时使用内核 conntrack 统计单设备流量。
- 采集进程的运行数据常驻内存盘，每日统计低频落盘；不使用订阅，不上传设备数据。
- 配置位于 `/etc/config/maofan`，可关闭采集或调整采样间隔。
- 构建时使用上游固定版本并校验 SHA256；x86 转换为 apk，N1 重新打包为 ipk。

## x86 在线更新

x86 固件内置 **GitHub 固件更新**，入口为 **系统 → GitHub 固件更新**。
首次需手动刷入带此功能的新固件；之后可在页面检查更新、下载校验，并确认是否保留配置后升级。
当前适配 x86-64、EFI 启动、squashfs 镜像。N1 使用下面的晶晨宝盒更新方式。

更新仓库默认指向构建所在的 GitHub 公开仓库，也可在页面填写 `owner/repo` 更改；暂不支持私有仓库认证。


## 自定义配置

### 插件选择

按目标编辑对应文件，取消某行注释即可集成该组插件，注释掉则不再主动选择该组插件。

| 目标 | 插件清单 |
| --- | --- |
| x86-64 | [shell/apk-custom-packages.sh](shell/apk-custom-packages.sh) |
| N1 | [shell/custom-packages.sh](shell/custom-packages.sh) |

当前 x86-64 集成 Passwall、OpenClash、Clashoo、Bandix、rtp2httpd、分区扩容等功能；
N1 集成 Passwall、OpenClash、Turbo ACC、应用过滤、分区扩容及用于写入 eMMC 的晶晨宝盒。
两目标均包含 Argon 主题、磁盘管理、网页终端与 SFTP 服务。

常用代理为 OpenClash 或 Clashoo，按需选择运行；同时集成多个插件不代表需要同时运行多个透明代理服务。
x86 集成 Clashoo 时会在构建中预下载 Country、GeoIP、GeoSite 和 ASN 数据，减少首次启动时的在线下载。
核心由 Clashoo 软件包提供；预置数据是构建时快照，后续可通过插件更新。
Passwall 默认内置中文界面、Xray、Sing-box、Hysteria 及 Geo 数据。刷机后可先在 Passwall 中配置节点并启用，
建立代理环境后再配置其他插件；切换透明代理时先停止当前服务。
默认不集成 Passwall2 或 HomeProxy。

编辑插件清单时，保留所选插件需要的依赖组。Clashoo 与 Nikki、Quickfile 与 luci-app-run
存在配置冲突，避免同时集成对应组合。


### 版本与软件包

升级版本时，同时修改对应 workflow 的 `ImageBuilderVersion` 和目标 `.config` 的
`CONFIG_VERSION_REPO`，并确认镜像标签和所选软件包可用。

软件包可从以下来源查询：

- [ImmortalWrt 官方软件源](https://downloads.immortalwrt.org/releases/)
- [x86 第三方 apk 仓库](https://github.com/wukongdaily/apk)
- [N1 第三方软件仓库](https://github.com/wukongdaily/store)

内核模块需查询目标平台的 kmods 索引；部分第三方插件不在官方软件源中。

## 项目结构

```text
.github/workflows/    GitHub Actions 构建与发布
x86-64/              x86 配置与构建脚本
phicomm-n1/          N1 配置与构建脚本
shell/               公共构建函数、插件清单、第三方包整理、主题包转换
packages/            本仓库维护的内置插件源码（x86 在线更新）
files/               固件文件覆盖层与首次启动配置
tests/               本地离线回归测试（已被 Git 忽略）
AGENTS.md            仓库维护约定
```

## 参考与鸣谢

- [ImmortalWrt](https://github.com/immortalwrt)
- [ImmortalWrt ImageBuilder](https://github.com/wukongdaily/ImmortalWrt-ImageBuilder)
- [AutoBuildImmortalWrt](https://github.com/wukongdaily/AutoBuildImmortalWrt)
- [flippy-openwrt-actions](https://github.com/ophub/flippy-openwrt-actions)
- 各插件、主题与软件包的开发者和维护者
