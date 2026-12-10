import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:maofan_router/ui/app_icons.dart';
import 'package:prism_ui/prism_ui.dart' as ui;

void main() {
  testWidgets('dock keeps complete labels while expanding and reversing', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 740);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final compact = ValueNotifier(false);
    addTearDown(compact.dispose);
    const destinations = [
      ui.NavigationDockDestination(glyph: AppIcons.dashboard, label: '主页'),
      ui.NavigationDockDestination(glyph: AppIcons.devices, label: '终端'),
      ui.NavigationDockDestination(glyph: AppIcons.apps, label: '应用'),
      ui.NavigationDockDestination(glyph: AppIcons.config, label: '配置'),
    ];
    await tester.pumpWidget(
      ui.PrismApp(
        liquidGlass: ui.LiquidGlassQuality.standard,
        textScale: 1.45,
        home: Align(
          alignment: Alignment.bottomCenter,
          child: ValueListenableBuilder<bool>(
            valueListenable: compact,
            builder: (_, value, _) => ui.NavigationDock(
              destinations: destinations,
              selectedIndex: 1,
              onSelected: (_) {},
              compact: value,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final dock = find.byType(ui.FloatingNavigationBar);
    Finder label(String text) =>
        find.descendant(of: dock, matching: find.text(text));
    final labels = [for (final item in destinations) label(item.label)];
    final fullHeights = [
      for (final item in labels) tester.getSize(item).height,
    ];

    compact.value = true;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    for (final item in labels) {
      expect(item, findsNothing);
    }

    compact.value = false;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 220));
    expect(
      tester.widget<ui.FloatingNavigationBar>(dock).collapseProgress,
      inExclusiveRange(0.0, 0.8),
    );
    void expectFullLabels() {
      for (final (index, item) in labels.indexed) {
        expect(item, findsOneWidget);
        expect(tester.getSize(item).height, closeTo(fullHeights[index], 0.01));
        expect(
          find.ancestor(
            of: item,
            matching: find.descendant(of: dock, matching: find.byType(Opacity)),
          ),
          findsNothing,
        );
      }
    }

    expectFullLabels();

    compact.value = true;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 45));
    compact.value = false;
    await tester.pump();
    await tester.pumpAndSettle();
    expectFullLabels();
    expect(tester.takeException(), isNull);
  });
}
