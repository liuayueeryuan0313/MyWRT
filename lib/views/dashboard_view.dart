import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart' as ui;
import 'package:prism_ui/prism_ui.dart' as ui;

import '../data/format_utils.dart';
import '../data/models.dart';
import '../data/router_store.dart';
import '../ui/app_icons.dart';
import '../ui/charts.dart';
import '../ui/dashboard_chrome.dart';
import '../ui/perf_utils.dart';
import 'apps_view.dart';
import 'clients_view.dart';
import 'connections_view.dart';
import 'network_view.dart';
import 'openclash/flclash_components.dart';
import 'realtime_stats_page.dart';
import 'settings_view.dart';

/// Opens the FlClash-style floating bottom sheet to add hidden/optional cards
/// onto the Home Dashboard (triggered from top-right `+` or `[⋮] -> 添加卡片`).
Future<void> showAddDashboardCardSheet(
  BuildContext context,
  RouterStore store,
) {
  return ui.showSheet<void>(
    context: context,
    builder: (_) => _AddDashboardCardSheet(store: store),
  );
}

enum _TrafficMode { live, today, week }

class DashboardView extends StatefulWidget {
  const DashboardView({
    super.key,
    required this.store,
    required this.controller,
    required this.onJumpTab,
    this.pageController,
    this.activeTabListenable,
    this.tabIndex,
  });

