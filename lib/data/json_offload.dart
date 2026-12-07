import 'dart:convert';
import 'dart:isolate';

/// Threshold (in UTF-16 code units, ~24 KB) above which JSON decoding is
/// offloaded to a background worker isolate so large router snapshots, package
/// indexes, or Mihomo proxy/rule payloads never drop UI frames.
const int kIsolateJsonThreshold = 24 * 1024;

/// Pure-Dart smart JSON decoder: runs synchronously for small payloads or
/// mocked unit tests, and offloads large responses (`>= 24 KB`) to
/// [Isolate.run] to keep the 60/120Hz UI thread completely jank-free.
Future<dynamic> decodeJsonSmart(String raw, {bool allowIsolate = true}) async {
  if (!allowIsolate || raw.length < kIsolateJsonThreshold) {
    return jsonDecode(raw);
  }
  try {
    return await Isolate.run(() => jsonDecode(raw));
  } on UnsupportedError {
    return jsonDecode(raw);
  }
}
