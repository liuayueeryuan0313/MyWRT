import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart' as ui;
import 'package:prism_ui/prism_ui.dart' as ui;

import '../data/format_utils.dart';
import '../data/models.dart';
import '../data/router_store.dart';
import '../ui/app_icons.dart';
import '../ui/dashboard_chrome.dart';
import 'router_manager_sheet.dart';

/// Top-right Settings screen: App Settings only (appearance, refresh interval,
/// multi-router quick management, and MyWRT app version info).
class AppSettingsPage extends StatefulWidget {
  const AppSettingsPage({super.key, required this.store});

  final RouterStore store;

  @override
  State<AppSettingsPage> createState() => _AppSettingsPageState();
}

class _AppSettingsPageState extends State<AppSettingsPage> {
  Future<void> _confirmLogout() async {
    dismissKeyboardFocus();
    final ok = await showConfirmDialog(
      context,
      title: '断开当前会话',
      message: '退出当前登录并返回登录页？',
      confirmLabel: '退出',
    );
    if (!ok || !mounted) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    await widget.store.logout();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final cs = context.colorScheme;
    final listenable = Listenable.merge([
      store.appRevision,
      store.profilesRevision,
    ]);

    return ui.PrismScaffold(
      backgroundColor: ui.SurfaceLevel.page.colorOf(cs),
      bar: RouterScaffoldBar(
        showBack: true,
        title: const Text('应用设置'),
        loading: store.busyNotifier,
      ),
      body: ListenableBuilder(
        listenable: listenable,
        builder: (context, _) {
          final topPad = MediaQuery.paddingOf(context).top;
          return ListView(
            padding: EdgeInsets.fromLTRB(16, topPad + 10, 16, 40),
            children: [
              _buildAppSettings(context, store),
            ],
          );
        },
      ),
    );
  }

  Widget _buildAppSettings(BuildContext context, RouterStore store) {
    final cs = context.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        DashboardCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              const CardSectionTitle(title: '外观', glyph: AppIcons.palette),
              ui.SegmentedControl<String>(
                size: ui.TonalButtonSize.section,
                stretches: true,
                value: store.themeModeKey,
                segments: const [
                  ('system', '跟随系统'),
                  ('light', '浅色'),
                  ('dark', '深色'),
                ],
                onChanged: store.setThemeModeKey,
              ),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final (name, argb) in themeSeedPresets)
                    _SeedSwatch(
                      label: name,
                      color: Color(argb),
                      selected: store.seedArgb == argb,
                      onTap: () => store.setSeedArgb(argb),
                    ),
                ],
              ),
              ui.SegmentedControl<String>(
                size: ui.TonalButtonSize.compact,
                stretches: true,
                value: store.colorStyleKey,
                segments: const [
                  ('vivid', '鲜艳'),
                  ('soft', '柔和'),
                  ('tinted', '轻染'),
                  ('monochrome', '单色'),
                ],
                onChanged: store.setColorStyleKey,
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Text(
                    '液态玻璃',
                    style: ui.AppTextStyle.footnote
                        .of(context, emphasized: true)
                        .copyWith(color: cs.onSurfaceVariant),
                  ),
                  ui.SegmentedControl<String>(
                    size: ui.TonalButtonSize.compact,
                    stretches: true,
                    value: store.glassQualityKey,
                    segments: const [
                      ('standard', '标准'),
                      ('ultra', '超清'),
                      ('off', '关闭'),
                    ],
                    onChanged: store.setGlassQualityKey,
                  ),
                ],
              ),
              DashboardBlock(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'OLED 纯黑深色背景',
                        style: ui.AppTextStyle.subheadline.of(
                          context,
                          emphasized: true,
                        ),
                      ),
                    ),
                    ui.Switch(
                      value: store.pureBlack,
                      onChanged: store.setPureBlack,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        DashboardCard(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Row(
                children: [
                  Text(
                    '刷新周期',
                    style: ui.AppTextStyle.headline.of(context),
                  ),
                  const Spacer(),
                  StatusPill(
                    label: '${store.refreshSeconds} 秒',
                    tone: StatusTone.info,
                  ),
                ],
              ),
              ui.Slider(
                value: store.refreshSeconds.toDouble(),
                min: 2,
                max: 15,
                divisions: 13,
                label: '${store.refreshSeconds}s',
                onChanged: (v) => store.setRefreshSeconds(v.round()),
              ),
            ],
          ),
        ),
        DashboardCard(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
          child: Column(
            children: [
              _SettingsNavRow(
                glyph: AppIcons.router,
                title: '已保存路由器管理',
                trailingText: '${store.routerProfiles.length} 台',
                onTap: () => showRouterManagerSheet(context, store),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16),
                child: ui.Divider(height: 1),
              ),
              ui.ListRow(
                leading: Container(
                  width: 34,
                  height: 34,
                  decoration: ShapeDecoration(
                    color: ui.SurfaceLevel.block.colorOf(cs),
                    shape: ui.AppShape.all(11),
                  ),
                  alignment: Alignment.center,
                  child: ui.GlyphIcon(
                    AppIcons.cpu,
                    size: 18,
                    color: cs.primary,
                  ),
                ),
                title: const Text('应用版本'),
                trailing: Text(
                  'MyWRT ${store.appVersionLabel}',
                  style: ui.AppTextStyle.caption1
                      .of(context)
                      .toTabular
                      .copyWith(color: cs.onSurfaceVariant),
                ),
              ),
            ],
          ),
        ),
        DashboardCard(
          padding: const EdgeInsets.all(16),
          child: SizedBox(
            height: 46,
            child: ui.OutlinedButton(
              onPressed: _confirmLogout,
              child: const Text('断开当前会话 / 返回登录页'),
            ),
          ),
        ),
      ],
    );
  }
}