  final RouterStore store;
  final ScrollController controller;
  final ValueChanged<int> onJumpTab;
  final PageController? pageController;
  final ValueListenable<int>? activeTabListenable;
  final int? tabIndex;

  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView> {
  _TrafficMode _trafficMode = _TrafficMode.live;
  bool _redialing = false;
  bool _openClashBusy = false;
  bool _passWallBusy = false;
  late TabVisibilityListenable _viewListenable;

  TabVisibilityListenable _createListenable() => TabVisibilityListenable(
    sources: [
      widget.store.snapshotRevision,
      widget.store.dashboardLayoutRevision,
    ],
    pageController: widget.pageController,
    activeTabListenable: widget.activeTabListenable,
    tabIndex: widget.tabIndex,
  );

  @override
  void initState() {
    super.initState();
    _viewListenable = _createListenable();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final store = widget.store;
      final wantsProxyCard =
          store.dashboardCards.contains(DashboardCardId.openclash) ||
          store.dashboardCards.contains(DashboardCardId.passwall);
      if (wantsProxyCard) {
        if (!store.appsEverLoaded && !store.loadingApps) {
          unawaited(store.refreshApps());
        } else if (store.dashboardCards.contains(DashboardCardId.openclash) &&
            store.openClash.running &&
            store.proxyOutboundIp == null) {
          unawaited(store.refreshProxyOutboundIp());
        }
      }
    });
  }

  @override
  void didUpdateWidget(covariant DashboardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.store != widget.store ||
        oldWidget.pageController != widget.pageController ||
        oldWidget.activeTabListenable != widget.activeTabListenable ||
        oldWidget.tabIndex != widget.tabIndex) {
      _viewListenable.dispose();
      _viewListenable = _createListenable();
    }
  }

  @override
  void dispose() {
    _viewListenable.dispose();
    super.dispose();
  }

  Future<void> _controlHomeOpenClash(String action) async {
    if (_openClashBusy) return;
    setState(() => _openClashBusy = true);
    final res = await widget.store.controlOpenClash(action);
    if (mounted) {
      setState(() => _openClashBusy = false);
      showActionToast(context, res);
    }
  }

  Future<void> _controlHomePassWall(String action) async {
    if (_passWallBusy) return;
    setState(() => _passWallBusy = true);
    final res = await widget.store.controlPassWall(action);
    if (mounted) {
      setState(() => _passWallBusy = false);
      showActionToast(context, res);
    }
  }

  Future<void> _redialWan(WanItem wan) async {
    final ok = await showConfirmDialog(
      context,
      title: '重连 ${wan.label}',
      message: '确认对接口 ${wan.name} 执行重连？',
      confirmLabel: '重连',
    );
    if (!ok || !mounted) return;
    setState(() => _redialing = true);
    final res = await widget.store.controlInterface(wan.name, 'restart');
    if (mounted) {
      setState(() => _redialing = false);
      showActionToast(context, res);
    }
  }

  void _openHardwarePortsSheet() {
    ui.showSheet<void>(
      context: context,
      builder: (_) => _HardwarePortsSheet(store: widget.store),
    );
  }

  Widget _buildCardById(
    BuildContext context,
    RouterStore store,
    SnapshotResponse snap,
    DashboardCardId id, {
    required WanItem? activeWan,
    required bool wanUp,
    required NatInfo? natInfo,
    required ({String label, String tone, String desc}) natDesc,
    required int wifiClients,
    required int wiredClients,
    required int effectiveWifiCount,
    required double cpuPct,
    required double memPct,
  }) {
    final cs = context.colorScheme;
    return switch (id) {
      DashboardCardId.hero => DashboardCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        fill: cs.primary,
        onPressed: _openHardwarePortsSheet,
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: ShapeDecoration(
                color: cs.onPrimary.withValues(alpha: 0.18),
                shape: ui.AppShape.all(15),
              ),
              alignment: Alignment.center,
              child: ui.GlyphIcon(
                AppIcons.router,
                size: 22,
                color: cs.onPrimary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Text(
                    snap.board.model,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ui.AppTextStyle.headline
                        .of(context)
                        .copyWith(color: cs.onPrimary),
                  ),
                  Text(
                    '运行 ${FormatUtils.formatUptimeCompact(snap.uptime)} · ${snap.temperatures.cpu != null ? '${snap.temperatures.cpu!.toStringAsFixed(1)}°C' : '--'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ui.AppTextStyle.caption1
                        .of(context)
                        .toTabular
                        .copyWith(color: cs.onPrimary.withValues(alpha: 0.84)),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
              decoration: ShapeDecoration(
                color: wanUp
                    ? cs.onPrimary.withValues(alpha: 0.20)
                    : cs.errorContainer,
                shape: ui.AppShape.full,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 5,
                children: [
                  Container(
                    width: 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: wanUp ? cs.onPrimary : cs.error,
                      shape: BoxShape.circle,
                    ),
                  ),
                  Text(
                    wanUp ? '在线' : '离线',
                    style: ui.AppTextStyle.caption1
                        .of(context, emphasized: true)
                        .copyWith(
                          color: wanUp ? cs.onPrimary : cs.onErrorContainer,
                        ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      DashboardCardId.traffic => _buildTrafficCard(context, store, snap),
      DashboardCardId.clients => ui.OpenContainer<void>(
        transition: ui.OpenContainerTransition.zoom,
        closedShape: ui.AppShape.all(DashboardCorner.card),
        closedBuilder: (context, open) => DashboardCard(
          padding: const EdgeInsets.all(16),
          onPressed: open,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Row(
                children: [
                  ui.GlyphIcon(AppIcons.devices, size: 17, color: cs.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '在线终端',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ui.AppTextStyle.footnote
                          .of(context, emphasized: true)
                          .copyWith(color: cs.onSurfaceVariant),
                    ),
                  ),
                  ui.GlyphIcon(
                    ui.Glyphs.chevronForward,
                    size: 14,
                    color: cs.onSurfaceVariant,
                  ),
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                spacing: 4,
                children: [
                  Text(
                    '${snap.clients.length}',
                    style: ui.AppTextStyle.title1
                        .of(context, emphasized: true)
                        .toTabular,
                  ),
                  Text(
                    '台',
                    style: ui.AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
              Text(
                '无线 $wifiClients · 有线 $wiredClients',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ui.AppTextStyle.caption2
                    .of(context)
                    .toTabular
                    .copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ),
        openBuilder: (_, _) => ClientsPage(store: store),
      ),
      DashboardCardId.connections => ui.OpenContainer<void>(
        transition: ui.OpenContainerTransition.zoom,
        closedShape: ui.AppShape.all(DashboardCorner.card),
        closedBuilder: (context, open) => DashboardCard(
          padding: const EdgeInsets.all(16),
          onPressed: open,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Row(
                children: [
                  ui.GlyphIcon(
                    AppIcons.connections,
                    size: 17,
                    color: cs.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '实时连接',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: ui.AppTextStyle.footnote
                          .of(context, emphasized: true)
                          .copyWith(color: cs.onSurfaceVariant),
                    ),
                  ),
                  ui.GlyphIcon(
                    ui.Glyphs.chevronForward,
                    size: 14,
                    color: cs.onSurfaceVariant,
                  ),
                ],
              ),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                spacing: 4,
                children: [
                  Text(
                    '${snap.connections.count}',
                    style: ui.AppTextStyle.title1
                        .of(context, emphasized: true)
                        .toTabular,
                  ),
                  if (snap.connections.max > 0)
                    Flexible(
                      child: Text(
                        '/ ${snap.connections.max}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: ui.AppTextStyle.caption2
                            .of(context)
                            .toTabular
                            .copyWith(color: cs.onSurfaceVariant),
                      ),
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: 5),
                child: MiniMetricBar(
                  fraction: snap.connections.ratio,
                  color: snap.connections.ratio > 0.75
                      ? cs.warning
                      : cs.primary,
                ),
              ),
            ],
          ),
        ),
        openBuilder: (_, _) => ConnectionsPage(store: store),
      ),
      DashboardCardId.wireless => DashboardCard(
        padding: const EdgeInsets.all(16),
        onPressed: () => showWirelessSheet(context, store),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Row(
              children: [
                ui.GlyphIcon(AppIcons.wifi, size: 17, color: cs.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '无线网络',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ui.AppTextStyle.footnote
                        .of(context, emphasized: true)
                        .copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
                ui.GlyphIcon(
                  ui.Glyphs.chevronForward,
                  size: 14,
                  color: cs.onSurfaceVariant,
                ),
              ],
            ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              spacing: 4,
              children: [
                Text(
                  '${snap.radios.length}',
                  style: ui.AppTextStyle.title1
                      .of(context, emphasized: true)
                      .toTabular,
                ),
                Text(
                  '频段',
                  style: ui.AppTextStyle.caption1
                      .of(context)
                      .copyWith(color: cs.onSurfaceVariant),
                ),
              ],
            ),
            Text(
              '已连 $effectiveWifiCount 台',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: ui.AppTextStyle.caption2
                  .of(context)
                  .toTabular
                  .copyWith(color: cs.onSurfaceVariant),
            ),
          ],
        ),
      ),
      DashboardCardId.natUpnp => DashboardCard(
        padding: const EdgeInsets.all(16),
        onPressed: () => showNatUpnpSheet(context, store),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 8,
          children: [
            Row(
              children: [
                ui.GlyphIcon(AppIcons.shield, size: 17, color: cs.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'NAT / UPnP',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ui.AppTextStyle.footnote
                        .of(context, emphasized: true)
                        .copyWith(color: cs.onSurfaceVariant),
                  ),
                ),
                ui.GlyphIcon(
                  ui.Glyphs.chevronForward,
                  size: 14,
                  color: cs.onSurfaceVariant,
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: StatusPill(
                label: natDesc.label,
                tone: toneFromKey(natDesc.tone),
                showDot: true,
              ),
            ),
            ListenableBuilder(
              listenable: store.networkRevision,
              builder: (context, _) => Text(
                store.upnpRules.isNotEmpty
                    ? 'UPnP ${store.upnpRules.length} 条映射'
                    : (natInfo?.mappedIp ?? '点击检测与配置'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ui.AppTextStyle.caption2
                    .of(context)
                    .toTabular
                    .copyWith(color: cs.onSurfaceVariant),
              ),
            ),
          ],
        ),
      ),
      DashboardCardId.wan => _buildWanCard(context, store, snap, activeWan),
      DashboardCardId.systemLoad => _buildLoadCard(
        context,
        snap,
        cpuPct,
        memPct,
      ),
      DashboardCardId.ports => _buildPortsCard(context, snap),
      DashboardCardId.openclash => ListenableBuilder(
        listenable: store.appsRevision,
        builder: (context, _) => _buildOpenClashMiniCard(context, store),
      ),
      DashboardCardId.passwall => ListenableBuilder(
        listenable: store.appsRevision,
        builder: (context, _) => _buildPassWallMiniCard(context, store),
      ),
    };
  }

  Widget _buildPortsCard(BuildContext context, SnapshotResponse snap) {
    final cs = context.colorScheme;
    final allPorts = [...snap.ports, ...snap.usbPorts];
    return DashboardCard(
      padding: const EdgeInsets.all(18),
      onPressed: _openHardwarePortsSheet,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          CardSectionTitle(
            title: '网口与加速',
            glyph: AppIcons.ethernet,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 6,
              children: [
                StatusPill(
                  label:
                      '${snap.ports.where((p) => p.up).length}/${snap.ports.length} 连通',
                  tone: StatusTone.success,
                  compact: true,
                ),
                ui.GlyphIcon(
                  ui.Glyphs.chevronForward,
                  size: 15,
                  color: cs.onSurfaceVariant,
                ),
              ],
            ),
          ),
          if (allPorts.isNotEmpty)
            LayoutBuilder(
              builder: (context, constraints) {
                const gap = 8.0;
                final cols = constraints.maxWidth >= 320 ? 3 : 2;
                final tileW =
                    (constraints.maxWidth - gap * (cols - 1)) / cols;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final p in allPorts)
                      SizedBox(
                        width: tileW,
                        child: DashboardBlock(
                          radius: 15,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 9,
                          ),
                          fill: p.up
                              ? (p.isWan
                                    ? cs.primaryContainer
                                    : cs.successContainer)
                              : ui.SurfaceLevel.block.colorOf(cs),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 4,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  ui.GlyphIcon(
                                    p.isUsb ? AppIcons.usb : AppIcons.ethernet,
                                    size: 15,
                                    color: p.up
                                        ? (p.isWan
                                              ? cs.onPrimaryContainer
                                              : cs.onSuccessContainer)
                                        : cs.onSurfaceVariant,
                                  ),
                                  Container(
                                    width: 6.5,
                                    height: 6.5,
                                    decoration: BoxDecoration(
                                      color: p.up
                                          ? (p.isWan
                                                ? cs.primary
                                                : cs.success)
                                          : cs.outlineVariant,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                ],
                              ),
                              Text(
                                p.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ui.AppTextStyle.footnote
                                    .of(context, emphasized: true)
                                    .copyWith(
                                      color: p.up
                                          ? (p.isWan
                                                ? cs.onPrimaryContainer
                                                : cs.onSuccessContainer)
                                          : cs.onSurface,
                                    ),
                              ),
                              Text(
                                p.up ? FormatUtils.formatPortSpeed(p) : '未插线',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: ui.AppTextStyle.caption2
                                    .of(context)
                                    .toTabular
                                    .copyWith(
                                      color: p.up
                                          ? (p.isWan
                                                ? cs.onPrimaryContainer
                                                : cs.onSuccessContainer)
                                          : cs.onSurfaceVariant,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: _AccelMiniTile(
                  label: '流量加速',
                  value: snap.features.offload.enabled
                      ? snap.features.offload.label
                      : '未开启',
                  active: snap.features.offload.enabled,
                ),
              ),
              Expanded(
                child: _AccelMiniTile(
                  label: '拥塞控制',
                  value: (snap.features.congestion.mode ?? 'CUBIC')
                      .toUpperCase(),
                  active: snap.features.congestion.enabled,
                ),
              ),
              Expanded(
                child: _AccelMiniTile(
                  label: 'FullCone',
                  value: snap.features.fullcone.enabled ? '已开启' : '未开启',
                  active: snap.features.fullcone.enabled,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOpenClashMiniCard(BuildContext context, RouterStore store) {
    final cs = context.colorScheme;
    final oc = store.openClash;
    final ipInfo = store.proxyOutboundIp;
    final cleanCore = (oc.coreVersion ?? '').trim().replaceFirst(
      RegExp(r'^v'),
      '',
    );
    final cleanPlugin = (oc.pluginVersion ?? '').trim().replaceFirst(
      RegExp(r'^v'),
      '',
    );
    final cfgName = (oc.configPath ?? '').trim().isNotEmpty
        ? oc.configPath!.split('/').last
        : null;

    return ui.OpenContainer<void>(
      transition: ui.OpenContainerTransition.zoom,
      closedShape: ui.AppShape.all(DashboardCorner.card),
      closedBuilder: (context, open) => FlClashHeroDecorationCard(
        running: oc.running,
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            // Top row: OpenClash logo + status + versions + FlClash Liquid Glass start/stop switch
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: ui.PressRegion(
                    onTap: oc.installed ? open : null,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const OpenClashBrandIcon(size: 24, radius: 7),
                            Text(
                              'OpenClash',
                              style: ui.AppTextStyle.headline.of(context),
                            ),
                            StatusPill(
                              label: !oc.installed
                                  ? '未安装'
                                  : (oc.running ? '运行中' : '已停止'),
                              tone: !oc.installed
                                  ? StatusTone.muted
                                  : (oc.running
                                        ? StatusTone.success
                                        : StatusTone.muted),
                              showDot: oc.installed,
                              compact: true,
                            ),
                          ],
                        ),
                        if (oc.installed)
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              if (cleanCore.isNotEmpty)
                                StatusPill(
                                  label: '内核 $cleanCore',
                                  tone: StatusTone.info,
                                  compact: true,
                                ),
                              if (cleanPlugin.isNotEmpty)
                                StatusPill(
                                  label: '插件 $cleanPlugin',
                                  tone: StatusTone.muted,
                                  compact: true,
                                ),
                              if (cfgName != null && cfgName.isNotEmpty)
                                StatusPill(
                                  label: cfgName,
                                  tone: StatusTone.muted,
                                  compact: true,
                                ),
                            ],
                          )
                        else
                          Text(
                            '当前路由器未检测到 OpenClash 插件',
                            style: ui.AppTextStyle.caption1
                                .of(context)
                                .copyWith(color: cs.onSurfaceVariant),
                          ),
                      ],
                    ),
                  ),
                ),
                if (oc.installed)
                  FlClashStartToggleButton(
                    running: oc.running,
                    busy: _openClashBusy,
                    size: 68,
                    tooltip: oc.running ? '停止 OpenClash' : '启动 OpenClash',
                    onPressed: _openClashBusy
                        ? null
                        : () => _controlHomeOpenClash(
                            oc.running ? 'stop' : 'start',
                          ),
                  ),
              ],
            ),

            // Middle block: Proxy Outbound IP + Country badge + Org + quick refresh
            if (oc.installed)
              DashboardBlock(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                child: Row(
                  spacing: 10,
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: ShapeDecoration(
                        color: oc.running
                            ? cs.primary.withValues(alpha: 0.14)
                            : ui.SurfaceLevel.inset.colorOf(cs),
                        shape: ui.AppShape.all(13),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        oc.running ? (ipInfo?.badgeCode ?? 'IP') : '--',
                        style: ui.AppTextStyle.footnote
                            .of(context, emphasized: true)
                            .copyWith(
                              color: oc.running
                                  ? cs.primary
                                  : cs.onSurfaceVariant,
                            ),
                      ),
                    ),
                    Expanded(
                      child: ui.PressRegion(
                        onTap: (ipInfo?.ip ?? '').isNotEmpty
                            ? () => copyWithToast(context, '代理 IP', ipInfo!.ip)
                            : () => unawaited(
                                store.refreshProxyOutboundIp(force: true),
                              ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 2,
                          children: [
                            Text(
                              !oc.running
                                  ? '代理服务未运行'
                                  : (ipInfo != null && ipInfo.ip.isNotEmpty
                                        ? ipInfo.ip
                                        : (store.loadingProxyIp
                                              ? '正在检测出口代理 IP…'
                                              : '点击右侧刷新检测出口 IP')),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ui.AppTextStyle.subheadline
                                  .of(context, emphasized: true)
                                  .toTabular,
                            ),
                            Text(
                              !oc.running
                                  ? '点击右侧按钮即可启动核心'
                                  : (ipInfo != null
                                        ? [
                                            if (ipInfo.locationLabel.isNotEmpty)
                                              ipInfo.locationLabel,
                                            if (ipInfo.org.isNotEmpty)
                                              ipInfo.org,
                                          ].join(' · ')
                                        : '当前出口网络与归属地'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: ui.AppTextStyle.caption2
                                  .of(context)
                                  .copyWith(color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (oc.running)
                      ui.IconButton(
                        tooltip: '刷新代理 IP',
                        onPressed: store.loadingProxyIp
                            ? null
                            : () => unawaited(
                                store.refreshProxyOutboundIp(force: true),
                              ),
                        icon: store.loadingProxyIp
                            ? const ui.ActivityIndicator(size: 16)
                            : ui.GlyphIcon(
                                AppIcons.refresh,
                                size: 17,
                                color: cs.onSurfaceVariant,
                              ),
                      ),
                  ],
                ),
              ),

            // Bottom quick action buttons: Restart Core + Control Panel
            if (oc.installed)
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: ui.TonalButton(
                      label: _openClashBusy ? '处理中…' : '重启内核',
                      glyph: AppIcons.reset,
                      size: ui.TonalButtonSize.section,
                      onPressed: _openClashBusy
                          ? null
                          : () => _controlHomeOpenClash('restart'),
                    ),
                  ),
                  Expanded(
                    child: ui.FilledButton(
                      onPressed: open,
                      child: const Text('控制面板'),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
      openBuilder: (_, _) => OpenClashPage(store: store),
    );
  }

  Widget _buildPassWallMiniCard(BuildContext context, RouterStore store) {
    final cs = context.colorScheme;
    final pw = store.passWall;
    final cleanVer = (pw.version ?? '').trim().replaceFirst(RegExp(r'^v'), '');

    return ui.OpenContainer<void>(
      transition: ui.OpenContainerTransition.zoom,
      closedShape: ui.AppShape.all(DashboardCorner.card),
      closedBuilder: (context, open) => FlClashHeroDecorationCard(
        running: pw.running,
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: ui.PressRegion(
                    onTap: pw.installed ? open : null,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 8,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            const PassWallBrandIcon(size: 24, radius: 7),
                            Text(
                              pw.displayName,
                              style: ui.AppTextStyle.headline.of(context),
                            ),
                            StatusPill(
                              label: !pw.installed
                                  ? '未安装'
                                  : (pw.running ? '运行中' : '已停止'),
                              tone: !pw.installed
                                  ? StatusTone.muted
                                  : (pw.running
                                        ? StatusTone.success
                                        : StatusTone.muted),
                              showDot: pw.installed,
                              compact: true,
                            ),
                          ],
                        ),
                        if (pw.installed)
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              StatusPill(
                                label: '模式 ${pw.modeLabel}',
                                tone: StatusTone.info,
                                compact: true,
                              ),
                              if (pw.nodeCount > 0)
                                StatusPill(
                                  label: '节点 ${pw.nodeCount}',
                                  tone: StatusTone.muted,
                                  compact: true,
                                )
                              else if (cleanVer.isNotEmpty)
                                StatusPill(
                                  label: '插件 $cleanVer',
                                  tone: StatusTone.muted,
                                  compact: true,
                                ),
                            ],
                          )
                        else
                          Text(
                            '当前路由器未检测到 PassWall 插件',
                            style: ui.AppTextStyle.caption1
                                .of(context)
                                .copyWith(color: cs.onSurfaceVariant),
                          ),
                      ],
                    ),
                  ),
                ),
                if (pw.installed)
                  FlClashStartToggleButton(
                    running: pw.running,
                    busy: _passWallBusy,
                    size: 68,
                    tooltip: pw.running
                        ? '停止 ${pw.displayName}'
                        : '启动 ${pw.displayName}',
                    onPressed: _passWallBusy
                        ? null
                        : () => _controlHomePassWall(
                            pw.running ? 'stop' : 'start',
                          ),
                  ),
              ],
            ),
            if (pw.installed)
              DashboardBlock(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                onPressed: open,
                child: Row(
                  spacing: 10,
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: ShapeDecoration(
                        color: pw.running
                            ? cs.primary.withValues(alpha: 0.14)
                            : ui.SurfaceLevel.inset.colorOf(cs),
                        shape: ui.AppShape.all(13),
                      ),
                      alignment: Alignment.center,
                      child: ui.GlyphIcon(
                        AppIcons.globe,
                        size: 18,
                        color: pw.running ? cs.primary : cs.onSurfaceVariant,
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(
                            !pw.running
                                ? '代理服务未运行'
                                : (pw.tcpNodeLabel.isNotEmpty
                                      ? pw.tcpNodeLabel
                                      : '未选择 TCP 主节点'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ui.AppTextStyle.subheadline.of(
                              context,
                              emphasized: true,
                            ),
                          ),
                          Text(
                            !pw.running
                                ? '点击右侧按钮即可启动服务'
                                : 'TCP 主节点 · ${pw.modeLabel}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ui.AppTextStyle.caption2
                                .of(context)
                                .copyWith(color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    ui.GlyphIcon(
                      ui.Glyphs.chevronForward,
                      size: 15,
                      color: cs.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            if (pw.installed)
              Row(
                spacing: 8,
                children: [
                  Expanded(
                    child: ui.TonalButton(
                      label: _passWallBusy ? '处理中…' : '重启服务',
                      glyph: AppIcons.reset,
                      size: ui.TonalButtonSize.section,
                      onPressed: _passWallBusy
                          ? null
                          : () => _controlHomePassWall('restart'),
                    ),
                  ),
                  Expanded(
                    child: ui.FilledButton(
                      onPressed: open,
                      child: const Text('控制面板'),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
      openBuilder: (_, _) => PassWallPage(store: store),
    );
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;

    return ListenableBuilder(
      listenable: _viewListenable,
      builder: (context, _) {
        final snap = store.snapshot;
        final cs = context.colorScheme;
        final topPad = MediaQuery.paddingOf(context).top;
        final editing = store.dashboardEditing;

        if (snap == null) {
          if (store.loadingSnapshot || store.autoConnecting) {
            return const Center(child: ui.ActivityIndicator.page());
          }
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: DashboardCard(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 12,
                  children: [
                    Text(
                      store.lastError ?? '暂未获取到数据',
                      textAlign: TextAlign.center,
                      style: ui.AppTextStyle.subheadline.of(context),
                    ),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        if (store.lastError != null &&
                            ErrorCodeHint.resolve(store.lastError!) != null)
                          ui.TonalButton(
                            label: '排查提示',
                            onPressed: () => showErrorCodeDialog(
                              context,
                              message: store.lastError!,
                            ),
                          ),
                        ui.FilledButton(
                          onPressed: () => store.refreshSnapshot(
                            includeHistory: true,
                            showIndicator: true,
                          ),
                          child: const Text('重试'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final activeWan = store.activeWan;
        final wanUp = activeWan?.up ?? snap.wan.up;
        final natInfo = activeWan?.nat ?? snap.nat;
        final natDesc = FormatUtils.describeNat(
          natInfo,
          running: snap.natRunning,
        );
        final wifiClients = snap.clients.where((c) => c.isWifi).length;
        final wiredClients = snap.clients.length - wifiClients;
        final radioClientSum = snap.radios.fold<int>(
          0,
          (sum, r) => sum + r.clients,
        );
        final effectiveWifiCount = radioClientSum > 0
            ? radioClientSum
            : wifiClients;
        final cpuPct = store.effectiveCpuPercent;
        final memPct = snap.memory.percent;

        Widget slotFor(DashboardCardId id) {
          final card = _buildCardById(
            context,
            store,
            snap,
            id,
            activeWan: activeWan,
            wanUp: wanUp,
            natInfo: natInfo,
            natDesc: natDesc,
            wifiClients: wifiClients,
            wiredClients: wiredClients,
            effectiveWifiCount: effectiveWifiCount,
            cpuPct: cpuPct,
            memPct: memPct,
          );
          return KeyedSubtree(
            key: ValueKey(id),
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onLongPress: () {
                unawaited(HapticFeedback.mediumImpact());
                store.setDashboardEditing(true);
              },
              child: RepaintBoundary(child: card),
            ),
          );
        }

        // Pack consecutive half-width cards into 2-column Bento rows,
        // or smoothly animated 2D Bento board in edit mode (FlClash-identical).
        final cards = store.dashboardCards;
        final Widget bodyContent;
        if (cards.isEmpty) {
          bodyContent = DashboardCard(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
            child: Column(
              spacing: 12,
              children: [
                ui.GlyphIcon(
                  AppIcons.dashboard,
                  size: 32,
                  color: cs.onSurfaceVariant,
                ),
                Text('暂无主页卡片', style: ui.AppTextStyle.headline.of(context)),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 10,
                  children: [
                    ui.FilledButton(
                      onPressed: () =>
                          showAddDashboardCardSheet(context, store),
                      child: const Text('添加卡片'),
                    ),
                    ui.TonalButton(
                      label: '恢复默认',
                      onPressed: () => store.resetDashboardCards(),
                    ),
                  ],
                ),
              ],
            ),
          );
        } else if (editing) {
          bodyContent = _EditableBentoBoard(
            cards: cards,
            cardBuilder: (id) => _buildCardById(
              context,
              store,
              snap,
              id,
              activeWan: activeWan,
              wanUp: wanUp,
              natInfo: natInfo,
              natDesc: natDesc,
              wifiClients: wifiClients,
              wiredClients: wiredClients,
              effectiveWifiCount: effectiveWifiCount,
              cpuPct: cpuPct,
              memPct: memPct,
            ),
            onRemove: (id) {
              unawaited(HapticFeedback.lightImpact());
              unawaited(store.removeDashboardCard(id));
            },
            onSwap: (dragged, target) {
              unawaited(HapticFeedback.selectionClick());
              unawaited(store.moveDashboardCard(dragged, target));
            },
          );
        } else {
          final rows = <Widget>[];
          for (var i = 0; i < cards.length;) {
            final cur = cards[i];
            if (cur.isHalf && i + 1 < cards.length && cards[i + 1].isHalf) {
              rows.add(
                BentoTwoColumn(
                  left: slotFor(cur),
                  right: slotFor(cards[i + 1]),
                ),
              );
              i += 2;
            } else {
              rows.add(slotFor(cur));
              i += 1;
            }
            if (i < cards.length) {
              rows.add(const SizedBox(height: 12));
            }
          }
          bodyContent = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: rows,
          );
        }

        return ListView(
          controller: widget.controller,
          padding: EdgeInsets.fromLTRB(16, topPad + 8, 16, 114),
          children: [
            if (store.lastError != null) ...[
              Builder(
                builder: (context) {
                  final errText = store.lastError!;
                  final hasHint = ErrorCodeHint.resolve(errText) != null;
                  return DashboardBlock(
                    fill: cs.errorContainer,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    onPressed: hasHint
                        ? () => showErrorCodeDialog(context, message: errText)
                        : null,
                    child: Row(
                      spacing: 8,
                      children: [
                        Expanded(
                          child: Text(
                            errText,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ui.AppTextStyle.caption1
                                .of(context)
                                .copyWith(color: cs.onErrorContainer),
                          ),
                        ),
                        if (hasHint)
                          ui.TextButton(
                            onPressed: () =>
                                showErrorCodeDialog(context, message: errText),
                            child: const Text('说明'),
                          ),
                        ui.TextButton(
                          onPressed: () =>
                              store.refreshSnapshot(showIndicator: true),
                          child: const Text('重试'),
                        ),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
            ],
            if (snap.update.enabled &&
                store.hasMaofanUpdate &&
                !store.maofanUpdateBannerDismissed &&
                !editing) ...[
              DashboardCard(
                radius: 20,
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                onPressed: () {
                  dismissKeyboardFocus();
                  Navigator.of(context).push(
                    ui.CardPageRoute<void>(
                      builder: (_) => MaofanSettingsPage(store: store),
                    ),
                  );
                },
                child: Row(
                  spacing: 10,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: ShapeDecoration(
                        color: cs.primaryContainer,
                        shape: ui.AppShape.all(11),
                      ),
                      alignment: Alignment.center,
                      child: ui.GlyphIcon(
                        AppIcons.download,
                        size: 18,
                        color: cs.onPrimaryContainer,
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 1,
                        children: [
                          Text(
                            '发现 MaoFan 新版本 v${store.maofanLatestRelease!.version}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ui.AppTextStyle.footnote.of(
                              context,
                              emphasized: true,
                            ),
                          ),
                          Text(
                            '点击进入面板配置一键在线升级',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ui.AppTextStyle.caption2
                                .of(context)
                                .copyWith(color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    ui.IconButton(
                      tooltip: '暂不提示',
                      onPressed: store.dismissMaofanUpdateBanner,
                      icon: ui.GlyphIcon(
                        ui.Glyphs.close,
                        size: 15,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],
            bodyContent,
            const SizedBox(height: 16),
            if (!editing)
              Center(
                child: ui.TonalButton(
                  label: '编辑主页',
                  glyph: AppIcons.edit,
                  size: ui.TonalButtonSize.section,
                  onPressed: () {
                    unawaited(HapticFeedback.selectionClick());
                    store.setDashboardEditing(true);
                  },
                ),
              )
            else
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                spacing: 10,
                children: [
                  ui.TonalButton(
                    label: '添加卡片',
                    glyph: AppIcons.plus,
                    size: ui.TonalButtonSize.section,
                    onPressed: () => showAddDashboardCardSheet(context, store),
                  ),
                  ui.FilledButton(
                    onPressed: () => store.setDashboardEditing(false),
                    child: const Text('完成编辑'),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }

  Widget _buildTrafficCard(
    BuildContext context,
    RouterStore store,
    SnapshotResponse snap,
  ) {
    final cs = context.colorScheme;
    final downSplit = FormatUtils.splitRate(store.currentRate.rx);
    final upSplit = FormatUtils.splitRate(store.currentRate.tx);
    final todayTotal = snap.trafficStats.hourly.fold(
      ByteTotals.zero,
      (a, b) => ByteTotals(rx: a.rx + b.rx, tx: a.tx + b.tx),
    );
    final weekTotal = snap.trafficStats.daily.fold(
      ByteTotals.zero,
      (a, b) => ByteTotals(rx: a.rx + b.rx, tx: a.tx + b.tx),
    );

    final hourLabels = [
      for (var h = 0; h < snap.trafficStats.hourly.length; h++)
        '${h.toString().padLeft(2, '0')}时',
    ];
    final dayLabels = snap.trafficStats.dates
        .map((d) => d.length >= 10 ? d.substring(5) : d)
        .toList();

    return DashboardCard(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('网络流量', style: ui.AppTextStyle.headline.of(context)),
              ui.SegmentedControl<_TrafficMode>(
                size: ui.TonalButtonSize.compact,
                value: _trafficMode,
                segments: const [
                  (_TrafficMode.live, '实时'),
                  (_TrafficMode.today, '今日'),
                  (_TrafficMode.week, '7天'),
                ],
                onChanged: (m) => setState(() => _trafficMode = m),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _SpeedMetric(
                  label: '下行',
                  value: switch (_trafficMode) {
                    _TrafficMode.live => downSplit.value,
                    _TrafficMode.today =>
                      FormatUtils.formatBytes(todayTotal.rx),
                    _TrafficMode.week => FormatUtils.formatBytes(weekTotal.rx),
                  },
                  unit: _trafficMode == _TrafficMode.live ? downSplit.unit : '',
                  color: cs.primary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SpeedMetric(
                  label: '上行',
                  value: switch (_trafficMode) {
                    _TrafficMode.live => upSplit.value,
                    _TrafficMode.today => FormatUtils.formatBytes(todayTotal.tx),
                    _TrafficMode.week => FormatUtils.formatBytes(weekTotal.tx),
                  },
                  unit: _trafficMode == _TrafficMode.live ? upSplit.unit : '',
                  color: cs.success,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ui.PageTransitionSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (child, primary, secondary) =>
                ui.FadeThroughTransition(
                  animation: primary,
                  secondaryAnimation: secondary,
                  child: child,
                ),
            child: switch (_trafficMode) {
              _TrafficMode.live => DualTrafficChart(
                key: const ValueKey('live'),
                rxValues: store.rxSeries,
                txValues: store.txSeries,
                revision: store.historyRevision,
                capacity: 45,
                height: 118,
              ),
              _TrafficMode.today => DualBarChart(
                key: const ValueKey('today'),
                buckets: snap.trafficStats.hourly,
                labels: hourLabels,
                highlightIndex: snap.trafficStats.currentHour,
                height: 118,
              ),
              _TrafficMode.week => DualBarChart(
                key: const ValueKey('week'),
                buckets: snap.trafficStats.daily,
                labels: dayLabels,
                highlightIndex: snap.trafficStats.daily.isNotEmpty
                    ? snap.trafficStats.daily.length - 1
                    : null,
                height: 118,
              ),
            },
          ),
        ],
      ),
    );
  }

  Widget _buildWanCard(
    BuildContext context,
    RouterStore store,
    SnapshotResponse snap,
    WanItem? wan,
  ) {
    final cs = context.colorScheme;
    final ip = wan?.ip ?? snap.wan.ip;
    final gw = wan?.gateway ?? snap.wan.gateway;
    final lat = wan?.gatewayLatencyMs ?? snap.wan.gatewayLatencyMs;
    final ipv6 =
        wan?.ipv6Addr ?? wan?.ipv6 ?? snap.wan.ipv6Addr ?? snap.wan.ipv6;
    final proto = (wan?.proto ?? snap.wan.proto ?? 'WAN').toUpperCase();
    final isPub = FormatUtils.isPublicIpv4(ip);

    return ui.OpenContainer<void>(
      transition: ui.OpenContainerTransition.zoom,
      closedShape: ui.AppShape.all(DashboardCorner.card),
      closedBuilder: (context, open) => DashboardCard(
        padding: const EdgeInsets.all(18),
        onPressed: open,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            CardSectionTitle(
              title: '上网与接口',
              subtitle: '${wan?.name ?? snap.wan.name} · $proto',
              glyph: AppIcons.globe,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  if (wan != null)
                    ui.TonalButton(
                      label: _redialing ? '重连中' : '重连',
                      size: ui.TonalButtonSize.compact,
                      onPressed: _redialing ? null : () => _redialWan(wan),
                    ),
                  ui.GlyphIcon(
                    ui.Glyphs.chevronForward,
                    size: 15,
                    color: cs.onSurfaceVariant,
                  ),
                ],
              ),
            ),
            if (snap.wans.length > 1)
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final item in snap.wans)
                    ui.Chip(
                      label: '${item.label}${item.up ? '' : ' (断)'}',
                      selected: wan?.name == item.name,
                      onPressed: () => store.setSelectedWan(item.name),
                    ),
                ],
              ),
            DashboardBlock(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: Column(
                children: [
                  KeyValueRow(
                    label: 'IPv4',
                    value: ip ?? '未获取',
                    mono: true,
                    trailing: ip == null
                        ? null
                        : StatusPill(
                            label: isPub ? '公网' : '内网',
                            tone: isPub
                                ? StatusTone.success
                                : StatusTone.warning,
                          ),
                    onTap: ip == null
                        ? null
                        : () => copyWithToast(context, 'IPv4', ip),
                  ),
                  const ui.Divider(height: 1),
                  KeyValueRow(
                    label: '网关',
                    value: gw ?? '--',
                    mono: true,
                    trailing: lat == null
                        ? null
                        : StatusPill(
                            label: '${lat.toStringAsFixed(1)} ms',
                            tone: lat < 20
                                ? StatusTone.success
                                : lat < 60
                                ? StatusTone.warning
                                : StatusTone.error,
                          ),
                    onTap: gw == null
                        ? null
                        : () => copyWithToast(context, '网关', gw),
                  ),
                  if (ipv6 != null) ...[
                    const ui.Divider(height: 1),
                    KeyValueRow(
                      label: 'IPv6',
                      value: ipv6,
                      mono: true,
                      onTap: () => copyWithToast(context, 'IPv6', ipv6),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
      openBuilder: (_, _) => InterfacesPage(store: store),
    );
  }

  Widget _buildLoadCard(
    BuildContext context,
    SnapshotResponse snap,
    double cpuPct,
    double memPct,
  ) {
    final cs = context.colorScheme;
    final storage = snap.storage;
    final cpuTemp = snap.temperatures.cpu;
    final wifiTemp = snap.temperatures.wifi;

    Color tempColor(double? t) {
      if (t == null) return cs.onSurfaceVariant;
      if (t >= 78) return cs.error;
      if (t >= 65) return cs.warning;
      return cs.success;
    }

    return ui.OpenContainer<void>(
      transition: ui.OpenContainerTransition.zoom,
      closedShape: ui.AppShape.all(DashboardCorner.card),
      closedBuilder: (context, open) => DashboardCard(
        padding: const EdgeInsets.all(18),
        onPressed: open,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          CardSectionTitle(
            title: '系统负载',
            glyph: AppIcons.cpu,
            trailing: ui.GlyphIcon(
              ui.Glyphs.chevronForward,
              size: 15,
              color: cs.onSurfaceVariant,
            ),
          ),
          BentoTwoColumn(
            gap: 10,
            left: DashboardBlock(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    spacing: 6,
                    children: [
                      Text(
                        'CPU',
                        style: ui.AppTextStyle.caption1
                            .of(context, emphasized: true)
                            .copyWith(color: cs.onSurfaceVariant),
                      ),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            '${cpuPct.toStringAsFixed(0)}%',
                            style: ui.AppTextStyle.headline.of(context).toTabular,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SegmentMeter(percent: cpuPct),
                ],
              ),
            ),
            right: DashboardBlock(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    spacing: 6,
                    children: [
                      Text(
                        '内存',
                        style: ui.AppTextStyle.caption1
                            .of(context, emphasized: true)
                            .copyWith(color: cs.onSurfaceVariant),
                      ),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Text(
                            '${memPct.toStringAsFixed(0)}%',
                            style: ui.AppTextStyle.headline.of(context).toTabular,
                          ),
                        ),
                      ),
                    ],
                  ),
                  ui.LinearProgressIndicator(
                    value: (memPct / 100).clamp(0.0, 1.0),
                    minHeight: 6,
                  ),
                ],
              ),
            ),
          ),
          BentoTwoColumn(
            gap: 10,
            left: DashboardBlock(
              padding: const EdgeInsets.all(12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                spacing: 6,
                children: [
                  Text(
                    '温度',
                    style: ui.AppTextStyle.caption1
                        .of(context, emphasized: true)
                        .copyWith(color: cs.onSurfaceVariant),
                  ),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        wifiTemp != null && cpuTemp != null
                            ? '${cpuTemp.toStringAsFixed(0)}° / ${wifiTemp.toStringAsFixed(0)}°'
                            : (cpuTemp != null
                                  ? '${cpuTemp.toStringAsFixed(1)}°C'
                                  : '--'),
                        style: ui.AppTextStyle.subheadline
                            .of(context, emphasized: true)
                            .toTabular
                            .copyWith(color: tempColor(cpuTemp)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            right: DashboardBlock(
              padding: const EdgeInsets.all(12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                spacing: 6,
                children: [
                  Text(
                    '闪存',
                    style: ui.AppTextStyle.caption1
                        .of(context, emphasized: true)
                        .copyWith(color: cs.onSurfaceVariant),
                  ),
                  Flexible(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        storage != null
                            ? '${storage.percent.toStringAsFixed(0)}%'
                            : '--',
                        style: ui.AppTextStyle.subheadline
                            .of(context, emphasized: true)
                            .toTabular,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    ),
      openBuilder: (_, _) => RealtimeStatsPage(store: widget.store),
    );
  }
}

class _AccelMiniTile extends StatelessWidget {
  const _AccelMiniTile({
    required this.label,
    required this.value,
    required this.active,
  });

  final String label;
  final String value;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    return DashboardBlock(
      radius: 14,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      fill: active
          ? cs.primaryContainer.withValues(alpha: 0.42)
          : ui.SurfaceLevel.block.colorOf(cs),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 3,
        children: [
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ui.AppTextStyle.caption2
                .of(context)
                .copyWith(color: cs.onSurfaceVariant),
          ),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: ui.AppTextStyle.footnote
                .of(context, emphasized: true)
                .copyWith(color: active ? cs.primary : cs.onSurface),
          ),
        ],
      ),
    );
  }
}

class _SpeedMetric extends StatelessWidget {
  const _SpeedMetric({
    required this.label,
    required this.value,
    required this.unit,
    required this.color,
  });

  final String label;
  final String value;
  final String unit;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    return DashboardBlock(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Row(
            spacing: 6,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              Text(
                label,
                style: ui.AppTextStyle.caption1
                    .of(context, emphasized: true)
                    .copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            spacing: 4,
            children: [
              Flexible(
                child: Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: ui.AppTextStyle.title2
                      .of(context, emphasized: true)
                      .toTabular,
                ),
              ),
              if (unit.isNotEmpty)
                Text(
                  unit,
                  style: ui.AppTextStyle.caption1
                      .of(context, emphasized: true)
                      .copyWith(color: cs.onSurfaceVariant),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// FlClash-identical 2D editable Bento board with continuous jiggle/sway
/// animation (`_Sway`), drag-anywhere lift, and smooth `AnimatedPositioned`
/// slot reflow across 2-column & full-width cards.
class _EditableBentoBoard extends StatefulWidget {
  const _EditableBentoBoard({
    required this.cards,
    required this.cardBuilder,
    required this.onRemove,
    required this.onSwap,
  });

  final List<DashboardCardId> cards;
  final Widget Function(DashboardCardId id) cardBuilder;
  final ValueChanged<DashboardCardId> onRemove;
  final void Function(DashboardCardId dragged, DashboardCardId target) onSwap;

  @override
  State<_EditableBentoBoard> createState() => _EditableBentoBoardState();
}

class _EditableBentoBoardState extends State<_EditableBentoBoard>
    with SingleTickerProviderStateMixin {
  static const _swayLoop = Duration(milliseconds: 3600);
  static const _swaysPerLoop = [6, 7, 5];
  static const _swayTurn = 0.7 * math.pi / 180;
  static const _swayBob = 1.25;
  static const _swayPhaseStep = 1.7;
  static const _gap = 12.0;

  late final AnimationController _swayController = AnimationController(
    vsync: this,
    duration: _swayLoop,
  )..repeat();

  final Map<DashboardCardId, double> _measuredHeights = {};

  @override
  void dispose() {
    _swayController.dispose();
    super.dispose();
  }

  double _fallbackHeight(DashboardCardId id) => switch (id) {
    DashboardCardId.hero => 152,
    DashboardCardId.traffic => 236,
    DashboardCardId.ports => 232,
    DashboardCardId.wan => 188,
    DashboardCardId.systemLoad => 186,
    DashboardCardId.openclash => 214,
    DashboardCardId.passwall => 206,
    _ => 124,
  };

  void _updateHeight(DashboardCardId id, double height) {
    if (height <= 0) return;
    final prev = _measuredHeights[id];
    if (prev != null && (prev - height).abs() < 0.5) return;
    _measuredHeights[id] = height;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final halfW = (maxWidth - _gap) / 2;
        final slots = <DashboardCardId, Rect>{};

        var y = 0.0;
        final cards = widget.cards;
        for (var i = 0; i < cards.length;) {
          final cur = cards[i];
          if (cur.isHalf && i + 1 < cards.length && cards[i + 1].isHalf) {
            final next = cards[i + 1];
            final h1 = _measuredHeights[cur] ?? _fallbackHeight(cur);
            final h2 = _measuredHeights[next] ?? _fallbackHeight(next);
            final rowH = math.max(h1, h2);
            slots[cur] = Rect.fromLTWH(0, y, halfW, rowH);
            slots[next] = Rect.fromLTWH(halfW + _gap, y, halfW, rowH);
            y += rowH + _gap;
            i += 2;
          } else {
            final w = cur.isHalf ? halfW : maxWidth;
            final h = _measuredHeights[cur] ?? _fallbackHeight(cur);
            slots[cur] = Rect.fromLTWH(0, y, w, h);
            y += h + _gap;
            i += 1;
          }
        }
        final totalHeight = math.max(0.0, y - (cards.isEmpty ? 0 : _gap) + 8);

        return SizedBox(
          width: maxWidth,
          height: totalHeight,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              for (var index = 0; index < cards.length; index++)
                () {
                  final id = cards[index];
                  final rect = slots[id]!;
                  return AnimatedPositioned(
                    key: ValueKey('edit_${id.key}'),
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    left: rect.left,
                    top: rect.top,
                    width: rect.width,
                    child: _CardSway(
                      animation: _swayController,
                      phase: index * _swayPhaseStep,
                      cycle: _swaysPerLoop[index % _swaysPerLoop.length],
                      turnAmplitude: _swayTurn,
                      bobAmplitude: _swayBob,
                      child: _EditableDashboardSlot(
                        id: id,
                        width: rect.width,
                        onHeightMeasured: (h) => _updateHeight(id, h),
                        onRemove: () => widget.onRemove(id),
                        onSwapWith: (dragged) => widget.onSwap(dragged, id),
                        child: widget.cardBuilder(id),
                      ),
                    ),
                  );
                }(),
            ],
          ),
        );
      },
    );
  }
}

class _CardSway extends AnimatedWidget {
  const _CardSway({
    required Animation<double> animation,
    required this.phase,
    required this.cycle,
    required this.turnAmplitude,
    required this.bobAmplitude,
    required this.child,
  }) : super(listenable: animation);

  final double phase;
  final int cycle;
  final double turnAmplitude;
  final double bobAmplitude;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = (listenable as Animation<double>).value;
    final theta = t * 2 * math.pi * cycle + phase;
    final angle = math.sin(theta) * turnAmplitude;
    final dy = math.cos(theta * 0.5) * bobAmplitude;
    return Transform.translate(
      offset: Offset(0, dy),
      child: Transform.rotate(
        angle: angle,
        child: child,
      ),
    );
  }
}

class _MeasureHeight extends SingleChildRenderObjectWidget {
  const _MeasureHeight({required this.onChange, required super.child});
  final ValueChanged<double> onChange;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasureHeight(onChange);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderMeasureHeight renderObject,
  ) {
    renderObject.onChange = onChange;
  }
}

class _RenderMeasureHeight extends RenderProxyBox {
  _RenderMeasureHeight(this.onChange);
  ValueChanged<double> onChange;
  double? _lastH;

  @override
  void performLayout() {
    super.performLayout();
    final h = size.height;
    if (_lastH == null || (_lastH! - h).abs() >= 0.5) {
      _lastH = h;
      onChange(h);
    }
  }
}

/// FlClash-identical editable card wrapper: drag anywhere on the card
/// to lift & reorder with smooth 2D slot gliding, plus top-right `×` badge.
class _EditableDashboardSlot extends StatefulWidget {
  const _EditableDashboardSlot({
    required this.id,
    required this.width,
    required this.onHeightMeasured,
    required this.onRemove,
    required this.onSwapWith,
    required this.child,
  });

  final DashboardCardId id;
  final double width;
  final ValueChanged<double> onHeightMeasured;
  final VoidCallback onRemove;
  final ValueChanged<DashboardCardId> onSwapWith;
  final Widget child;

  @override
  State<_EditableDashboardSlot> createState() => _EditableDashboardSlotState();
}

class _EditableDashboardSlotState extends State<_EditableDashboardSlot> {
  bool _hover = false;

  Widget _buildEditableBody(BuildContext context, {bool showControls = true}) {
    final cs = context.colorScheme;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOutCubic,
      decoration: ShapeDecoration(
        shape: RoundedSuperellipseBorder(
          borderRadius: ui.AppRadius.all(DashboardCorner.card + 2),
          side: BorderSide(
            color: _hover ? cs.primary : cs.primary.withValues(alpha: 0.24),
            width: _hover ? 2.0 : 1.0,
          ),
        ),
      ),
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          IgnorePointer(child: widget.child),
          if (showControls)
            Positioned(
              top: 6,
              right: 6,
              child: ui.ElasticPress(
                child: ui.PressSurface(
                  fill: cs.errorContainer,
                  shape: ui.AppShape.circle,
                  onPressed: widget.onRemove,
                  child: Semantics(
                    button: true,
                    label: '移除 ${widget.id.label}',
                    child: SizedBox(
                      width: 28,
                      height: 28,
                      child: Center(
                        child: ui.GlyphIcon(
                          ui.Glyphs.close,
                          size: 13,
                          color: cs.onErrorContainer,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    return _MeasureHeight(
      onChange: widget.onHeightMeasured,
      child: DragTarget<DashboardCardId>(
        onWillAcceptWithDetails: (details) {
          if (details.data == widget.id) return false;
          if (!_hover) setState(() => _hover = true);
          widget.onSwapWith(details.data);
          return true;
        },
        onLeave: (_) {
          if (_hover) setState(() => _hover = false);
        },
        onAcceptWithDetails: (_) {
          if (_hover) setState(() => _hover = false);
        },
        builder: (context, _, _) {
          return LongPressDraggable<DashboardCardId>(
            data: widget.id,
            delay: const Duration(milliseconds: 110),
            onDragStarted: () => unawaited(HapticFeedback.mediumImpact()),
            feedback: SizedBox(
              width: widget.width,
              child: Transform.scale(
                scale: 1.03,
                child: DecoratedBox(
                  decoration: ShapeDecoration(
                    shape: ui.AppShape.all(DashboardCorner.card),
                    shadows: ui.dockShadows(cs),
                  ),
                  child: Opacity(
                    opacity: 0.94,
                    child: _buildEditableBody(context, showControls: false),
                  ),
                ),
              ),
            ),
            childWhenDragging: Opacity(
              opacity: 0.20,
              child: _buildEditableBody(context, showControls: false),
            ),
            child: _buildEditableBody(context),
          );
        },
      ),
    );
  }
}

/// FlClash Screenshot-1 floating bottom sheet for adding hidden/optional
/// cards onto the Home Dashboard.
class _AddDashboardCardSheet extends StatelessWidget {
  const _AddDashboardCardSheet({required this.store});

  final RouterStore store;

  ui.Glyph _glyphFor(DashboardCardId id) => switch (id) {
    DashboardCardId.hero => AppIcons.router,
    DashboardCardId.traffic => AppIcons.connections,
    DashboardCardId.clients => AppIcons.devices,
    DashboardCardId.connections => AppIcons.connections,
    DashboardCardId.wireless => AppIcons.wifi,
    DashboardCardId.natUpnp => AppIcons.shield,
    DashboardCardId.wan => AppIcons.globe,
    DashboardCardId.systemLoad => AppIcons.cpu,
    DashboardCardId.ports => AppIcons.ethernet,
    DashboardCardId.openclash => AppIcons.openclash,
    DashboardCardId.passwall => AppIcons.globe,
  };

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    return ListenableBuilder(
      listenable: store.dashboardLayoutRevision,
      builder: (context, _) {
        final available = store.availableDashboardCards;
        return FlClashSheetScaffold(
          title: '添加卡片',
          pillActions: [
            ui.IconButton(
              tooltip: '恢复默认',
              onPressed: () {
                unawaited(HapticFeedback.lightImpact());
                unawaited(store.resetDashboardCards());
                showToast(context, '已恢复默认卡片布局', level: ui.BannerLevel.success);
              },
              icon: const ui.GlyphIcon(AppIcons.reset, size: 19),
            ),
          ],
          children: [
            if (available.isEmpty)
              DashboardCard(
                radius: 22,
                padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20),
                child: Column(
                  spacing: 8,
                  children: [
                    ui.GlyphIcon(
                      ui.Glyphs.check,
                      size: 26,
                      color: cs.primary,
                    ),
                    Text(
                      '全部卡片均已添加',
                      style: ui.AppTextStyle.subheadline.of(
                        context,
                        emphasized: true,
                      ),
                    ),
                  ],
                ),
              )
            else ...[
              for (var i = 0; i < available.length; i += 2) ...[
                if (i > 0) const SizedBox(height: 10),
                BentoTwoColumn(
                  gap: 10,
                  left: _AddCardOptionTile(
                    id: available[i],
                    glyph: _glyphFor(available[i]),
                    onAdd: () {
                      unawaited(HapticFeedback.lightImpact());
                      unawaited(store.addDashboardCard(available[i]));
                      showToast(
                        context,
                        '已添加 ${available[i].label}',
                        level: ui.BannerLevel.success,
                      );
                    },
                  ),
                  right: i + 1 < available.length
                      ? _AddCardOptionTile(
                          id: available[i + 1],
                          glyph: _glyphFor(available[i + 1]),
                          onAdd: () {
                            unawaited(HapticFeedback.lightImpact());
                            unawaited(store.addDashboardCard(available[i + 1]));
                            showToast(
                              context,
                              '已添加 ${available[i + 1].label}',
                              level: ui.BannerLevel.success,
                            );
                          },
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ],
        );
      },
    );
  }
}

class _AddCardOptionTile extends StatelessWidget {
  const _AddCardOptionTile({
    required this.id,
    required this.glyph,
    required this.onAdd,
  });

  final DashboardCardId id;
  final ui.Glyph glyph;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    return DashboardCard(
      radius: 20,
      padding: const EdgeInsets.all(14),
      onPressed: onAdd,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: ShapeDecoration(
                  color: cs.primaryContainer,
                  shape: ui.AppShape.all(11),
                ),
                alignment: Alignment.center,
                child: switch (id) {
                  DashboardCardId.openclash => const OpenClashBrandIcon(
                    size: 24,
                    radius: 7,
                  ),
                  DashboardCardId.passwall => const PassWallBrandIcon(
                    size: 24,
                    radius: 7,
                  ),
                  _ => ui.GlyphIcon(
                    glyph,
                    size: 18,
                    color: cs.onPrimaryContainer,
                  ),
                },
              ),
              Container(
                width: 26,
                height: 26,
                decoration: ShapeDecoration(
                  color: ui.SurfaceLevel.block.colorOf(cs),
                  shape: ui.AppShape.circle,
                ),
                alignment: Alignment.center,
                child: ui.GlyphIcon(AppIcons.plus, size: 14, color: cs.primary),
              ),
            ],
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Text(
                id.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: ui.AppTextStyle.subheadline.of(
                  context,
                  emphasized: true,
                ),
              ),
              Text(
                id.isHalf ? '半宽卡片' : '全宽卡片',
                style: ui.AppTextStyle.caption2
                    .of(context)
                    .copyWith(color: cs.onSurfaceVariant),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// FlClash Screenshot-1 floating bottom sheet showing detailed hardware specs,
/// acceleration flags, thermal sensors, and physical Ethernet/USB ports.
class _HardwarePortsSheet extends StatelessWidget {
  const _HardwarePortsSheet({required this.store});

  final RouterStore store;

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    return ListenableBuilder(
      listenable: store.snapshotRevision,
      builder: (context, _) {
        final snap = store.snapshot;
        if (snap == null) return const SizedBox.shrink();
        final allPorts = [...snap.ports, ...snap.usbPorts];
        final cpuTemp = snap.temperatures.cpu;
        return FlClashSheetScaffold(
          title: snap.board.model,
          loading: store.busyNotifier,
          accentAction: ui.ElasticPress(
            child: ui.PressSurface(
              fill: cs.destructive,
              shape: ui.AppShape.full,
              onPressed: () async {
                final confirmed = await showConfirmDialog(
                  context,
                  title: '确认重启路由器',
                  message: '路由器将断开所有设备连接并重新启动，确定现在重启吗？',
                  confirmLabel: '确认重启',
                  destructive: true,
                );
                if (!confirmed || !context.mounted) return;
                final res = await store.rebootRouter();
                if (context.mounted) showActionToast(context, res);
              },
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 5,
                  children: [
                    ui.GlyphIcon(
                      AppIcons.power,
                      size: 16,
                      color: Color(0xFFFFFFFF),
                    ),
                    Text(
                      '重启',
                      style: TextStyle(
                        color: Color(0xFFFFFFFF),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          children: [
            // 2x2 Bento summary matching FlClash Screenshot 1
            BentoTwoColumn(
              gap: 10,
              left: SheetStatTile(
                value: snap.cpuCores != null ? '${snap.cpuCores} 核' : '--',
                label: snap.cpuFreqMhz != null
                    ? '${snap.cpuFreqMhz} MHz'
                    : '处理器',
              ),
              right: SheetStatTile(
                value: cpuTemp != null ? '${cpuTemp.toStringAsFixed(1)}°C' : '--',
                label: 'CPU 温度',
                valueColor: cpuTemp != null && cpuTemp >= 75
                    ? cs.warning
                    : null,
              ),
            ),
            const SizedBox(height: 10),
            BentoTwoColumn(
              gap: 10,
              left: SheetStatTile(
                value: '${snap.memory.percent.toStringAsFixed(0)}%',
                label:
                    '内存 ${FormatUtils.formatBytes(snap.memory.used)} / ${FormatUtils.formatBytes(snap.memory.total)}',
              ),
              right: SheetStatTile(
                value: '${snap.ports.where((p) => p.up).length}/${snap.ports.length}',
                label: '网口连通',
                valueColor: cs.success,
              ),
            ),
            const SizedBox(height: 16),
            SheetSectionCard(
              title: '系统与加速',
              children: [
                KeyValueRow(
                  label: '固件版本',
                  value: snap.board.release,
                ),
                const ui.Divider(height: 1),
                KeyValueRow(
                  label: '运行时长',
                  value: FormatUtils.formatUptime(snap.uptime),
                ),
                if (snap.storage != null) ...[
                  const ui.Divider(height: 1),
                  KeyValueRow(
                    label: '闪存空间',
                    value:
                        '${FormatUtils.formatBytes(snap.storage!.usedBytes)} / ${FormatUtils.formatBytes(snap.storage!.totalBytes)}',
                  ),
                ],
                const ui.Divider(height: 1),
                KeyValueRow(
                  label: '流量加速',
                  value: snap.features.offload.label,
                ),
                const ui.Divider(height: 1),
                KeyValueRow(
                  label: '拥塞控制',
                  value: (snap.features.congestion.mode ?? 'CUBIC')
                      .toUpperCase(),
                ),
                const ui.Divider(height: 1),
                KeyValueRow(
                  label: 'FullCone NAT',
                  value: snap.features.fullcone.enabled ? '已开启' : '未开启',
                ),
              ],
            ),
            if (snap.temperatures.wifiDetails.isNotEmpty) ...[
              const SizedBox(height: 16),
              SheetSectionCard(
                title: '温度传感器',
                padding: const EdgeInsets.all(14),
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (cpuTemp != null)
                        StatusPill(
                          label: 'CPU ${cpuTemp.toStringAsFixed(1)}°C',
                          tone: cpuTemp >= 75
                              ? StatusTone.warning
                              : StatusTone.success,
                        ),
                      for (final t in snap.temperatures.wifiDetails)
                        StatusPill(
                          label: '${t.band} ${t.temp.toStringAsFixed(1)}°C',
                          tone: t.temp >= 75
                              ? StatusTone.warning
                              : StatusTone.muted,
                        ),
                    ],
                  ),
                ],
              ),
            ],
            if (allPorts.isNotEmpty) ...[
              const SizedBox(height: 16),
              SheetSectionCard(
                title: '物理端口',
                padding: const EdgeInsets.all(14),
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final p in allPorts)
                        SizedBox(
                          width: 96,
                          child: DashboardBlock(
                            radius: 16,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 9,
                            ),
                            fill: p.up
                                ? (p.isWan
                                      ? cs.primaryContainer
                                      : cs.successContainer)
                                : ui.SurfaceLevel.block.colorOf(cs),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 4,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    ui.GlyphIcon(
                                      p.isUsb ? AppIcons.usb : AppIcons.ethernet,
                                      size: 15,
                                      color: p.up
                                          ? (p.isWan
                                                ? cs.onPrimaryContainer
                                                : cs.onSuccessContainer)
                                          : cs.onSurfaceVariant,
                                    ),
                                    Container(
                                      width: 6.5,
                                      height: 6.5,
                                      decoration: BoxDecoration(
                                        color: p.up
                                            ? (p.isWan
                                                  ? cs.primary
                                                  : cs.success)
                                            : cs.outlineVariant,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ],
                                ),
                                Text(
                                  p.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: ui.AppTextStyle.footnote
                                      .of(context, emphasized: true)
                                      .copyWith(
                                        color: p.up
                                            ? (p.isWan
                                                  ? cs.onPrimaryContainer
                                                  : cs.onSuccessContainer)
                                            : cs.onSurface,
                                      ),
                                ),
                                Text(
                                  FormatUtils.formatPortSpeed(p),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: ui.AppTextStyle.caption2
                                      .of(context)
                                      .toTabular
                                      .copyWith(
                                        color: p.up
                                            ? (p.isWan
                                                  ? cs.onPrimaryContainer
                                                        .opacity80
                                                  : cs.onSuccessContainer
                                                        .opacity80)
                                            : cs.onSurfaceVariant,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}
