# MyWRT

OpenWrt / ImmortalWrt / MaoFan 原生 Android 管理客户端，基于 Flutter 与 `prism_ui` 构建，无 WebView。

## 功能

- **状态监控**：CPU、内存、温度、闪存、多 WAN、公网 IP / NAT 状态、网口速率。
- **终端管理**：在线设备列表、实时速率、备注、限速、网络唤醒（WoL）。
- **OpenClash / Mihomo**：概览、策略组与节点切换、延迟测速（兼容 `proxy-providers` 分离接口）、实时连接、规则与内核日志。
- **网络与系统**：网络接口、无线网络（含 Wi-Fi 7 MLD 保护）、防火墙、UPnP / NAT、软件包（`apk` / `opkg`）、定时重启、Samba4、备份刷机、系统服务、内置 SSH 终端。
- **多路由与测试模式**：多配置切换、排序与删除，凭据由 Android Keystore 存储；内置离线测试模式。

## 下载

前往 [Releases](https://github.com/liuayueeryuan0313/MyWRT/releases) 下载 `MyWRT-v*-arm64.apk`。

## 构建

需要 Flutter `>= 3.41`、Dart `>= 3.14` 及 Android SDK：

```bash
flutter pub get
flutter analyze lib test
flutter test --timeout=60s
flutter build apk --release --target-platform android-arm64
```

## 依赖说明

路由器端需开启 `uhttpd` + `rpcd`（`/ubus`），兼容 `luci-app-maofan`（1.1.0 / 1.2.0）与 `luci-app-openclash`。建议配置 SSH 密码或私钥，以便在 `rpcd` ACL 受限时自动回退。
