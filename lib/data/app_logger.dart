import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'models.dart';
import 'prefs_store.dart';

/// Log severity level for MyWRT runtime diagnostics.
enum AppLogLevel {
  debug('DEBUG'),
  info('INFO'),
  warn('WARN'),
  error('ERROR');

  const AppLogLevel(this.tag);
  final String tag;
}

/// One persisted app launch session containing its timestamped log entries.
class AppLogSession {
  AppLogSession({
    required this.id,
    required this.startedAt,
    required this.appVersion,
    required this.platform,
    List<String>? entries,
  }) : entries = entries ?? <String>[];

  final String id;
  final String startedAt;
  final String appVersion;
  final String platform;
  final List<String> entries;

  Map<String, dynamic> toJson() => {
    'id': id,
    'startedAt': startedAt,
    'appVersion': appVersion,
    'platform': platform,
    'entries': entries,
  };

  factory AppLogSession.fromJson(Map<String, dynamic> json) {
    final rawEntries = asList(json['entries']);
    return AppLogSession(
      id: asStr(json['id']) ?? '',
      startedAt: asStr(json['startedAt']) ?? '',
      appVersion: asStr(json['appVersion']) ?? '',
      platform: asStr(json['platform']) ?? '',
      entries: [
        for (final e in rawEntries)
          if (e != null && e.toString().isNotEmpty) e.toString(),
      ],
    );
  }
}

/// Persistent diagnostic logger that retains the latest [maxSessions] (3) app
/// launch logs in `PrefsStore`, automatically redacts credentials/secrets, and
/// exports a clean UTF-8 `.log` report.
class AppLogger {
  AppLogger._();

  static final AppLogger instance = AppLogger._();

  static const String prefsKey = 'app_launch_logs_v1';
  static const int maxSessions = 3;
  static const int maxEntriesPerSession = 500;

  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  PrefsStore? _prefs;
  final List<AppLogSession> _sessions = <AppLogSession>[];
  final List<String> _pendingEarlyEntries = <String>[];
  AppLogSession? _currentSession;
  Timer? _flushTimer;
  bool _dirty = false;

  List<AppLogSession> get sessions => List<AppLogSession>.unmodifiable(_sessions);

  AppLogSession? get currentSession => _currentSession;

  int get sessionCount => _sessions.length;

  int get totalEntryCount =>
      _sessions.fold<int>(0, (sum, s) => sum + s.entries.length);

  /// Starts a new launch session backed by [prefs], loading previous sessions
  /// and trimming history to the latest [maxSessions] (3) app launches.
  Future<void> init(
    PrefsStore prefs, {
    required String appVersion,
    String? platformLabel,
  }) async {
    _prefs = prefs;
    _flushTimer?.cancel();
    _flushTimer = null;

    final loaded = _loadSessionsFromPrefs(prefs);
    final now = DateTime.now();
    final session = AppLogSession(
      id: 'launch_${now.microsecondsSinceEpoch}',
      startedAt: _formatDateTime(now),
      appVersion: appVersion,
      platform: platformLabel ?? Platform.operatingSystem,
      entries: <String>[],
    );

    if (_pendingEarlyEntries.isNotEmpty) {
      session.entries.addAll(_pendingEarlyEntries);
      _pendingEarlyEntries.clear();
    }

    _sessions
      ..clear()
      ..addAll(loaded)
      ..add(session);
    while (_sessions.length > maxSessions) {
      _sessions.removeAt(0);
    }
    _currentSession = session;

    info(
      'App',
      'MyWRT 启动 · 版本 $appVersion · 平台 ${session.platform} · 已保留 ${_sessions.length}/$maxSessions 次启动日志',
    );
    await flush();
  }

