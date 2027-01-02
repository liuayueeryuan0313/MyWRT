import 'dart:ui' as image;

import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maofan_router/data/prefs_store.dart';
import 'package:maofan_router/data/router_store.dart';
import 'package:maofan_router/main.dart';
import 'package:maofan_router/ui/localizations.dart';
import 'package:maofan_router/ui/qr_code.dart';
import 'package:maofan_router/ui/wifi_qr_sheet.dart';
import 'package:maofan_router/views/dashboard_view.dart';
import 'package:prism_ui/ios_control.dart';
import 'package:prism_ui/prism_ui.dart' as ui;

void main() {
  testWidgets(
    'the lighter bottom sheet scrim is limited to iOS in both themes',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.reset);
      final root = GlobalKey();
      final anchor = GlobalKey();

      Future<int> readBackground() async {
        final boundary =
            root.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        return (await tester.runAsync(() async {
          final frame = await boundary.toImage();
          try {
            final bytes = (await frame.toByteData(
              format: image.ImageByteFormat.rawRgba,
            ))!;
            return bytes.getUint8((48 * frame.width + 195) * 4);
          } finally {
            frame.dispose();
          }
        }))!;
      }

      for (final brightness in Brightness.values) {
        final scheme = ui.ColorScheme.fromSeed(
          seedColor: const Color(0xff2763cc),
          brightness: brightness,
        );
        await tester.pumpWidget(
          RepaintBoundary(
            key: root,
            child: ui.PrismApp(
              theme: ui.ThemeData(colorScheme: scheme),
              locale: const Locale('zh', 'CN'),
              supportedLocales: const [Locale('zh', 'CN')],
              localizationsDelegates: const [
                MaofanLocalizationsDelegate(),
                GlobalWidgetsLocalizations.delegate,
              ],
              builder: (context, child) => ui.ViewScope(
                size: MediaQuery.sizeOf(context),
                isMobile: true,
                child: child!,
              ),
              home: ColoredBox(key: anchor, color: const Color(0xff888888)),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final nav = Navigator.of(anchor.currentContext!);
        final old = nav.push(
          ui.SnapSheetRoute<void>(
            builder: (_, _) => const SizedBox.expand(),
            barrierLabel: 'Close',
            sheetBarrierColor: scheme.modalScrim,
          ),
        );
        await tester.pumpAndSettle();
        final oldPixel = await readBackground();
        nav.pop();
        await tester.pumpAndSettle();
        await old;

        final current = ui.showSnapSheet<void>(
          anchor.currentContext!,
          builder: (_, _) => const SizedBox.expand(),
        );
        await tester.pumpAndSettle();
        final newPixel = await readBackground();
        if (defaultTargetPlatform == TargetPlatform.iOS) {
          expect(newPixel, greaterThan(oldPixel), reason: brightness.name);
        } else {
          expect(newPixel, oldPixel, reason: brightness.name);
        }
        expect(
          newPixel,
          lessThan(0x88),
          reason: 'The modal still dims the page',
        );
        nav.pop();
        await tester.pumpAndSettle();
        await current;
      }
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );

  testWidgets(
    'iOS uses the draggable QR sheet and still mounts the native dock',
    (tester) async {
      final registered = IOSControl.registered;
      IOSControl.registered = true;
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(402, 874);
      final messenger = tester.binding.defaultBinaryMessenger;
      const channel = MethodChannel('maofan_router/prefs');
      final sheetCalls = <String>[];
      messenger.setMockMethodCallHandler(
        SystemChannels.platform_views,
        (_) async => null,
      );
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (call.method.endsWith('NativeSheet')) sheetCalls.add(call.method);
        return null;
      });
      addTearDown(() {
        tester.view.reset();
        IOSControl.registered = registered;
        messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
        messenger.setMockMethodCallHandler(channel, null);
      });
      final store = RouterStore(prefs: PrefsStore.inMemory());
      addTearDown(store.dispose);
      await store.init();
      await store.enterDemoMode();
      await tester.pumpWidget(MaofanRouterApp(store: store));
      Future<void> settle() async {
        for (var i = 0; i < 12; i++) {
          await tester.pump(const Duration(milliseconds: 90));
        }
      }

      await settle();
      expect(
        find.byWidgetPredicate((w) => w is IOSControl && w.kind == 'dock'),
        findsOneWidget,
      );
      final dock = find.byWidgetPredicate((w) => w is IOSControl && w.kind == 'dock');
      final original = tester.state(dock);
      final fullWidth = tester.getRect(dock).width;
      final home = find.byType(DashboardView);
      await tester.dragFrom(const Offset(200, 700), const Offset(0, -240));
      await settle();
      expect(tester.widget<IOSControl>(dock).properties['compact'], true);
      expect(tester.getRect(dock).width, lessThan(fullWidth));
      await tester.dragFrom(const Offset(200, 400), const Offset(0, 260));
      await settle();
      expect(tester.widget<IOSControl>(dock).properties['compact'], false);
      expect(tester.getRect(dock).width, fullWidth);
      expect(tester.state(dock), same(original));
      store.wifiConfigs = const [];
      final sheet = showWifiQrSheet(tester.element(home), store);
      await settle();
      expect(sheetCalls, isEmpty);
      expect(store.wifiConfigs, isNotEmpty);
      expect(find.byType(QrCodeView), findsOneWidget);
      final qrContext = tester.element(find.byType(QrCodeView));
      expect(ModalRoute.of(qrContext), isA<ui.SnapSheetRoute<void>>());
      expect(ui.SheetProvider.of(qrContext)?.nativePresentation, isFalse);
      Navigator.of(qrContext).pop();
      await settle();
      await sheet;
      expect(home, findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await settle();
    },
    variant: TargetPlatformVariant.only(TargetPlatform.iOS),
  );
}