class _SettingsNavRow extends StatelessWidget {
  const _SettingsNavRow({
    required this.glyph,
    required this.title,
    this.trailingText = '',
    required this.onTap,
  });

  final ui.Glyph glyph;
  final String title;
  final String trailingText;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    return ui.PressSurface(
      fill: const Color(0x00000000),
      shape: ui.AppShape.all(20),
      onPressed: onTap,
      child: ui.ListRow(
        leading: Container(
          width: 34,
          height: 34,
          decoration: ShapeDecoration(
            color: ui.SurfaceLevel.block.colorOf(cs),
            shape: ui.AppShape.all(11),
          ),
          alignment: Alignment.center,
          child: ui.GlyphIcon(glyph, size: 18, color: cs.primary),
        ),
        title: Text(title),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 6,
          children: [
            if (trailingText.isNotEmpty)
              Text(
                trailingText,
                style: ui.AppTextStyle.caption1
                    .of(context)
                    .toTabular
                    .copyWith(color: cs.onSurfaceVariant),
              ),
            ui.GlyphIcon(
              ui.Glyphs.chevronForward,
              size: 16,
              color: cs.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _SeedSwatch extends StatelessWidget {
  const _SeedSwatch({
    required this.label,
    required this.color,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final Color color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    return ui.PressRegion(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: ShapeDecoration(
              color: color,
              shape: ui.AppShape.all(13).copyWith(
                side: selected
                    ? BorderSide(color: cs.onSurface, width: 2.2)
                    : BorderSide.none,
              ),
            ),
            alignment: Alignment.center,
            child: selected
                ? const ui.GlyphIcon(
                    ui.Glyphs.check,
                    size: 16,
                    color: Color(0xFFFFFFFF),
                  )
                : null,
          ),
          Text(
            label,
            style: ui.AppTextStyle.caption2
                .of(context, emphasized: selected)
                .copyWith(
                  color: selected ? cs.onSurface : cs.onSurfaceVariant,
                ),
          ),
        ],
      ),
    );
  }
}

// ============================================================================
// Services Secondary Page (uses Prism UI SliverCollapsibleGroups + PopupMenu)
// ============================================================================

class ServicesPage extends StatefulWidget {
  const ServicesPage({super.key, required this.store});

  final RouterStore store;

  @override
  State<ServicesPage> createState() => _ServicesPageState();
}

class _ServicesPageState extends State<ServicesPage> {
  String _query = '';
  String? _busyService;

  static const _coreNames = {
    'openclash',
    'homeproxy',
    'mihomo',
    'sing-box',
    'maofan-collector',
    'miniupnpd',
    'dnsmasq',
    'firewall',
    'network',
    'dropbear',
    'uhttpd',
    'adguardhome',
    'mosdns',
    'tailscale',
    'zerotier',
  };

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 220), () {
      if (mounted && widget.store.services.isEmpty) {
        unawaited(widget.store.refreshSystem(showIndicator: true));
      }
    });
  }

  Future<void> _control(RouterService svc, String action) async {
    setState(() => _busyService = svc.name);
    final res = await widget.store.controlService(svc.name, action);
    if (mounted) {
      setState(() => _busyService = null);
      showActionToast(context, res);
    }
  }

