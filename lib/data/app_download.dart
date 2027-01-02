import 'dart:async';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import 'prefs_store.dart';

enum DownloadStage { idle, downloading, ready, opening, failed }

/// One transfer shared by Settings and Home. Navigation never starts a second job.
class AppDownload extends ChangeNotifier {
  DownloadStage stage = DownloadStage.idle;
  int received = 0;
  int? total;
  String? _url;
  String? _digest;
  bool _ios = false;
  HttpClient? _client;
  File? _file;
  bool _disposed = false;

  bool get available => _url?.isNotEmpty == true;
  bool get busy =>
      stage == DownloadStage.downloading || stage == DownloadStage.opening;
  double? get progress =>
      total == null ? null : (received / total!).clamp(0, 1);

  void select({
    required String? url,
    required String? digest,
    required bool ios,
  }) {
    if (busy || (_url == url && _digest == digest && _ios == ios)) return;
    _url = url;
    _digest = digest;
    _ios = ios;
    _file = null;
    _set(DownloadStage.idle);
    if (available && digest != null && _sha256.hasMatch(digest)) {
      unawaited(_restore(digest));
    }
  }

  static final _sha256 = RegExp(r'^sha256:[0-9a-f]{64}$');

  Future<Directory> _directory() async {
    // Android's Dart temp directory may be codeCacheDir, outside FileProvider.
    final path = Platform.isAndroid
        ? await PrefsStore.androidUpdateDirectory()
        : '${Directory.systemTemp.path}/updates';
    if (path == null) {
      throw const FileSystemException('Missing update directory');
    }
    return Directory(path).create(recursive: true);
  }

  File _package(Directory folder, String digest) => File(
    '${folder.path}/MyWRT-${digest.substring(7)}.${_ios ? 'ipa' : 'apk'}',
  );

  Future<void> _restore(String digest) async {
    try {
      final file = _package(await _directory(), digest);
      if (!await file.exists() ||
          'sha256:${await sha256.bind(file.openRead()).first}' != digest) {
        return;
      }
      if (_disposed || stage != DownloadStage.idle || digest != _digest) return;
      _file = file;
      _set(DownloadStage.ready);
    } catch (_) {
      // A missing or evicted cache entry can always be downloaded again.
    }
  }

  void _set(DownloadStage value) {
    if (_disposed) return;
    stage = value;
    notifyListeners();
  }

  void cancel() {
    if (stage != DownloadStage.downloading) return;
    _client?.close(force: true);
    _client = null;
    _set(DownloadStage.idle);
  }

  Future<void> download() async {
    if (busy || !available || _disposed) return;
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12);
    _client = client;
    received = 0;
    total = null;
    _set(DownloadStage.downloading);
    File? partial;
    try {
      final url = Uri.parse(_url!);
      final digest = _digest;
      if (url.scheme != 'https' ||
          url.host != 'github.com' ||
          !url.path.toLowerCase().startsWith(
            '/liuayueeryuan0313/mywrt/releases/download/',
          ) ||
          digest == null ||
          !_sha256.hasMatch(digest)) {
        throw const FormatException('Invalid release metadata');
      }
      final request = await client
          .getUrl(url)
          .timeout(const Duration(seconds: 15));
      final response = await request.close().timeout(
        const Duration(seconds: 20),
      );
      if (response.statusCode != HttpStatus.ok ||
          response.redirects.any(
            (r) => r.location.hasScheme && r.location.scheme != 'https',
          )) {
        throw const HttpException('Download rejected');
      }
      total = response.contentLength > 0 ? response.contentLength : null;
      final folder = await _directory();
      partial = File(
        '${folder.path}/${DateTime.now().microsecondsSinceEpoch}.part',
      );
      final out = partial.openWrite();
      final refresh = Stopwatch()..start();
      try {
        await out.addStream(
          response.timeout(const Duration(seconds: 25)).map((bytes) {
            if (_client != client) throw const HttpException('Cancelled');
            received += bytes.length;
            if (refresh.elapsedMilliseconds >= 150) {
              refresh.reset();
              notifyListeners();
            }
            return bytes;
          }),
        );
      } finally {
        await out.close();
      }
      if (_client != client) return;
      if (received == 0 ||
          (total != null && received != total) ||
          'sha256:${await sha256.bind(partial.openRead()).first}' != digest) {
        throw const FormatException('Invalid update file');
      }
      if (_client != client) return;
      final file = await partial.rename(_package(folder, digest).path);
      partial = null;
      if (_client != client) return;
      _file = file;
      _set(DownloadStage.ready);
      unawaited(_removeOldPackages(file));
    } catch (_) {
      if (_client == client) _set(DownloadStage.failed);
    } finally {
      if (_client == client) _client = null;
      client.close(force: true);
      if (partial != null) {
        try {
          await partial.delete();
        } on FileSystemException {
          /* cache was cleared */
        }
      }
    }
  }

  Future<void> _removeOldPackages(File current) async {
    final package = RegExp(r'^MyWRT-[0-9a-f]{64}\.(apk|ipa)$');
    try {
      await for (final entry in current.parent.list(followLinks: false)) {
        if (_file != current || _disposed) return;
        if (entry is File && entry.path != current.path &&
            package.hasMatch(entry.uri.pathSegments.last)) {
          await entry.delete();
        }
      }
    } on FileSystemException {
      // The installer may still be using the previous file.
    }
  }

  Future<bool> open(PrefsStore prefs) async {
    final file = _file;
    if (stage != DownloadStage.ready || file == null || _disposed) return false;
    _set(DownloadStage.opening);
    try {
      if (!await file.exists()) {
        _set(DownloadStage.failed);
        return false;
      }
      return _ios
          ? await prefs.saveFile(
              srcPath: file.path,
              fileName: 'MyWRT.ipa',
              mimeType: 'application/octet-stream',
            )
          : await prefs.installApk(file.path);
    } catch (_) {
      return false;
    } finally {
      if (stage == DownloadStage.opening) _set(DownloadStage.ready);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _client?.close(force: true);
    _client = null;
    super.dispose();
  }
}
