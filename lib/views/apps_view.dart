import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart' as ui;
import 'package:prism_ui/prism_ui.dart' as ui;

import '../data/models.dart';
import '../data/router_store.dart';
import '../ui/app_icons.dart';
import '../ui/dashboard_chrome.dart';
import '../ui/perf_utils.dart';
import 'network_share_page.dart';
import 'openclash/openclash_workspace.dart';
import 'passwall/passwall_workspace.dart';
import 'router_file_manager_page.dart';
import 'ssh_terminal_page.dart';

export 'openclash/openclash_workspace.dart' show OpenClashPage;
export 'passwall/passwall_workspace.dart' show PassWallPage;

class AppsView extends StatefulWidget {
  const AppsView({
    super.key,
    required this.store,
    this.controller,
    this.pageController,
    this.activeTabListenable,
    this.tabIndex,
  });

  final RouterStore store;
  final ScrollController? controller;
  final PageController? pageController;
  final ValueListenable<int>? activeTabListenable;
  final int? tabIndex;

  @override
  State<AppsView> createState() => _AppsViewState();
}

class _AppsViewState extends State<AppsView> {
  bool _busyOpenClash = false;
  bool _busyPassWall = false;
  bool _busyShare = false;
  late TabVisibilityListenable _viewListenable;

  TabVisibilityListenable _createListenable() => TabVisibilityListenable(
    sources: [
      widget.store.appsRevision,
      widget.store.profilesRevision,
    ],
    pageController: widget.pageController,
    activeTabListenable: widget.activeTabListenable,
    tabIndex: widget.tabIndex,
  );

  @override
  void initState() {
    super.initState();
    _viewListenable = _createListenable();
  }

