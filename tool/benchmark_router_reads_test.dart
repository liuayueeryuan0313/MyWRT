// Run with: flutter test --reporter expanded tool/benchmark_router_reads_test.dart
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:maofan_router/data/models.dart';
import 'package:maofan_router/data/plugin_runtime.dart';
import 'package:maofan_router/data/prefs_store.dart';
import 'package:maofan_router/data/router_store.dart';
import 'package:maofan_router/data/ubus_client.dart';

const _host = '192.0.2.2';

class _RouterFixture {
  int calls = 0;
  int activeMenuReads = 0;
  int peakMenuReads = 0;

  static const services = {
    'firewall': {'enabled': true, 'running': true},
    'homeproxy': {'enabled': true, 'running': true},
    'nikki': {'enabled': true, 'running': true},
    'momo': {'enabled': true, 'running': true},
  };

  Future<UbusClient> connect() async {
    final client = UbusClient(
      postOverride: (_, body) async {
        final request = jsonDecode(body) as Map<String, dynamic>;
        final args = request['params'] as List;
        final params = asMap(args[3]);
        final operation = (args[1], args[2]);
        final path = params['path']?.toString() ?? '';
        final menuRead =
            operation == ('file', 'read') &&
            path.startsWith('/usr/share/luci/menu.d/');
        calls++;
        if (menuRead) {
          activeMenuReads++;
          if (activeMenuReads > peakMenuReads) peakMenuReads = activeMenuReads;
        }
        try {
          await Future<void>.delayed(
            Duration(
              milliseconds: menuRead && path.endsWith('bench00.json')
                  ? 140
                  : 24,
            ),
          );
          final response = switch (operation) {
            ('session', 'login') => {'ubus_rpc_session': 'benchmark'},
            ('network.device', 'status') => {
              'eth0': {
                'up': true,
                'statistics': {'rx_bytes': 100},
              },
            },
            ('network.interface', 'dump') => {
              'interface': [
                {'interface': 'wan', 'device': 'eth0', 'up': true},
              ],
            },
            ('uci', 'get')
                when const {'nikki', 'momo'}.contains(params['config']) =>
              {
                'values': {
                  'config': {'enabled': '1', 'profile': 'fixture'},
                },
              },
            ('rc', 'list') => {
              for (final e in services.entries)
                if (params['name'] == null || params['name'] == e.key)
                  e.key: e.value,
            },
            ('file', 'list') when path == '/usr/share/luci/menu.d' => {
              'entries': [
                for (int i = 0; i < 12; i++)
                  {
                    'name':
                        'luci-app-bench${i.toString().padLeft(2, '0')}.json',
                  },
              ],
            },
            ('file', 'read') when menuRead => {
              'data': '{"admin/services/benchmark":{"title":"Benchmark"}}',
            },
            ('file', 'exec') => {'code': 0, 'stdout': _inspection(params)},
            _ => <String, dynamic>{},
          };
          return jsonEncode({
            'id': request['id'],
            'result': [0, response],
          });
        } finally {
          if (menuRead) activeMenuReads--;
        }
      },
    );
    addTearDown(client.dispose);
    await client.login(
      baseUrl: 'http://$_host',
      username: 'root',
      password: 'fixture',
    );
    return client;
  }

  String _inspection(Map<String, dynamic> params) =>
      switch (asList(params['params']).lastOrNull) {
        'inventory' => 'nikki\nmomo\ndone',
        'nikki' => _owner(201, 9090, '2382'),
        'momo' => _owner(202, 9091, '2383'),
        _ => 'done',
      };

  String _owner(int pid, int port, String hex) =>
      'root $pid\ncandidate $pid\nowner $pid 123 fixture\n'
      'listen $_host:$port\nfd $pid\ntcp 020200C0:$hex $pid\nlocal $_host\ndone';
}

Future<void> _measure(
  String label,
  _RouterFixture router,
  Future<void> Function() action,
) async {
  await action(); // Warm the Dart and framework code before sampling.
  final times = <int>[];
  final requests = <int>[];
  router.peakMenuReads = 0;
  for (var i = 0; i < 7; i++) {
    final before = router.calls;
    final watch = Stopwatch()..start();
    await action();
    times.add(watch.elapsedMilliseconds);
    requests.add(router.calls - before);
  }
  final sorted = [...times]..sort();
  print(
    '$label: median=${sorted[3]}ms, runs=$times, RPCs=$requests, '
    'peakMenuReads=${router.peakMenuReads}',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('router read benchmark with a fixed RPC delay', () async {
    final fixture = _RouterFixture();
    final client = await fixture.connect();
    final store = RouterStore(client: client, prefs: PrefsStore.inMemory())
      ..loggedIn = true;
    addTearDown(store.dispose);

    await _measure('network refresh', fixture, () async {
      await store.refreshNetwork();
      expect(store.interfaces.single.stats?.rxBytes, 100);
    });

    final plugins = await client.pluginStates([
      const RouterService(name: 'nikki', enabled: true, running: true),
      const RouterService(name: 'momo', enabled: true, running: true),
    ]);
    final momo = plugins.singleWhere((p) => p.id == 'momo');
    final nikki = plugins.singleWhere((p) => p.id == 'nikki');

    await _measure('MoMo owner verification', fixture, () async {
      final verified = await client.verifyPlugin(momo);
      expect(verified.sameInstance(momo), isTrue);
    });
    await _measure('Nikki owner verification', fixture, () async {
      final verified = await client.verifyPlugin(nikki);
      expect(verified.sameInstance(nikki), isTrue);
    });
    await _measure('LuCI menu inventory', fixture, () async {
      final apps = await client.fetchInstalledRouterApps([]);
      expect(apps.length, 12);
      expect(
        apps.every((a) => a.luciPath == 'admin/services/benchmark'),
        isTrue,
      );
    });
    expect(fixture.peakMenuReads, lessThanOrEqualTo(4));
  });
}
