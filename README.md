# MyWRT

原生 Android **OpenWrt / ImmortalWrt / MaoFan** 路由器管理客户端，基于 Flutter 与自研液态玻璃设计系统 `prism_ui` 构建（**零 Material 3 依赖、零 WebView**）。

## 核心特性

- **液态玻璃视觉体验（Liquid Glass）**
  - 纯原生 `prism_ui` 控件体系，支持浅色 / 深色 / 跟随系统与自定义主题色，提供流畅手势与低内存占用。
- **路由器实时总览与终端管理**
  - 实时 CPU / 内存 / 温度 / 闪存、多 WAN 出口与公网 IP / NAT 检测、网口速率与硬件加速状态监控。
  - 在线客户端列表、实时速率排序、主机名备注、QoS / 限速与网络唤醒（WoL）。
- **OpenClash & Mihomo 全功能原生控制面板**
  - 概览、策略组与节点切换、实时连接流、分流规则与内核日志全原生实现，不依赖内嵌网页。
  - 完整适配 Mihomo `alpha` / `v1.19.29+` 分离式 `proxy-providers` 节点合并与健康检查测速，以及 OpenClash `master`/`dev`/Smart 内核版本通道校验。
- **OpenWrt 全套系统与网络配置**
  - 网络接口（PPPoE / DHCP / 静态 IP / 动态虚拟接口识别）、无线网络（含 Wi-Fi 7 MLD 保护）、防火墙与端口转发、UPnP / NAT、软件包管理（兼容 `apk` 与 `opkg`）、定时重启、Samba4 网络共享、备份刷机、系统服务与内置 SSH 终端。
- **多路由器管理与内置测试模式**
  - 支持多台路由器拖拽排序、切换与删除，敏感凭据走 Android Keystore 加密存储。
  - 内置离线**测试模式（模拟路由器）**，无需真实设备即可体验全部页面、开关与 OpenClash 交互，并支持一键重置模拟数据。

## 环境要求与构建

- Flutter SDK `>= 3.41` / Dart SDK `>= 3.14`
- Android SDK（`arm64-v8a` Release 构建）

```bash
# 获取依赖
flutter pub get

# 静态分析与单元测试
flutter analyze lib test
flutter test --timeout=60s

# 构建 arm64 Release APK
flutter build apk --release --target-platform android-arm64
```

## 下载安装

前往 [Releases](https://github.com/liuayueeryuan0313/MyWRT/releases) 下载最新版本的 `MyWRT-v*-arm64.apk` 安装包。

## 路由器端说明

- 依赖 OpenWrt 标准 `uhttpd` + `rpcd`（`/ubus` JSON-RPC 接口），兼容 `luci-app-maofan`（1.1.0 / 1.2.0）与 `luci-app-openclash`。
- 建议为路由器配置 SSH 密码或私钥，以便在 `rpcd` ACL 受限时自动回退处理配置文件读写、SSH 隧道和内置终端。