  List<AppLogSession> _loadSessionsFromPrefs(PrefsStore prefs) {
    final raw = prefs.getString(prefsKey);
    if (raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      final out = <AppLogSession>[];
      for (final item in decoded) {
        if (item is Map) {
          final parsed = AppLogSession.fromJson(asMap(item));
          if (parsed.id.isNotEmpty || parsed.entries.isNotEmpty) {
            out.add(parsed);
          }
        }
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  void debug(String tag, String message) =>
      log(AppLogLevel.debug, tag, message);

  void info(String tag, String message) => log(AppLogLevel.info, tag, message);

  void warn(String tag, String message) => log(AppLogLevel.warn, tag, message);

  void error(String tag, String message, [Object? err, StackTrace? st]) {
    final buf = StringBuffer(message);
    if (err != null) {
      buf.write(' | $err');
    }
    if (st != null) {
      final firstFrame = st
          .toString()
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .take(3)
          .join(' <- ');
      if (firstFrame.isNotEmpty) {
        buf.write(' [$firstFrame]');
      }
    }
    log(AppLogLevel.error, tag, buf.toString());
  }

  void log(AppLogLevel level, String tag, String message) {
    final sanitized = redactSensitive(message).replaceAll('\r', '').trim();
    if (sanitized.isEmpty) return;
    final line =
        '[${_formatClock(DateTime.now())}] [${level.tag}] [$tag] $sanitized';

    final cur = _currentSession;
    if (cur == null) {
      _pendingEarlyEntries.add(line);
      if (_pendingEarlyEntries.length > maxEntriesPerSession) {
        _pendingEarlyEntries.removeAt(0);
      }
    } else {
      cur.entries.add(line);
      if (cur.entries.length > maxEntriesPerSession) {
        cur.entries.removeAt(0);
      }
      _dirty = true;
      _scheduleFlush();
    }
    revision.value++;
  }

  void _scheduleFlush() {
    final prefs = _prefs;
    if (prefs == null) return;
    if (!prefs.isNativeAvailable) {
      // In-memory store (tests/headless): persist immediately without creating a Timer.
      unawaited(flush());
      return;
    }
    if (_flushTimer != null) return;
    _flushTimer = Timer(const Duration(milliseconds: 1200), () {
      _flushTimer = null;
      unawaited(flush());
    });
  }

  Future<void> flush() async {
    _flushTimer?.cancel();
    _flushTimer = null;
    final prefs = _prefs;
    if (prefs == null) return;
    if (!_dirty && _sessions.isEmpty) return;
    _dirty = false;
    try {
      await prefs.setString(
        prefsKey,
        jsonEncode([for (final s in _sessions) s.toJson()]),
      );
    } catch (_) {}
  }

  /// Clears all historical sessions while starting a clean current session note.
  Future<void> clearAll() async {
    _flushTimer?.cancel();
    _flushTimer = null;
    _pendingEarlyEntries.clear();
    final cur = _currentSession;
    if (cur != null) {
      cur.entries.clear();
      _sessions
        ..clear()
        ..add(cur);
      info('App', '已清空历史运行日志');
    } else {
      _sessions.clear();
    }
    _dirty = true;
    revision.value++;
    await flush();
  }

  /// Builds a clean, redacted UTF-8 diagnostic report covering all retained
  /// launch sessions (up to the latest 3 launches).
  String buildExportText() {
    final now = DateTime.now();
    final buf = StringBuffer()
      ..writeln('# MyWRT 运行诊断日志')
      ..writeln('# 导出时间: ${_formatDateTime(now)}')
      ..writeln('# 保留启动次数: ${_sessions.length} / $maxSessions')
      ..writeln('# 日志总条数: $totalEntryCount')
      ..writeln();

    if (_sessions.isEmpty) {
      buf.writeln('(暂无日志记录)');
      return buf.toString();
    }

    for (var i = 0; i < _sessions.length; i++) {
      final s = _sessions[i];
      final seq = i + 1;
      final isLatest = i == _sessions.length - 1;
      buf.writeln(
        '========== 启动 #$seq${isLatest ? ' (本次启动)' : ''} · ${s.startedAt} · ${s.appVersion} (${s.platform}) ==========',
      );
      if (s.entries.isEmpty) {
        buf.writeln('(本次启动暂无记录)');
      } else {
        for (final line in s.entries) {
          buf.writeln(line);
        }
      }
      buf.writeln();
    }
    return buf.toString();
  }

  String suggestedExportFileName() {
    final now = DateTime.now();
    String p2(int v) => v.toString().padLeft(2, '0');
    final stamp =
        '${now.year}${p2(now.month)}${p2(now.day)}_${p2(now.hour)}${p2(now.minute)}${p2(now.second)}';
    return 'MyWRT_logs_$stamp.log';
  }

  /// Masks passwords, private keys, session tokens, and Authorization headers.
  static String redactSensitive(String raw) {
    var out = raw;
    out = out.replaceAll(
      RegExp(
        r'-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----[\s\S]*?-----END [A-Z0-9 ]*PRIVATE KEY-----',
      ),
      '[REDACTED_PRIVATE_KEY]',
    );
    out = out.replaceAllMapped(
      RegExp(
        r'("?(?:password|passphrase|secret|token|ubus_rpc_session|authorization)"?\s*[:=]\s*"?)([^",\s\}\]]+)',
        caseSensitive: false,
      ),
      (m) => '${m.group(1)}***',
    );
    out = out.replaceAllMapped(
      RegExp(r'(Bearer\s+)([A-Za-z0-9\-._~+/]+=*)', caseSensitive: false),
      (m) => '${m.group(1)}***',
    );
    return out;
  }

  @visibleForTesting
  void resetForTest() {
    _flushTimer?.cancel();
    _flushTimer = null;
    _prefs = null;
    _sessions.clear();
    _pendingEarlyEntries.clear();
    _currentSession = null;
    _dirty = false;
    revision.value++;
  }

  static String _formatDateTime(DateTime dt) {
    String p2(int v) => v.toString().padLeft(2, '0');
    return '${dt.year}-${p2(dt.month)}-${p2(dt.day)} '
        '${p2(dt.hour)}:${p2(dt.minute)}:${p2(dt.second)}';
  }

  static String _formatClock(DateTime dt) {
    String p2(int v) => v.toString().padLeft(2, '0');
    String p3(int v) => v.toString().padLeft(3, '0');
    return '${p2(dt.hour)}:${p2(dt.minute)}:${p2(dt.second)}.${p3(dt.millisecond)}';
  }
}
