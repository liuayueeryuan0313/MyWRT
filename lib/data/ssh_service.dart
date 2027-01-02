import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

import 'app_logger.dart';
import 'models.dart';
import 'security_utils.dart';

class SshServiceException implements Exception {
  const SshServiceException(this.message);
  final String message;

  @override
  String toString() => message;
}

/// Reuses only the authenticated, host-key-pinned SSH connection. Every
/// read-only identity check gets a new channel and actually runs on the host.
/// No command output, proof result, controller secret or channel is cached.
class RuntimeSshLease {
  RuntimeSshLease({this.idle = const Duration(seconds: 3)});
  final Duration idle;
  Future<SSHClient>? _flight;
  SSHClient? _client;
  Object? _scope;
  int _generation = 0, _users = 0;
  Timer? _timer;

  static Object scope(RouterProfile p, String sid, String base) => (
    sid,
    base,
    p.id,
    p.normalizedBaseUrl,
    p.sshHost,
    p.sshPort,
    p.username,
    p.password,
    p.sshAuthMode,
    p.sshPrivateKey,
    p.sshPassphrase,
    p.tlsCertSha256,
    p.sshHostKeySha256,
  );

  void clear() {
    ++_generation;
    _timer?.cancel();
    _scope = null;
    _users = 0;
    _flight = null;
    _client?.close().ignore();
    _client = null;
  }

  Future<({bool ok, int exitCode, String stdout, String stderr})> run({
    required SshService service,
    required RouterProfile profile,
    required Object binding,
    required bool Function() current,
    required String command,
    required Duration timeout,
    String? input,
    Future<void> Function(SSHClient)? verifyClient,
  }) async {
    if (!current() || profile.sshHostKeySha256.trim().isEmpty) {
      throw const SshServiceException('SSH 身份已变更');
    }
    if (_scope != binding || _client?.isClosed == true) clear();
    _scope = binding;
    final generation = _generation;
    final opening = _flight ??= service
        .connectClient(
          profile,
          persistHostKey: false,
          verifyClient: verifyClient,
        )
        .then((c) {
          if (generation != _generation || !current()) {
            c.close().ignore();
            throw const SshServiceException('SSH 会话已切换');
          }
          return _client = c;
        });
    _timer?.cancel();
    ++_users;
    SSHSession? channel;
    try {
      final client = await opening;
      if (generation != _generation || !current()) {
        throw const SshServiceException('SSH 会话已切换');
      }
      channel = await client.execute(command).timeout(timeout);
      if (input != null) {
        channel.stdin.add(Uint8List.fromList(utf8.encode(input)));
        await channel.stdin.close();
      }
      final out = <int>[], err = <int>[];
      await Future.wait<void>([
        channel.stdout.forEach(out.addAll),
        channel.stderr.forEach(err.addAll),
      ]).timeout(timeout);
      await channel.done.timeout(const Duration(seconds: 5));
      if (generation != _generation || !current()) {
        throw const SshServiceException('SSH 会话已切换');
      }
      final code = channel.exitCode ?? -1;
      return (
        ok: code == 0,
        exitCode: code,
        stdout: utf8.decode(out, allowMalformed: true),
        stderr: utf8.decode(err, allowMalformed: true),
      );
    } catch (_) {
      if (generation == _generation) clear();
      rethrow;
    } finally {
      channel?.close();
      if (generation == _generation && --_users == 0) {
        _timer = Timer(idle, clear);
      }
    }
  }
}

/// Native Dart SSH connector for OpenWrt/ImmortalWrt (password + PEM/OpenSSH key auth).
class SshService {
  const SshService();

  // Compare in memory only. The values must never be written to logs.
  static Object connectionSettings(RouterProfile p) => (
    p.id,
    p.sshHost,
    p.sshPort,
    p.username,
    p.sshAuthMode,
    p.password,
    p.sshPrivateKey,
    p.sshPassphrase,
  );

  /// Optional global TOFU callback invoked the first time an SSH host key is
  /// verified for a router profile without a pinned fingerprint.
  static void Function(RouterProfile attempted, String sha256)? onPinHostKey;

  static bool isEncryptedPrivateKey(String pemText) {
    final trimmed = pemText.trim();
    if (trimmed.isEmpty) return false;
    try {
      return SSHKeyPair.isEncryptedPem(trimmed);
    } catch (_) {
      return false;
    }
  }