  String _statusFilter = 'all';

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final cs = context.colorScheme;
    return ui.PrismScaffold(
      bar: RouterScaffoldBar(
        showBack: true,
        title: const Text('系统服务'),
        loading: store.busyNotifier,
        pillActions: [
          BarRefreshIconButton(
            busy: store.busyNotifier,
            onPressed: () =>
                unawaited(store.refreshSystem(showIndicator: true)),
          ),
        ],
        menuItemsBuilder: () => [
          ui.PopupMenuItem(
            label: '状态筛选',
            glyph: AppIcons.filter,
            subItems: [
              for (final f in const [
                ('all', '全部服务'),
                ('running', '仅运行中'),
                ('stopped', '仅已停止'),
              ])
                ui.PopupMenuItem(
                  label: f.$2,
                  checked: _statusFilter == f.$1,
                  onPressed: () => setState(() => _statusFilter = f.$1),
                ),
            ],
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: store.systemRevision,
        builder: (context, _) {
          final topPad = MediaQuery.paddingOf(context).top;
          if (store.loadingSystem && store.services.isEmpty) {
            return Padding(
              padding: EdgeInsets.only(top: topPad),
              child: const DashboardSkeletonList(),
            );
          }
          final q = _query.trim().toLowerCase();
          final all = store.services.where((s) {
            if (_statusFilter == 'running' && !s.running) return false;
            if (_statusFilter == 'stopped' && s.running) return false;
            return q.isEmpty || s.name.toLowerCase().contains(q);
          }).toList();
          final core = all.where((s) => _coreNames.contains(s.name)).toList();
          final running = all
              .where((s) => !_coreNames.contains(s.name) && s.running)
              .toList();
          final stopped = all
              .where((s) => !_coreNames.contains(s.name) && !s.running)
              .toList();

          final buckets = <(String key, String label, List<RouterService> list)>[
            if (core.isNotEmpty) ('core', '核心服务', core),
            if (running.isNotEmpty) ('running', '运行中', running),
            if (stopped.isNotEmpty) ('stopped', '已停止', stopped),
          ];

          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(16, topPad + 8, 16, 4),
                sliver: SliverToBoxAdapter(
                  child: DashboardCard(
                    padding: const EdgeInsets.all(10),
                    radius: 22,
                    child: ui.SearchField(
                      hintText: '搜索服务',
                      fill: ui.SurfaceLevel.block.colorOf(cs),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                  ),
                ),
              ),
              if (buckets.isEmpty)
                SliverPadding(
                  padding: const EdgeInsets.all(20),
                  sliver: SliverToBoxAdapter(
                    child: Center(
                      child: Text(
                        '暂无匹配服务',
                        style: ui.AppTextStyle.footnote
                            .of(context)
                            .copyWith(color: cs.onSurfaceVariant),
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
                  sliver: ui.SliverCollapsibleGroups(
                    initiallyExpanded: true,
                    estimatedItemExtent: 64,
                    groups: [
                      for (final b in buckets)
                        ui.CollapsibleGroup(
                          key: b.$1,
                          label: b.$2,
                          itemCount: b.$3.length,
                        ),
                    ],
                    itemBuilder: (context, groupIdx, itemIdx) {
                      final svc = buckets[groupIdx].$3[itemIdx];
                      final busy = _busyService == svc.name;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: DashboardCard(
                          radius: 20,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: svc.running
                                      ? cs.success
                                      : cs.outlineVariant,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  spacing: 2,
                                  children: [
                                    Text(
                                      svc.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: ui.AppTextStyle.subheadline.of(
                                        context,
                                        emphasized: true,
                                      ),
                                    ),
                                    Text(
                                      '${svc.running ? '运行中' : '已停止'} · ${svc.enabled ? '自启' : '手动'}',
                                      style: ui.AppTextStyle.caption2
                                          .of(context)
                                          .copyWith(color: cs.onSurfaceVariant),
                                    ),
                                  ],
                                ),
                              ),
                              if (busy)
                                const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 10),
                                  child: ui.ActivityIndicator(size: 18),
                                )
                              else
                                ui.PopupAnchor(
                                  targetBuilder: (open) => ui.TonalButton(
                                    label: svc.running ? '管理' : '启动',
                                    size: ui.TonalButtonSize.compact,
                                    onPressed: open,
                                  ),
                                  popupBuilder: (_) => ui.PopupMenu(
                                    items: [
                                      ui.PopupMenuItem(
                                        label: svc.running ? '重启' : '启动',
                                        glyph: svc.running
                                            ? AppIcons.refresh
                                            : AppIcons.play,
                                        onPressed: () => _control(
                                          svc,
                                          svc.running ? 'restart' : 'start',
                                        ),
                                      ),
                                      if (svc.running)
                                        ui.PopupMenuItem(
                                          label: '停止',
                                          glyph: AppIcons.power,
                                          danger: true,
                                          onPressed: () =>
                                              _control(svc, 'stop'),
                                        ),
                                      ui.PopupMenuItem(
                                        label: svc.enabled ? '关闭自启' : '开启自启',
                                        glyph: AppIcons.bolt,
                                        onPressed: () => _control(
                                          svc,
                                          svc.enabled ? 'disable' : 'enable',
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

// ============================================================================
// System Log Secondary Page (lazy SliverPrismList)
// ============================================================================

class SyslogPage extends StatefulWidget {
  const SyslogPage({super.key, required this.store});

  final RouterStore store;

  @override
  State<SyslogPage> createState() => _SyslogPageState();
}

class _SyslogPageState extends State<SyslogPage> {
  String _query = '';

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(const Duration(milliseconds: 220), () {
      if (mounted && widget.store.syslog.isEmpty) {
        unawaited(widget.store.refreshSystem(showIndicator: true));
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final cs = context.colorScheme;
    return ui.PrismScaffold(
      bar: RouterScaffoldBar(
        showBack: true,
        title: const Text('系统日志'),
        loading: store.busyNotifier,
        pillActions: [
          BarRefreshIconButton(
            busy: store.busyNotifier,
            onPressed: () =>
                unawaited(store.refreshSystem(showIndicator: true)),
          ),
        ],
        menuItemsBuilder: () => [
          ui.PopupMenuItem(
            label: '复制全部日志',
            glyph: ui.Glyphs.copy,
            onPressed: () {
              final allText = store.syslog.map((e) => e.text).join('\n');
              unawaited(copyWithToast(context, '系统日志', allText));
            },
          ),
          ui.PopupMenuItem(
            label: '刷新日志',
            glyph: AppIcons.refresh,
            onPressed: () =>
                unawaited(store.refreshSystem(showIndicator: true)),
          ),
        ],
      ),
      body: ListenableBuilder(
        listenable: store.systemRevision,
        builder: (context, _) {
          final topPad = MediaQuery.paddingOf(context).top;
          final q = _query.trim().toLowerCase();
          final items = q.isEmpty
              ? store.syslog
              : store.syslog
                    .where((l) => l.text.toLowerCase().contains(q))
                    .toList();

          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(16, topPad + 8, 16, 10),
                sliver: SliverToBoxAdapter(
                  child: DashboardCard(
                    padding: const EdgeInsets.all(10),
                    radius: 22,
                    child: ui.SearchField(
                      hintText: '过滤关键词',
                      fill: ui.SurfaceLevel.block.colorOf(cs),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                  ),
                ),
              ),
              if (items.isEmpty)
                SliverPadding(
                  padding: const EdgeInsets.all(24),
                  sliver: SliverToBoxAdapter(
                    child: Center(
                      child: Text(
                        store.loadingSystem ? '读取中…' : '暂无日志',
                        style: ui.AppTextStyle.footnote
                            .of(context)
                            .copyWith(color: cs.onSurfaceVariant),
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 40),
                  sliver: ui.SliverPrismList(
                    itemCount: items.length,
                    gap: 8,
                    estimatedItemExtent: 64,
                    addAutomaticKeepAlives: false,
                    itemBuilder: (context, index) {
                      final entry = items[index];
                      return DashboardCard(
                        radius: 18,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 13,
                          vertical: 10,
                        ),
                        onPressed: () =>
                            copyWithToast(context, '日志', entry.text),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 3,
                          children: [
                            if (entry.timestamp != null ||
                                entry.priority != null)
                              Text(
                                [
                                  if (entry.timestamp != null)
                                    FormatUtils.formatClockTime(
                                      entry.timestamp,
                                    ),
                                  if (entry.facility != null) entry.facility!,
                                  if (entry.priority != null) entry.priority!,
                                ].join(' · '),
                                style: ui.AppTextStyle.caption2
                                    .of(context)
                                    .toTabular
                                    .copyWith(color: cs.onSurfaceVariant),
                              ),
                            Text(
                              entry.text,
                              style: ui.AppTextStyle.caption1
                                  .of(context)
                                  .copyWith(fontFamily: 'monospace'),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

// ============================================================================
// MaoFan Panel Config Sheet (FormSheet)
// ============================================================================

/// Full-size secondary screen for MaoFan collector configuration (`配置 -> MaoFan 面板配置`).
class MaofanSettingsPage extends StatefulWidget {
  const MaofanSettingsPage({super.key, required this.store});

  final RouterStore store;

  @override
  State<MaofanSettingsPage> createState() => _MaofanSettingsPageState();
}

class _MaofanSettingsPageState extends State<MaofanSettingsPage> {
  late final TextEditingController _wanCtrl;
  late final TextEditingController _brandCtrl;
  late String _navLayout;
  late String _tempLayout;
  late String _wallpaperMode;
  late bool _updateCheck;
  String _wifiQuery = 'auto';
  String _initialWifiQuery = 'auto';
  bool _saving = false;

  // MaoFan 1.2.0 online updater state
  bool _useMirror = true;
  bool _checkingUpdate = false;
  bool _startingUpgrade = false;
  bool _sshUpgrading = false;
  bool _upgradeUnsupported = false;
  bool _showUpgradeLog = false;
  String? _updateCheckMsg;
  MaofanUpgradeStatus? _upgradeStatus;
  Timer? _upgradePollTimer;
  int _pollTransientErrors = 0;

  @override
  void initState() {
    super.initState();
    final s = widget.store.snapshot?.settings ?? const MaofanSettings();
    _wanCtrl = TextEditingController(text: s.wan);
    _brandCtrl = TextEditingController(text: s.brandTitle);
    _navLayout = s.navLayout;
    _tempLayout = s.tempLayout;
    _wallpaperMode = s.wallpaperMode;
    _updateCheck = s.updateCheck;
    unawaited(_probeInitialUpgradeState());
  }

  @override
  void dispose() {
    _upgradePollTimer?.cancel();
    _upgradePollTimer = null;
    _wanCtrl.dispose();
    _brandCtrl.dispose();
    super.dispose();
  }

  Future<void> _probeInitialUpgradeState() async {
    final targetGen = widget.store.sessionGen;
    unawaited(() async {
      final wq = await widget.store.fetchMaofanWifiQuery();
      if (!mounted || widget.store.sessionGen != targetGen) return;
      setState(() {
        _wifiQuery = wq;
        _initialWifiQuery = wq;
      });
    }());
    try {
      final st = await widget.store.fetchMaofanUpgradeStatus();
      if (!mounted || widget.store.sessionGen != targetGen) return;
      if (st.unsupported) {
        setState(() => _upgradeUnsupported = true);
      } else if (st.isRunning) {
        // Match MaoFan v1.2.0 Web behavior: only auto-restore active in-flight
        // upgrades so stale completed/errored states from earlier days don't linger.
        setState(() {
          _upgradeStatus = st;
          _upgradeUnsupported = false;
        });
        _scheduleUpgradePoll(const Duration(milliseconds: 1000));
      }
    } catch (_) {}
    if (!mounted || widget.store.sessionGen != targetGen) return;
    if (!widget.store.client.isMocked &&
        widget.store.maofanLatestRelease == null) {
      unawaited(_checkUpdate(silent: true));
    }
  }

  Future<void> _checkUpdate({bool silent = false}) async {
    if (_checkingUpdate) return;
    final targetGen = widget.store.sessionGen;
    setState(() {
      _checkingUpdate = true;
      if (!silent) _updateCheckMsg = null;
    });
    final res = await widget.store.checkMaofanUpdate();
    if (!mounted || widget.store.sessionGen != targetGen) return;
    setState(() {
      _checkingUpdate = false;
      _updateCheckMsg = res.message;
    });
    if (!silent) {
      showToast(
        context,
        res.message,
        level: res.ok
            ? (res.hasUpdate ? ui.BannerLevel.info : ui.BannerLevel.success)
            : ui.BannerLevel.error,
      );
    }
  }

  void _scheduleUpgradePoll(Duration delay) {
    _upgradePollTimer?.cancel();
    if (!mounted) return;
    final targetGen = widget.store.sessionGen;
    _upgradePollTimer = Timer(delay, () {
      if (!mounted || widget.store.sessionGen != targetGen) return;
      unawaited(_pollUpgradeStatus(targetGen));
    });
  }

  Future<void> _pollUpgradeStatus(int targetGen) async {
    try {
      final st = await widget.store.fetchMaofanUpgradeStatus();
      if (!mounted || widget.store.sessionGen != targetGen) return;
      _pollTransientErrors = 0;
      setState(() {
        _upgradeStatus = st;
        if (st.unsupported) _upgradeUnsupported = true;
      });
      if (st.isRunning) {
        _scheduleUpgradePoll(const Duration(milliseconds: 1000));
        return;
      }
      _upgradePollTimer?.cancel();
      _upgradePollTimer = null;
      if (st.isDone) {
        unawaited(widget.store.refreshSnapshot(includeHistory: false));
        if (st.version.isNotEmpty) {
          widget.store.maofanInstalledVersion = st.version;
        }
        showToast(
          context,
          st.version.isNotEmpty
              ? 'MaoFan 已成功升级至 v${st.version}'
              : 'MaoFan 在线升级已完成',
          level: ui.BannerLevel.success,
        );
      } else if (st.isError) {
        showToast(
          context,
          st.message.isNotEmpty ? st.message : 'MaoFan 在线升级失败',
          level: ui.BannerLevel.error,
        );
      }
    } catch (_) {
      if (!mounted || widget.store.sessionGen != targetGen) return;
      _pollTransientErrors++;
      if (_pollTransientErrors <= 8) {
        setState(() {
          final prev = _upgradeStatus;
          _upgradeStatus = MaofanUpgradeStatus(
            ok: true,
            state: 'running',
            step: prev?.step ?? 4,
            total: prev?.total ?? 5,
            percent: prev?.percent ?? 85,
            version: prev?.version ?? '',
            message: '路由器正在重载 rpcd 服务，等待恢复连接（$_pollTransientErrors/8）…',
            log: prev?.log ?? '',
          );
        });
        _scheduleUpgradePoll(const Duration(milliseconds: 1500));
      } else {
        setState(() {
          final prev = _upgradeStatus;
          _upgradeStatus = MaofanUpgradeStatus(
            ok: false,
            state: 'error',
            step: prev?.step ?? 0,
            total: prev?.total ?? 5,
            percent: prev?.percent ?? 0,
            version: prev?.version ?? '',
            message: '轮询升级状态超时，请刷新确认路由器状态',
            log: prev?.log ?? '',
          );
        });
      }
    }
  }

  Future<void> _startOnlineUpgrade() async {
    dismissKeyboardFocus();
    final release = widget.store.maofanLatestRelease;
    final targetVer = release?.version ?? '';
    final ok = await showConfirmDialog(
      context,
      title: '在线升级 MaoFan',
      message: targetVer.isNotEmpty
          ? '即将在线升级路由器上的 MaoFan 至 v$targetVer（${_useMirror ? '使用国内加速镜像' : '直连 GitHub'}）。\n升级末尾将自动重启 maofan-collector 并重载 rpcd 服务，耗时约 15–40 秒。'
          : '即将在线升级路由器上的 MaoFan 插件（${_useMirror ? '使用国内加速镜像' : '直连 GitHub'}）。\n升级末尾将自动重载服务，期间连接可能短暂中断。',
      confirmLabel: '开始升级',
    );
    if (!ok || !mounted) return;
    final targetGen = widget.store.sessionGen;
    setState(() {
      _startingUpgrade = true;
      _pollTransientErrors = 0;
    });
    try {
      final res = await widget.store.startMaofanUpgrade(
        useMirror: _useMirror,
        target: targetVer,
      );
      if (!mounted || widget.store.sessionGen != targetGen) return;
      if (res.unsupported) {
        setState(() {
          _upgradeUnsupported = true;
          _startingUpgrade = false;
        });
        showToast(context, res.message, level: ui.BannerLevel.warning);
        return;
      }
      if (!res.ok) {
        setState(() => _startingUpgrade = false);
        showToast(context, res.message, level: ui.BannerLevel.error);
        return;
      }
      setState(() {
        _startingUpgrade = false;
        _showUpgradeLog = true;
        _upgradeStatus = MaofanUpgradeStatus(
          ok: true,
          state: 'running',
          step: 1,
          total: 5,
          percent: 10,
          version: targetVer,
          message: res.message,
        );
      });
      _scheduleUpgradePoll(const Duration(milliseconds: 900));
    } catch (e) {
      if (mounted) {
        setState(() => _startingUpgrade = false);
        showToast(context, '启动升级失败：$e', level: ui.BannerLevel.error);
      }
    }
  }

  Future<void> _runSshFallbackUpgrade() async {
    dismissKeyboardFocus();
    final release = widget.store.maofanLatestRelease;
    final ok = await showConfirmDialog(
      context,
      title: '通过 SSH 一键升级 MaoFan',
      message:
          '当前路由器尚未包含 MaoFan 1.2.0 在线升级接口，将通过 SSH 执行官方安装脚本（${_useMirror ? '国内镜像' : 'GitHub 源'}）升级至最新版本。',
      confirmLabel: '执行 SSH 升级',
    );
    if (!ok || !mounted) return;
    final targetGen = widget.store.sessionGen;
    setState(() => _sshUpgrading = true);
    try {
      final res = await widget.store.runMaofanSshUpgrade(
        useMirror: _useMirror,
        installCmd: _useMirror ? release?.installCmd : null,
      );
      if (!mounted || widget.store.sessionGen != targetGen) return;
      setState(() {
        _sshUpgrading = false;
        if (res.ok) _upgradeUnsupported = false;
      });
      showActionToast(context, res);
      if (res.ok) {
        unawaited(_checkUpdate(silent: true));
      }
    } finally {
      if (mounted) setState(() => _sshUpgrading = false);
    }
  }

  String _formatTailLog(String raw) {
    final lines = raw.split('\n');
    if (lines.length <= 40) return raw.trim();
    return lines.sublist(lines.length - 40).join('\n').trim();
  }

  Future<void> _save() async {
    dismissKeyboardFocus();
    setState(() => _saving = true);
    final res = await widget.store.saveMaofanSettings(
      wan: _wanCtrl.text.trim().isEmpty ? 'auto' : _wanCtrl.text.trim(),
      navLayout: _navLayout,
      tempLayout: _tempLayout,
      brandTitle: _brandCtrl.text.trim(),
      wallpaperMode: _wallpaperMode,
      updateCheck: _updateCheck,
    );
    ActionResult finalRes = res;
    if (res.ok && _wifiQuery != _initialWifiQuery) {
      final wqRes = await widget.store.saveMaofanWifiQuery(_wifiQuery);
      if (wqRes.ok) {
        _initialWifiQuery = _wifiQuery;
      } else {
        finalRes = (
          ok: false,
          message: '基础配置已保存，但无线查询方式保存失败：${wqRes.message}',
        );
      }
    }
    if (mounted) {
      setState(() => _saving = false);
      showActionToast(context, finalRes);
      if (finalRes.ok) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = context.colorScheme;
    final s = widget.store.snapshot?.settings ?? const MaofanSettings();
    final snapUpdate = widget.store.snapshot?.update ?? const MaofanUpdateInfo();
    final installedVer = widget.store.maofanInstalledVersion.isNotEmpty
        ? widget.store.maofanInstalledVersion
        : snapUpdate.version;
    final release = widget.store.maofanLatestRelease;
    final hasNewer =
        release != null &&
        release.version.isNotEmpty &&
        (installedVer.isEmpty ||
            RouterStore.compareSemver(release.version, installedVer) > 0);
    final upg = _upgradeStatus;
    final isUpgrading = _startingUpgrade || (upg?.isRunning ?? false);
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final topPad = MediaQuery.paddingOf(context).top + ui.pageToolbarHeight + 8;

    return ui.PrismScaffold(
      backgroundColor: ui.SurfaceLevel.page.colorOf(cs),
      bar: RouterScaffoldBar(
        showBack: true,
        title: const Text('MaoFan 面板配置'),
        accentAction: GlassCircleButton(
          tooltip: '保存',
          isSelected: true,
          onPressed: _saving ? null : _save,
          icon: const ui.GlyphIcon(ui.Glyphs.check, size: 19),
        ),
      ),
      body: ui.FilledInputTheme(
        borderRadius: ui.AppRadius.all(14),
        child: ListView(
          padding: EdgeInsets.fromLTRB(16, topPad + 4, 16, bottomPad + 28),
          children: [
            const SheetFieldLabel('监控 WAN 接口'),
            ui.TextField(controller: _wanCtrl),
            if (s.interfaces.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ui.Chip(
                    label: 'auto',
                    selected: _wanCtrl.text.trim() == 'auto',
                    onPressed: () => setState(() => _wanCtrl.text = 'auto'),
                  ),
                  for (final iface in s.interfaces)
                    ui.Chip(
                      label: iface.name,
                      selected: _wanCtrl.text
                          .split(',')
                          .map((e) => e.trim())
                          .contains(iface.name),
                      onPressed: () =>
                          setState(() => _wanCtrl.text = iface.name),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            const SheetFieldLabel('自定义标题'),
            ui.TextField(
              controller: _brandCtrl,
              decoration: const ui.InputDecoration(hintText: '默认'),
            ),
            const SizedBox(height: 14),
            const SheetFieldLabel('Web 导航布局'),
            ui.SegmentedControl<String>(
              size: ui.TonalButtonSize.compact,
              stretches: true,
              value: _navLayout,
              segments: const [('side', '侧边栏'), ('top', '顶部栏')],
              onChanged: (v) => setState(() => _navLayout = v),
            ),
            const SizedBox(height: 14),
            const SheetFieldLabel('温度布局'),
            ui.SegmentedControl<String>(
              size: ui.TonalButtonSize.compact,
              stretches: true,
              value: _tempLayout,
              segments: const [('grid', '网格'), ('stack', '堆叠')],
              onChanged: (v) => setState(() => _tempLayout = v),
            ),
            const SizedBox(height: 14),
            const SheetFieldLabel('Web 登录壁纸'),
            ui.SegmentedControl<String>(
              size: ui.TonalButtonSize.compact,
              stretches: true,
              value: const {'bing', 'local', 'gradient'}.contains(_wallpaperMode)
                  ? _wallpaperMode
                  : 'bing',
              segments: const [
                ('bing', '必应 4K'),
                ('local', '本地目录'),
                ('gradient', '纯渐变'),
              ],
              onChanged: (v) => setState(() => _wallpaperMode = v),
            ),
            const SizedBox(height: 14),
            const SheetFieldLabel('无线状态查询方式 (Wi-Fi 7 兼容)'),
            ui.SegmentedControl<String>(
              size: ui.TonalButtonSize.compact,
              stretches: true,
              value: _wifiQuery,
              segments: const [
                ('auto', '自动识别'),
                ('ubus', 'uBus'),
                ('cli', 'iwinfo CLI'),
              ],
              onChanged: (v) => setState(() => _wifiQuery = v),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6, left: 4, right: 4),
              child: Text(
                '高通 Wi-Fi 7 MLO 机型建议使用自动识别或 CLI，可避免 rpcd 异常掉线',
                style: ui.AppTextStyle.caption2
                    .of(context)
                    .copyWith(color: cs.onSurfaceVariant),
              ),
            ),
            const SizedBox(height: 14),
            SheetSectionCard(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '自动检查更新',
                          style: ui.AppTextStyle.subheadline.of(context),
                        ),
                      ),
                      ui.Switch(
                        value: _updateCheck,
                        onChanged: (v) => setState(() => _updateCheck = v),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // ---- MaoFan 1.2.0 Online Update Section ----
            SheetSectionCard(
              title: 'MaoFan 在线更新',
              children: [
                const SizedBox(height: 6),
                Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          StatusPill(
                            label: installedVer.isNotEmpty
                                ? '当前 v$installedVer'
                                : '当前版本未知',
                            tone: StatusTone.muted,
                            compact: true,
                          ),
                          if (release != null && release.version.isNotEmpty)
                            StatusPill(
                              label: hasNewer
                                  ? '可更新 v${release.version}'
                                  : '已是最新 v${release.version}',
                              tone: hasNewer
                                  ? StatusTone.warning
                                  : StatusTone.success,
                              compact: true,
                              showDot: hasNewer,
                            ),
                        ],
                      ),
                    ),
                    ui.TonalButton(
                      label: _checkingUpdate ? '检查中…' : '检查更新',
                      glyph: AppIcons.refresh,
                      size: ui.TonalButtonSize.compact,
                      onPressed: (_checkingUpdate || isUpgrading)
                          ? null
                          : () => _checkUpdate(),
                    ),
                  ],
                ),
                if (_updateCheckMsg != null && release == null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _updateCheckMsg!,
                    style: ui.AppTextStyle.caption1
                        .of(context)
                        .copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
                if (release != null &&
                    (release.notes.isNotEmpty || release.date.isNotEmpty)) ...[
                  const SizedBox(height: 10),
                  DashboardBlock(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'v${release.version} 更新内容',
                              style: ui.AppTextStyle.caption1.of(
                                context,
                                emphasized: true,
                              ),
                            ),
                            if (release.date.isNotEmpty)
                              Text(
                                release.date,
                                style: ui.AppTextStyle.caption2
                                    .of(context)
                                    .toTabular
                                    .copyWith(color: cs.onSurfaceVariant),
                              ),
                          ],
                        ),
                        for (final note in release.notes)
                          Text(
                            '• $note',
                            style: ui.AppTextStyle.caption1
                                .of(context)
                                .copyWith(color: cs.onSurfaceVariant),
                          ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                const ui.Divider(height: 1),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 2,
                          children: [
                            Text(
                              '使用国内加速镜像',
                              style: ui.AppTextStyle.subheadline.of(context),
                            ),
                            Text(
                              '开启后优先通过 ghfast.top / gh-proxy.com 镜像下载，失败自动回退直连',
                              style: ui.AppTextStyle.caption2
                                  .of(context)
                                  .copyWith(color: cs.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      ui.Switch(
                        value: _useMirror,
                        onChanged: isUpgrading
                            ? null
                            : (v) => setState(() => _useMirror = v),
                      ),
                    ],
                  ),
                ),
                if (upg != null &&
                    !upg.unsupported &&
                    (upg.isRunning || upg.isDone || upg.isError)) ...[
                  const SizedBox(height: 4),
                  DashboardBlock(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [
                        Row(
                          spacing: 8,
                          children: [
                            StatusPill(
                              label: upg.isRunning
                                  ? '升级中'
                                  : (upg.isDone ? '升级完成' : '升级异常'),
                              tone: upg.isRunning
                                  ? StatusTone.info
                                  : (upg.isDone
                                        ? StatusTone.success
                                        : StatusTone.error),
                              compact: true,
                              showDot: upg.isRunning,
                            ),
                            Expanded(
                              child: Text(
                                upg.total > 0
                                    ? '步骤 ${upg.step}/${upg.total} · ${upg.percent}%'
                                    : '${upg.percent}%',
                                textAlign: TextAlign.end,
                                style: ui.AppTextStyle.caption1
                                    .of(context, emphasized: true)
                                    .toTabular
                                    .copyWith(color: cs.onSurfaceVariant),
                              ),
                            ),
                          ],
                        ),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(99),
                          child: Container(
                            height: 6,
                            color: cs.surfaceContainerHighest,
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: (upg.percent / 100.0).clamp(
                                0.04,
                                1.0,
                              ),
                              child: Container(
                                color: upg.isError
                                    ? cs.destructive
                                    : (upg.isDone ? cs.success : cs.primary),
                              ),
                            ),
                          ),
                        ),
                        if (upg.message.isNotEmpty)
                          Text(
                            upg.message,
                            style: ui.AppTextStyle.caption1.of(context),
                          ),
                        if (upg.log.trim().isNotEmpty) ...[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              ui.TextButton(
                                onPressed: () => setState(
                                  () => _showUpgradeLog = !_showUpgradeLog,
                                ),
                                child: Text(
                                  _showUpgradeLog ? '收起实时日志' : '展开实时日志',
                                ),
                              ),
                              ui.TextButton(
                                onPressed: () => copyWithToast(
                                  context,
                                  'MaoFan 升级日志',
                                  upg.log,
                                ),
                                child: const Text('复制日志'),
                              ),
                            ],
                          ),
                          if (_showUpgradeLog)
                            Container(
                              constraints: const BoxConstraints(maxHeight: 180),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: cs.surfaceContainerHighest.withValues(
                                  alpha: 0.65,
                                ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: SingleChildScrollView(
                                reverse: true,
                                child: Text(
                                  _formatTailLog(upg.log),
                                  style: ui.AppTextStyle.caption2
                                      .of(context)
                                      .copyWith(fontFamily: 'monospace'),
                                ),
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                if (_upgradeUnsupported) ...[
                  DashboardBlock(
                    padding: const EdgeInsets.all(12),
                    child: Text(
                      '当前路由器 MaoFan 版本低于 1.2.0，尚未内置 uBus 在线升级接口。可使用 SSH 一键升级至 1.2.0+，之后即可直接在线更新。',
                      style: ui.AppTextStyle.caption1
                          .of(context)
                          .copyWith(color: cs.onSurfaceVariant),
                    ),
                  ),
                  const SizedBox(height: 10),
                  BentoTwoColumn(
                    left: ui.FilledButton(
                      onPressed: _sshUpgrading ? null : _runSshFallbackUpgrade,
                      child: Text(_sshUpgrading ? 'SSH 升级中…' : 'SSH 一键升级'),
                    ),
                    right: ui.OutlinedButton(
                      onPressed: () {
                        final cmd =
                            (release?.installCmd.trim().isNotEmpty ?? false)
                            ? release!.installCmd.trim()
                            : (_useMirror
                                  ? MaofanReleaseInfo.defaultInstallCmd
                                  : MaofanReleaseInfo.directInstallCmd);
                        unawaited(copyWithToast(context, '安装命令', cmd));
                      },
                      child: const Text('复制安装命令'),
                    ),
                  ),
                ] else
                  ui.FilledButton(
                    onPressed: isUpgrading ? null : _startOnlineUpgrade,
                    child: Text(
                      isUpgrading
                          ? '正在在线升级…'
                          : (hasNewer && release.version.isNotEmpty
                                ? '立即在线升级至 v${release.version}'
                                : '立即在线升级 / 重新安装'),
                    ),
                  ),
                const SizedBox(height: 8),
              ],
            ),

            const SizedBox(height: 16),
            SizedBox(
              height: 48,
              child: ui.FilledButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? '保存中…' : '保存'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
