import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maofan_router/data/demo_router_backend.dart';
import 'package:maofan_router/data/prefs_store.dart';
import 'package:maofan_router/data/router_store.dart';
import 'package:maofan_router/data/ubus_client.dart';
import 'package:maofan_router/data/ubus_passwall_ext.dart';
import 'package:maofan_router/ui/app_icons.dart';
import 'package:maofan_router/ui/localizations.dart';
import 'package:maofan_router/views/passwall/passwall_workspace.dart';
import 'package:prism_ui/prism_ui.dart' as ui;

void main() {
  group('PassWall Integration & UI Tests', () {
    test(
      'UbusPassWallExtensions fetches, switches nodes/modes, manages subscriptions, and controls service',
      () async {
        final demo = DemoRouterBackend(profileName: 'Test Demo');
        final client = UbusClient(demoBackend: demo);
        addTearDown(client.dispose);

        await client.login(
          baseUrl: 'http://demo.mywrt.local',
          username: 'root',
          password: '',
        );

        final svcs = await client.fetchServices();
        final summary = await client.fetchPassWallSummary(svcs);
        expect(summary.installed, isTrue);
        expect(summary.running, isTrue);
        expect(summary.backend, 'passwall');
        expect(summary.nodeCount, 6);
        expect(summary.subscriptionCount, 2);
        expect(summary.tcpProxyMode, 'chnroute');
        expect(summary.tcpNodeLabel, contains('香港 IEPL 01'));

        // Switch TCP node & UDP node
        await client.selectPassWallNode(
          backend: 'passwall',
          globalSection: 'global',
          tcpNode: 'pw_jp_01',
          udpNode: 'pw_sg_01',
          restart: false,
        );
        var cfg = await client.fetchPassWallConfig(backend: 'passwall');
        expect(cfg.tcpNode, 'pw_jp_01');
        expect(cfg.activeTcpNodeLabel, contains('日本东京 01'));
        expect(cfg.udpNode, 'pw_sg_01');
        expect(cfg.activeUdpNodeLabel, contains('新加坡专线 01'));

        // Switch proxy mode
        await client.setPassWallProxyMode(
          backend: 'passwall',
          globalSection: 'global',
          tcpProxyMode: 'gfwlist',
          restart: false,
        );
        cfg = await client.fetchPassWallConfig(backend: 'passwall');
        expect(cfg.tcpProxyMode, 'gfwlist');

        // Add & update subscription
        await client.savePassWallSubscription(
          backend: 'passwall',
          sub: const PassWallSubscription(
            section: '',
            remark: '测试新订阅',
            url: 'https://demo.sub.mywrt.local/passwall/extra',
          ),
        );
        cfg = await client.fetchPassWallConfig(backend: 'passwall');
        expect(cfg.subscriptions.length, 3);
        final updateOut = await client.updatePassWallSubscriptions(
          backend: 'passwall',
        );
        expect(updateOut, contains('订阅更新完成'));

        // Read run log
        final logs = await client.fetchPassWallRunLog(backend: 'passwall');
        expect(logs, isNotEmpty);

        // Stop & restart service
        await client.controlPassWallService(
          backend: 'passwall',
          action: 'stop',
          globalSection: 'global',
        );
        cfg = await client.fetchPassWallConfig(backend: 'passwall');
        expect(cfg.running, isFalse);

        await client.controlPassWallService(
          backend: 'passwall',
          action: 'start',
          globalSection: 'global',
        );
        cfg = await client.fetchPassWallConfig(backend: 'passwall');
        expect(cfg.running, isTrue);
      },
    );

    testWidgets(
      'PassWallPage renders OpenClash-styled Overview & Nodes tabs without overflow',
      (WidgetTester tester) async {
        final store = RouterStore(prefs: PrefsStore.inMemory());
        addTearDown(store.dispose);
        await store.init();
        await store.enterDemoMode();
        await store.refreshApps();
        expect(store.passWall.installed, isTrue);

        final scheme = ui.ColorScheme.fromSeed(
          seedColor: const Color(0xFF2F6BFF),
          brightness: Brightness.light,
        );
        await tester.pumpWidget(
          ui.PrismApp(
            title: 'PassWall Test',
            theme: ui.ThemeData(colorScheme: scheme),
            locale: const Locale('zh', 'CN'),
            supportedLocales: const [Locale('zh', 'CN')],
            localizationsDelegates: const [
              MaofanLocalizationsDelegate(),
              GlobalWidgetsLocalizations.delegate,
            ],
            builder: (context, child) {
              final size = MediaQuery.sizeOf(context);
              return ui.ViewScope(
                size: size,
                isMobile: size.width < 700,
                child: child!,
              );
            },
            home: PassWallPage(store: store),
          ),
        );
        for (var i = 0; i < 8; i++) {
          await tester.pump(const Duration(milliseconds: 65));
        }

        // Verify Overview tab sits cleanly below the floating AppBar (zero overlap)
        expect(find.byType(PassWallBrandIcon), findsOneWidget);
        expect(
          tester.getTopLeft(find.byType(PassWallBrandIcon)).dy,
          greaterThanOrEqualTo(ui.pageToolbarHeight),
        );
        expect(find.text('PassWall'), findsOneWidget);
        expect(find.text('TCP 代理模式'), findsOneWidget);
        expect(find.text('可用节点'), findsOneWidget);
        expect(find.text('订阅列表'), findsOneWidget);
        expect(find.text('6'), findsOneWidget);
        expect(tester.takeException(), isNull);

        // Switch to Nodes tab and verify top inset clears the floating AppBar
        await tester.tap(find.text('节点'));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 65));
        }
        expect(find.text('TCP 主节点'), findsOneWidget);
        expect(
          tester.getTopLeft(find.text('TCP 主节点')).dy,
          greaterThanOrEqualTo(ui.pageToolbarHeight),
        );
        expect(find.text('UDP 节点'), findsOneWidget);
        expect(find.textContaining('日本东京 01'), findsOneWidget);

        // Select another TCP node
        await tester.tap(find.textContaining('日本东京 01'));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 65));
        }
        expect(store.passWall.tcpNodeId, 'pw_jp_01');
        expect(tester.takeException(), isNull);

        // Drain BannerHost timer cleanly.
        await tester.pump(const Duration(seconds: 5));
      },
    );
  });
}