  static String? validatePrivateKey(String pemText, [String passphrase = '']) {
    final trimmed = pemText.trim();
    if (trimmed.isEmpty) {
      return '请粘贴或导入 SSH 私钥文件（OpenSSH / RSA / EC PEM）';
    }
    try {
      final pairs = SSHKeyPair.fromPem(
        trimmed,
        passphrase.isEmpty ? null : passphrase,
      );
      if (pairs.isEmpty) {
        return '私钥文件中未解析出有效密钥';
      }
      return null;
    } on SSHKeyDecryptError {
      return passphrase.isEmpty
          ? '该私钥已加密，请输入密钥口令（Passphrase）'
          : '私钥解密口令错误，请重试';
    } on SSHKeyDecodeError catch (e) {
      return '私钥格式无效：${e.message}';
    } on UnsupportedError catch (e) {
      return '不支持的私钥算法或格式：${e.message ?? '未知'}';
    } catch (e) {
      return '无法解析私钥：$e';
    }
  }

  List<SSHKeyPair> _decodeKeys(RouterProfile profile) {
    final pem = profile.sshPrivateKey.trim();
    if (pem.isEmpty) {
      throw const SshServiceException('当前为私钥登录模式，请先配置 SSH 私钥');
    }
    try {
      final pass = profile.sshPassphrase.isEmpty
          ? null
          : profile.sshPassphrase;
      final pairs = SSHKeyPair.fromPem(pem, pass);
      if (pairs.isEmpty) {
        throw const SshServiceException('未从 PEM 中解析出有效密钥对');
      }
      return pairs;
    } on SSHKeyDecryptError {
      throw SshServiceException(
        profile.sshPassphrase.isEmpty
            ? '私钥已加密，请输入私钥口令'
            : '私钥口令错误，无法解密',
      );
    } on SSHKeyDecodeError catch (e) {
      throw SshServiceException('私钥格式无效：${e.message}');
    } on UnsupportedError catch (e) {
      throw SshServiceException('不支持的私钥类型：${e.message ?? '未知'}');
    }
  }

  Future<SSHClient> connectClient(
    RouterProfile profile, {
    Duration timeout = const Duration(seconds: 9),
    bool persistHostKey = true,
    Future<void> Function(SSHClient)? verifyClient,
  }) => AppLogger.instance.trace('ssh.connectClient', () async {
    final host = profile.sshHost;
    if (host.isEmpty) {
      throw const SshServiceException('路由器地址为空');
    }
    final port = profile.sshPort > 0 ? profile.sshPort : 22;
    final user = profile.username.trim().isEmpty
        ? 'root'
        : profile.username.trim();

    List<SSHKeyPair>? identities;
    SSHPasswordRequestHandler? passwordHandler;
    if (profile.sshAuthMode == SshAuthMode.privateKey) {
      identities = _decodeKeys(profile);
    } else {
      passwordHandler = () => profile.password;
      if (profile.hasPrivateKey) {
        try {
          identities = _decodeKeys(profile);
        } catch (_) {
          // Ignore key decode failures in password mode unless explicit key auth.
        }
      }
    }

    SSHSocket? socket;
    SSHClient? client;
    String? hostKeyMismatch;
    String? observedHostKey;
    try {
      socket = await SSHSocket.connect(host, port, timeout: timeout);
      final pinnedHostKey = profile.sshHostKeySha256.trim().toLowerCase();
      client = SSHClient(
        socket,
        username: user,
        identities: identities,
        onPasswordRequest: passwordHandler,
        onVerifyHostKey: (type, fingerprint) {
          final fp = sshHostKeyFingerprintHex(type, fingerprint);
          if (pinnedHostKey.isNotEmpty) {
            if (fp == pinnedHostKey) return true;
            hostKeyMismatch = fp;
            return false;
          }
          observedHostKey = fp;
          return true;
        },
        handshakeTimeout: timeout,
        authTimeout: timeout,
        keepAliveInterval: const Duration(seconds: 15),
      );
      await client.authenticated.timeout(timeout);
      await verifyClient?.call(client);
      if (persistHostKey && observedHostKey != null) onPinHostKey?.call(profile, observedHostKey!);
      return client;
    } on SshServiceException {
      client?.close().ignore();
      socket?.destroy();
      rethrow;
    } on TimeoutException {
      client?.close().ignore();
      socket?.destroy();
      throw SshServiceException('SSH 连接 $host:$port 超时');
    } on SSHAuthFailError {
      client?.close().ignore();
      socket?.destroy();
      throw SshServiceException(
        profile.sshAuthMode == SshAuthMode.privateKey
            ? 'SSH 公钥认证被拒绝，请确认对应公钥已写入路由器 authorized_keys'
            : 'SSH 用户名或密码认证失败',
      );
    } on SSHAuthAbortError catch (e) {
      client?.close().ignore();
      socket?.destroy();
      throw SshServiceException('SSH 认证被中止：${e.message}');
    } on SocketException catch (e) {
      client?.close().ignore();
      socket?.destroy();
      throw SshServiceException(
        '无法连接到 SSH $host:$port：${e.osError?.message ?? e.message}',
      );
    } catch (e) {
      client?.close().ignore();
      socket?.destroy();
      if (hostKeyMismatch != null) {
        throw const SshServiceException(
          'SSH 主机密钥指纹已变更，可能存在中间人风险。如确为路由器重装固件，请在编辑路由器中重置受信任指纹后重试。',
        );
      }
      throw SshServiceException('SSH 连接异常：$e');
    }
  });