  @override
  void didUpdateWidget(covariant AppsView oldWidget) {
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

  Future<void> _controlOpenClash(String action) async {
    setState(() => _busyOpenClash = true);
    final res = await widget.store.controlOpenClash(action);
    if (mounted) {
      setState(() => _busyOpenClash = false);
      showActionToast(context, res);
    }
  }

  Future<void> _controlPassWall(String action) async {
    setState(() => _busyPassWall = true);
    final res = await widget.store.controlPassWall(action);
    if (mounted) {
      setState(() => _busyPassWall = false);
      showActionToast(context, res);
    }
  }

  Future<void> _controlNetworkShare(String action) async {
    setState(() => _busyShare = true);
    final res = await widget.store.controlNetworkShare(action);
    if (mounted) {
      setState(() => _busyShare = false);
      showActionToast(context, res);
    }
  }

  String _cleanVersion(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '未知';
    return raw.trim().replaceFirst(RegExp(r'^v'), '');
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    return ListenableBuilder(
      listenable: _viewListenable,
      builder: (context, _) {
        final cs = context.colorScheme;
        final topPad = MediaQuery.paddingOf(context).top;
        final oc = store.openClash;
        final pw = store.passWall;
        final ns = store.networkShare;
        final profile = store.activeProfile;
        final sshUser = profile?.username ?? store.username;
        final sshHost = profile?.cleanHost ??
            store.host.replaceFirst(RegExp(r'^https?://'), '');
        final sshPort = profile?.sshPort ?? 22;
        final authLabel = profile?.sshAuthMode == SshAuthMode.privateKey
            ? '私钥认证'
            : '密码认证';

        return ListView(
          controller: widget.controller,
          padding: EdgeInsets.fromLTRB(16, topPad + 8, 16, 114),
          children: [
            // Top App Feature: Native SSH Command Line Terminal
            ui.OpenContainer<void>(
              transition: ui.OpenContainerTransition.zoom,
              closedShape: ui.AppShape.all(DashboardCorner.card),
              closedBuilder: (context, open) => DashboardCard(
                padding: const EdgeInsets.all(18),
                onPressed: open,
                child: Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: ShapeDecoration(
                        color: cs.primaryContainer,
                        shape: ui.AppShape.all(16),
                      ),
                      alignment: Alignment.center,
                      child: ui.GlyphIcon(
                        AppIcons.ssh,
                        size: 25,
                        color: cs.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [
                          Row(
                            spacing: 8,
                            children: [
                              Text(
                                'SSH 命令行',
                                style: ui.AppTextStyle.headline.of(context),
                              ),
                              StatusPill(
                                label: authLabel,
                                tone: StatusTone.info,
                                compact: true,
                              ),
                            ],
                          ),
                          Text(
                            '$sshUser@$sshHost:$sshPort',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: ui.AppTextStyle.caption1
                                .of(context)
                                .toTabular
                                .copyWith(color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    ),
                    ui.GlyphIcon(
                      ui.Glyphs.chevronForward,
                      size: 16,
                      color: cs.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
              openBuilder: (_, _) => SshTerminalPage(store: store),
            ),
            const SizedBox(height: 12),
            ui.OpenContainer<void>(
              transition: ui.OpenContainerTransition.zoom,
              closedShape: ui.AppShape.all(DashboardCorner.card),
              closedBuilder: (context, open) => DashboardCard(
                onPressed: open,
                child: Row(
                  spacing: 14,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      alignment: Alignment.center,
                      decoration: ShapeDecoration(
                        color: cs.primaryContainer,
                        shape: ui.AppShape.all(16),
                      ),
                      child: ui.GlyphIcon(
                        AppIcons.folderShare,
                        size: 25,
                        color: cs.onPrimaryContainer,
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [
                          Text('文件管理', style: ui.AppTextStyle.headline.of(context)),
                          Text(
                            '查看、编辑和传输路由器文件',
                            style: ui.AppTextStyle.caption1.of(context).copyWith(
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    ui.GlyphIcon(
                      ui.Glyphs.chevronForward,
                      size: 16,
                      color: cs.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
              openBuilder: (_, _) => RouterFileManagerPage(store: store),
            ),

            // Installed-only App #1: OpenClash (strictly 2 version pills below title)
            if (oc.installed) ...[
              const SizedBox(height: 12),
              ui.OpenContainer<void>(
                transition: ui.OpenContainerTransition.zoom,
                closedShape: ui.AppShape.all(DashboardCorner.card),
                closedBuilder: (context, open) => DashboardCard(
                  padding: const EdgeInsets.all(18),
                  onPressed: open,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: ShapeDecoration(
                              color: oc.running
                                  ? cs.primaryContainer.withValues(alpha: 0.45)
                                  : ui.SurfaceLevel.block.colorOf(cs),
                              shape: ui.AppShape.all(16),
                            ),
                            alignment: Alignment.center,
                            child: const OpenClashBrandIcon(
                              size: 36,
                              radius: 11,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 6,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      'OpenClash',
                                      style: ui.AppTextStyle.headline.of(
                                        context,
                                      ),
                                    ),
                                    StatusPill(
                                      label: oc.running ? '运行中' : '已停止',
                                      tone: oc.running
                                          ? StatusTone.success
                                          : StatusTone.muted,
                                      showDot: true,
                                    ),
                                  ],
                                ),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    StatusPill(
                                      label:
                                          '内核 ${_cleanVersion(oc.coreVersion)}',
                                      tone: StatusTone.info,
                                      compact: true,
                                    ),
                                    StatusPill(
                                      label:
                                          '插件 ${_cleanVersion(oc.pluginVersion)}',
                                      tone: StatusTone.muted,
                                      compact: true,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          ui.Switch(
                            value: oc.running,
                            onChanged: _busyOpenClash
                                ? null
                                : (v) => _controlOpenClash(
                                    v ? 'start' : 'stop',
                                  ),
                          ),
                        ],
                      ),
                      if (oc.running)
                        Row(
                          spacing: 8,
                          children: [
                            Expanded(
                              child: ui.TonalButton(
                                label: _busyOpenClash ? '处理中' : '重启核心',
                                glyph: AppIcons.refresh,
                                size: ui.TonalButtonSize.section,
                                onPressed: _busyOpenClash
                                    ? null
                                    : () => _controlOpenClash('restart'),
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
              ),
            ],

            // Installed-only App #2: PassWall / PassWall 2 (same visual card language as OpenClash)
            if (pw.installed) ...[
              const SizedBox(height: 12),
              ui.OpenContainer<void>(
                transition: ui.OpenContainerTransition.zoom,
                closedShape: ui.AppShape.all(DashboardCorner.card),
                closedBuilder: (context, open) => DashboardCard(
                  padding: const EdgeInsets.all(18),
                  onPressed: open,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: ShapeDecoration(
                              color: pw.running
                                  ? cs.primaryContainer.withValues(alpha: 0.45)
                                  : ui.SurfaceLevel.block.colorOf(cs),
                              shape: ui.AppShape.all(16),
                            ),
                            alignment: Alignment.center,
                            child: const PassWallBrandIcon(
                              size: 36,
                              radius: 11,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 6,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      pw.displayName,
                                      style: ui.AppTextStyle.headline.of(
                                        context,
                                      ),
                                    ),
                                    StatusPill(
                                      label: pw.running ? '运行中' : '已停止',
                                      tone: pw.running
                                          ? StatusTone.success
                                          : StatusTone.muted,
                                      showDot: true,
                                    ),
                                  ],
                                ),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    StatusPill(
                                      label: '模式 ${pw.modeLabel}',
                                      tone: StatusTone.info,
                                      compact: true,
                                    ),
                                    StatusPill(
                                      label: pw.nodeCount > 0
                                          ? '节点 ${pw.nodeCount}'
                                          : '插件 ${_cleanVersion(pw.version)}',
                                      tone: StatusTone.muted,
                                      compact: true,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          ui.Switch(
                            value: pw.running,
                            onChanged: _busyPassWall
                                ? null
                                : (v) => _controlPassWall(
                                    v ? 'start' : 'stop',
                                  ),
                          ),
                        ],
                      ),
                      if (pw.running)
                        Row(
                          spacing: 8,
                          children: [
                            Expanded(
                              child: ui.TonalButton(
                                label: _busyPassWall ? '处理中' : '重启服务',
                                glyph: AppIcons.refresh,
                                size: ui.TonalButtonSize.section,
                                onPressed: _busyPassWall
                                    ? null
                                    : () => _controlPassWall('restart'),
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
              ),
            ],

            // Installed-only App #2: Network Share (Samba4 / ksmbd / Samba)
            if (ns.installed) ...[
              const SizedBox(height: 12),
              ui.OpenContainer<void>(
                transition: ui.OpenContainerTransition.zoom,
                closedShape: ui.AppShape.all(DashboardCorner.card),
                closedBuilder: (context, open) => DashboardCard(
                  padding: const EdgeInsets.all(18),
                  onPressed: open,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: ShapeDecoration(
                              color: const Color(0xFF10B981).withValues(
                                alpha: ns.running ? 0.18 : 0.10,
                              ),
                              shape: ui.AppShape.all(16),
                            ),
                            alignment: Alignment.center,
                            child: ui.GlyphIcon(
                              AppIcons.folderShare,
                              size: 24,
                              color: ns.running
                                  ? const Color(0xFF10B981)
                                  : cs.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 6,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(
                                      '网络共享',
                                      style: ui.AppTextStyle.headline.of(
                                        context,
                                      ),
                                    ),
                                    StatusPill(
                                      label: ns.running ? '运行中' : '已停止',
                                      tone: ns.running
                                          ? StatusTone.success
                                          : StatusTone.muted,
                                      showDot: true,
                                    ),
                                  ],
                                ),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  children: [
                                    StatusPill(
                                      label: ns.backend.label,
                                      tone: StatusTone.info,
                                      compact: true,
                                    ),
                                    StatusPill(
                                      label: '${ns.shares.length} 个目录',
                                      tone: StatusTone.muted,
                                      compact: true,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          ui.Switch(
                            value: ns.running,
                            onChanged: _busyShare
                                ? null
                                : (v) => _controlNetworkShare(
                                    v ? 'start' : 'stop',
                                  ),
                          ),
                        ],
                      ),
                      Row(
                        spacing: 8,
                        children: [
                          if (ns.running)
                            Expanded(
                              child: ui.TonalButton(
                                label: _busyShare ? '处理中' : '重启共享',
                                glyph: AppIcons.refresh,
                                size: ui.TonalButtonSize.section,
                                onPressed: _busyShare
                                    ? null
                                    : () => _controlNetworkShare('restart'),
                              ),
                            ),
                          Expanded(
                            child: ui.FilledButton(
                              onPressed: open,
                              child: const Text('管理共享'),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                openBuilder: (_, _) => NetworkSharePage(store: store),
              ),
            ],
            // First-ever scan (no cached apps yet): show FlClash bouncing loader
            if (!oc.installed &&
                !pw.installed &&
                !ns.installed &&
                (store.loadingApps || !store.appsEverLoaded)) ...[
              const SizedBox(height: 44),
              const Center(child: ui.ActivityIndicator.page()),
            ],
          ],
        );
      },
    );
  }
}