  Future<({bool ok, String message, int latencyMs})> testConnection(
    RouterProfile profile, {bool persistHostKey = true}
  ) => AppLogger.instance.trace('ssh.testConnection', () async {
    final sw = Stopwatch()..start();
    SSHClient? client;
    try {
      client = await connectClient(profile, persistHostKey: persistHostKey);
      final banner = client.remoteVersion;
      final session = await client.execute('uname -ms').timeout(
        const Duration(seconds: 5),
      );
      await session.stdout.drain<void>().timeout(const Duration(seconds: 5));
      session.close();
      sw.stop();
      final authLabel = profile.sshAuthMode == SshAuthMode.privateKey
          ? '私钥认证成功'
          : '密码认证成功';
      final suffix = (banner != null && banner.isNotEmpty)
          ? ' ($banner)'
          : '';
      return (
        ok: true,
        message: '$authLabel$suffix · ${sw.elapsedMilliseconds}ms',
        latencyMs: sw.elapsedMilliseconds,
      );
    } on SshServiceException catch (e) {
      sw.stop();
      return (ok: false, message: e.message, latencyMs: sw.elapsedMilliseconds);
    } catch (e) {
      sw.stop();
      return (
        ok: false,
        message: 'SSH 测试失败：$e',
        latencyMs: sw.elapsedMilliseconds,
      );
    } finally {
      client?.close().ignore();
    }
  });

  /// Executes a single non-interactive command over SSH with optional stdin text.
  Future<({bool ok, int exitCode, String stdout, String stderr})> runCommand(
    RouterProfile profile,
    String command, {
    String? stdinText,
    Duration timeout = const Duration(seconds: 20),
    Future<void> Function(SSHClient)? verifyClient,
  }) => AppLogger.instance.trace('ssh.runCommand', () async {
    SSHClient? client;
    try {
      client = await connectClient(profile, verifyClient: verifyClient);
      final session = await client.execute(command).timeout(timeout);
      if (stdinText != null) {
        session.stdin.add(Uint8List.fromList(utf8.encode(stdinText)));
        await session.stdin.close();
      }
      final outBytes = <int>[];
      final errBytes = <int>[];
      await Future.wait<void>([
        session.stdout.forEach(outBytes.addAll),
        session.stderr.forEach(errBytes.addAll),
      ]).timeout(timeout);
      await session.done.timeout(const Duration(seconds: 5));
      final code = session.exitCode ?? 0;
      AppLogger.instance.event('ssh.commandResult', {
        'exitCode': code, 'stdoutBytes': outBytes.length, 'stderrBytes': errBytes.length,
      });
      return (
        ok: code == 0,
        exitCode: code,
        stdout: utf8.decode(outBytes, allowMalformed: true),
        stderr: utf8.decode(errBytes, allowMalformed: true),
      );
    } finally {
      client?.close();
    }
  });

  Future<({SSHClient client, SSHSession session})> openShell(
    RouterProfile profile, {
    int width = 80,
    int height = 24,
  }) => AppLogger.instance.trace('ssh.openShell', () async {
    final client = await connectClient(profile);
    try {
      final session = await client.shell(
        pty: SSHPtyConfig(
          type: 'xterm-256color',
          width: width.clamp(20, 320),
          height: height.clamp(8, 120),
        ),
      );
      return (client: client, session: session);
    } catch (e) {
      client.close();
      throw SshServiceException('打开交互式 Shell 失败：$e');
    }
  });

  /// Opens a local loopback TCP forwarder (`127.0.0.1:<ephemeral>` ->
  /// `<remoteHost>:<remotePort>` on the router over SSH), allowing Mihomo
  /// REST & WebSocket API access even when the controller only binds loopback
  /// or its port is blocked by the router firewall.
  Future<SshLocalTunnel> openLocalTunnel(
    RouterProfile profile, {
    required String remoteHost,
    required int remotePort,
    required Future<void> Function(SSHClient) verifyClient,
    required Future<void> Function() verifyTarget,
    void Function()? onClosed,
  }) => AppLogger.instance.trace('ssh.openLocalTunnel', () async {
    final client = await connectClient(profile, verifyClient: verifyClient);
    ServerSocket? server;
    try {
      server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      return SshLocalTunnel._(
        profile,
        client: client,
        server: server,
        remoteHost: remoteHost,
        remotePort: remotePort,
        verifyTarget: verifyTarget,
        onClosed: onClosed,
      );
    } catch (e) {
      client.close().ignore();
      await server?.close();
      throw SshServiceException('建立 SSH 端口转发隧道失败：$e');
    }
  });
}

/// Active local-to-remote SSH port forwarder (`127.0.0.1:localPort` -> router).
class SshLocalTunnel {
  SshLocalTunnel._(
    this._profile, {
    required this._client,
    required this._server,
    required this.remoteHost,
    required this.remotePort,
    required this.verifyTarget,
    this.onClosed,
  }) {
    _sub = _server.listen(_handleSocket, onError: (_) {});
    // Watch underlying SSH lifecycle so abrupt drops immediately tear down
    // the local listener and notify callers instead of leaving a dead port.
    unawaited(
      _client.done.then((_) => close(), onError: (Object _) => close()),
    );
  }

  final SSHClient _client;
  final ServerSocket _server;
  final RouterProfile _profile;
  final String remoteHost;
  final int remotePort;
  final Future<void> Function() verifyTarget;
  final void Function()? onClosed;
  StreamSubscription<Socket>? _sub;
  final Set<Socket> _sockets = {};
  bool _closed = false;

  int get localPort => _server.port;
  bool get isClosed => _closed;

  bool matchesProfile(RouterProfile other) =>
      !_closed &&
      RuntimeSshLease.scope(_profile, '', '') ==
          RuntimeSshLease.scope(
            _profile.sshHostKeySha256.isEmpty
                ? other.copyWith(sshHostKeySha256: '')
                : other,
            '',
            '',
          );

  Future<void> _handleSocket(Socket local) async {
    if (_closed) {
      local.destroy();
      return;
    }
    _sockets.add(local);
    local.done.ignore();
    SSHForwardChannel? channel;
    var abandoned = false;
    try {
      final opening = _client.forwardLocal(remoteHost, remotePort);
      opening.then((lateChannel) {
        if (abandoned || _closed) lateChannel.sink.close().ignore();
      }, onError: (Object _) {}).ignore();
      channel = await opening.timeout(const Duration(seconds: 6));
      channel.sink.done.ignore();
      // No HTTP or WebSocket bytes cross the SSH channel until the target
      // has been checked again with the forwarding channel already open.
      await verifyTarget().timeout(const Duration(seconds: 7));
      if (_closed) return;
      final done = Completer<void>();
      void finish() {
        if (!done.isCompleted) done.complete();
      }

      final subA = channel.stream.listen(
        (chunk) {
          try {
            local.add(chunk);
          } catch (_) {
            finish();
          }
        },
        onError: (_) => finish(),
        onDone: finish,
      );
      final subB = local.listen(
        (chunk) {
          try {
            channel?.sink.add(chunk);
          } catch (_) {
            finish();
          }
        },
        onError: (_) => finish(),
        onDone: finish,
      );
      await done.future;
      await subA.cancel();
      await subB.cancel();
    } catch (_) {
      // Ignore individual forwarded socket disconnects.
    } finally {
      abandoned = true;
      _sockets.remove(local);
      local.destroy();
      try {
        await channel?.sink.close();
      } catch (_) {}
    }
  }

  Future<void> close() => AppLogger.instance.trace('ssh.close', () async {
    if (_closed) return;
    _closed = true;
    await _sub?.cancel();
    for (final s in _sockets.toList()) {
      try {
        s.destroy();
      } catch (_) {}
    }
    _sockets.clear();
    try {
      await _server.close();
    } catch (_) {}
    try {
      await _client.close();
    } catch (_) {}
    onClosed?.call();
  });
}
