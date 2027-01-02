import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'app_logger.dart';
import 'models.dart';
import 'ubus_client.dart';
import 'ubus_openwrt_ext.dart';

const pluginIds = {'nikki', 'nikkic', 'momo'};
const dedicatedIds = {...pluginIds, 'nikki-concord', 'openwrt-momo'};

typedef ControllerPeer = ({
  Set<InternetAddress> localAddresses,
  int localPort,
  InternetAddress remoteAddress,
  int remotePort,
});

String _procAddress(InternetAddress address) {
  final bytes = address.rawAddress;
  return [
    for (var i = 0; i < bytes.length; i += 4)
      ...bytes.sublist(i, i + 4).reversed,
  ].map((b) => b.toRadixString(16).padLeft(2, '0')).join().toUpperCase();
}

Iterable<String> _procPeerKeys(ControllerPeer peer) sync* {
  String port(int n) => n.toRadixString(16).padLeft(4, '0').toUpperCase();
  final remote = _procAddress(peer.remoteAddress);
  final lp = port(peer.localPort), rp = port(peer.remotePort);
  for (final address in peer.localAddresses) {
    if (address.type != peer.remoteAddress.type) continue;
    final local = _procAddress(address);
    yield '$remote:$rp/$local:$lp';
    if (remote.length == 8) {
      const mapped = '0000000000000000FFFF0000';
      yield '$mapped$remote:$rp/$mapped$local:$lp';
    }
  }
}

class PluginRuntime {
  const PluginRuntime(
    this.id, {
    this.owner,
    this.profile = '',
    this.message = '',
    this.manageable = false,
    this.enabled,
    this.controller,
    this.conflict = false,
  });
  final String id, profile, message;
  final bool manageable, conflict;
  final bool? enabled;
  final ControllerOwner? owner;
  final Uri? controller;
  int? get pid => owner?.pid;
  bool get isNikki => id == 'nikki' || id == 'nikkic';
  bool get hasController =>
      manageable && !conflict && running && controller != null;
  String get title => switch (id) {
    'momo' => 'OpenWrt MoMo',
    _ => 'Nikki',
  };
  String get core => switch (id) {
    'momo' => 'sing-box',
    'nikkic' => 'Concord',
    _ => 'Mihomo',
  };
  bool get running => owner != null;
  bool sameInstance(PluginRuntime other) =>
      id == other.id &&
      owner == other.owner &&
      profile == other.profile &&
      enabled == other.enabled &&
      controller == other.controller &&
      manageable == other.manageable &&
      conflict == other.conflict;
}

// Do not emit command lines, secrets or file contents. Use /proc directly.
// A shell may be the parent registered in procd. OpenWrt builds vary in both
// package symlinks and BusyBox applets; only trust known installed executable
// paths, and fail closed if an identity cannot be established.
// The "done" trailer is mandatory, including on a stopped service.
const _inspect = r'''
s=$1
# Data-only hints are filled by the session-bound client. They shortcut parsing
# and locating the fd, never the fresh process/hash/listener/peer checks.
hint_mark=; hint_addr=; hint_pid=; hint_start=; hint_fd=; hint_sock=
peer_keys=''
inspect_listener=yes
[ -x "/etc/init.d/$s" ] && [ -r "/etc/config/$s" ] || exit 1
[ "$(id -u)" = 0 ] && [ -r /proc/1/status ] && [ -r /proc/net/tcp ] || exit 1
command -v jsonfilter >/dev/null && command -v readlink >/dev/null || exit 1
trusted_exe() {
  case "$s:$1" in
    nikki:/usr/bin/mihomo|nikki:/usr/libexec/mihomo)
      for bin in /usr/bin/mihomo /usr/libexec/mihomo; do
        [ -x "$bin" ] && [ "$(readlink -f "$bin")" = "$1" ] && return 0
      done;;
    momo:/usr/bin/sing-box|momo:/usr/libexec/sing-box)
      for bin in /usr/bin/sing-box /usr/libexec/sing-box; do
        [ -x "$bin" ] && [ "$(readlink -f "$bin")" = "$1" ] && return 0
      done;;
    nikkic:/usr/libexec/nikkic/concord|nikkic:/tmp/run/nikkic/concord|nikkic:/var/run/nikkic/concord)
      for bin in /usr/libexec/nikkic/concord /tmp/run/nikkic/concord /var/run/nikkic/concord; do
        [ -x "$bin" ] && [ "$(readlink -f "$bin")" = "$1" ] && return 0
      done;;
    openclash:/etc/openclash/core/*|openclash:/tmp/etc/openclash/core/*)
      case "${1##*/}" in clash|clash_meta|clash_tun|mihomo)
        [ -x "$1" ] && [ "$(readlink -f "$1")" = "$1" ] && return 0;;
      esac;;
  esac
  return 1
}
config_mark() {
  [ -f "$1" ] && [ -r "$1" ] || return 1
  # Always include a content digest. An inode/size/second-resolution mtime
  # alone misses an in-place, same-length configuration or secret change.
  # Stock OpenWrt may not provide stat; ls -iLd works on its BusyBox.
  # Only the identity token leaves the router, never the file itself.
  inode=$(ls -iLd "$1" 2>/dev/null | awk 'NR==1 {print $1}')
  case "$inode" in ''|*[!0-9]*) return 1;; esac
  if command -v sha256sum >/dev/null 2>&1; then
    digest=$(sha256sum "$1" 2>/dev/null) || return 1
  else
    digest=$(busybox sha256sum "$1" 2>/dev/null) || return 1
  fi
  digest=${digest%% *}
  [ "${#digest}" = 64 ] || return 1
  case "$digest" in *[!0-9a-fA-F]*) return 1;; esac
  # Detect a replacement during the read, including a changed symlink target.
  [ "$(ls -iLd "$1" 2>/dev/null | awk 'NR==1 {print $1}')" = "$inode" ] || return 1
  printf 'hash-%s-%s\n' "$inode" "$digest"
}
config_identity() {
  identity=$(config_mark "$1") || return 1
  if [ "$s" = nikkic ]; then
    coreidentity=$(config_mark "$2") || return 1
    identity=$identity+$coreidentity
  fi
  printf '%s\n' "$identity"
}
service_roots() {
  services=$(ubus call service list "{\"name\":\"$s\"}") || return 1
  [ -n "$services" ] || return 1
  printf '%s\n' "$services" | jsonfilter -e '@' >/dev/null 2>&1 || return 1
  printf '%s\n' "$services" | jsonfilter -e "@.$s.instances.*.pid" 2>/dev/null || true
}
yaml_controller_pair() {
  # Parse exactly one YAML document. TSV escapes embedded delimiters; an
  # escaped/non-IP address will not pass the strictly numeric listener check.
  if [ "$s" = nikki ] && command -v yq >/dev/null 2>&1; then
    yq -M -r '[.["external-controller"] // "", ((.["external-controller-tls"] // "") != "")] | @tsv' "$1" 2>/dev/null
  elif command -v ruby >/dev/null 2>&1; then
    ruby -ryaml -e 'doc=YAML.safe_load(File.read(ARGV[0]), aliases: true); raise unless doc.is_a?(Hash); a,t=doc.values_at("external-controller","external-controller-tls"); raise unless [a,t].all? {|v| v.nil? || v.is_a?(String)}; raise if a.to_s.match?(/[\r\n\t]/); printf "%s\t%s\n", a.to_s, !t.to_s.empty?' "$1" 2>/dev/null
  elif command -v yq >/dev/null 2>&1; then
    yq -M -r '[.["external-controller"] // "", ((.["external-controller-tls"] // "") != "")] | @tsv' "$1" 2>/dev/null
  else
    return 127
  fi
}
roots=$(service_roots) || exit 1
for root in $roots; do
  case "$root" in *[!0-9]*|0|1) exit 1;; esac
  echo "root $root"
done
for p in /proc/[0-9]*; do
  read -r comm 2>/dev/null < "$p/comm" || continue
  case "$s:$comm" in
    nikki:mihomo|momo:sing-box|nikkic:concord|openclash:clash|openclash:clash_meta|openclash:clash_tun|openclash:mihomo) ;;
    *) continue;;
  esac
  pid=${p##*/}
  parent=$pid; linked=no
  for depth in 1 2 3 4 5 6 7 8; do
    for root in $roots; do [ "$parent" = "$root" ] && linked=yes; done
    [ "$linked" = yes ] && break
    parent=$(awk '/^PPid:/{print $2}' "/proc/$parent/status")
    [ -n "$parent" ] && [ "$parent" != 1 ] || break
  done
  # A vanished process or unrelated zombie cannot own a live listener.
  # Retain the candidate check for live orphaned cores so that a service
  # with an unregistered process does not incorrectly become "stopped".
  exe=$(readlink "$p/exe") || {
    [ ! -d "$p" ] && continue
    [ "$linked" != yes ] && [ "$(awk '{print $3}' "$p/stat" 2>/dev/null)" = Z ] && continue
    exit 1
  }
  trusted_exe "$exe" || continue
  start=$(awk '{print $22}' "$p/stat")
  args=$(tr '\000' '\n' < "$p/cmdline") || exit 1
  dir=$(printf '%s\n' "$args" | awk '/^-[dD]$/{getline;print}')
  cfg=$(printf '%s\n' "$args" | awk '/^-[fc]$/{getline;print}')
  case "$s:$exe" in
    nikki:*|momo:*)
      [ "$dir" = "/etc/$s/run" ] || continue
      echo "candidate $pid"
      if [ "$s" = momo ]; then
        printf '%s\n' "$args" | grep -qx run || continue
        [ -z "$cfg" ] || [ "$cfg" = "$dir/config.json" ] || continue
        cfg=$dir/config.json
      else
        [ -z "$cfg" ] || [ "$cfg" = "$dir/config.yaml" ] || continue
        cfg=$dir/config.yaml
      fi;;
    nikkic:/usr/libexec/nikkic/concord|nikkic:/tmp/run/nikkic/concord|nikkic:/var/run/nikkic/concord)
      echo "candidate $pid"
      [ "$(printf '%s\n' "$args" | sed -n '2p')" = run ] || continue
      [ "$dir" = /etc/nikkic/run/core ] && [ -r "$cfg" ] || continue
      case "$cfg" in
        /etc/nikkic/run/core/config.yaml|/etc/nikkic/run/.profile/core/config.yaml) corecfg=$cfg;;
        *) continue;;
      esac
      cfg=/etc/nikkic/run/controller.json;;
    openclash:/etc/openclash/core/*|openclash:/tmp/etc/openclash/core/*)
      # A concurrent version query has exactly two arguments, no service
      # ancestry and no sockets. Never exclude a second serving instance.
      if [ "$linked" = no ] && [ "$args" = "$exe
-v" ]; then
        if descriptors=$(ls -l "$p/fd/" 2>/dev/null); then
          case "$descriptors" in *socket:*) ;; *) continue;; esac
        elif [ ! -d "$p" ]; then
          continue
        fi
      fi
      echo "candidate $pid"
      case "${exe##*/}" in clash|clash_meta|clash_tun|mihomo) ;; *) continue;; esac
      [ "$dir" = /etc/openclash ] || continue
      case "$cfg" in *..*) continue;; /etc/openclash/*.yaml|/etc/openclash/*.yml) ;; *) continue;; esac
      [ -n "$roots" ] || linked=yes;;
    *) continue;;
  esac
  [ "$linked" = yes ] && [ -r "$cfg" ] || continue
  case "$start" in ''|*[!0-9]*) exit 1;; esac
  mark=$(config_identity "$cfg" "$corecfg") || exit 1
  echo "owner $pid $start $mark"
  if [ "$inspect_listener" = yes ]; then
  tlsaddr=
  if [ "$mark" = "$hint_mark" ] && [ "$pid" = "$hint_pid" ] && [ "$start" = "$hint_start" ] && [ -n "$hint_addr" ]; then
    # The bytes from which this listener was parsed, not a TTL, mtime
    # or cached ownership verdict. All proof below still runs on this call.
    addr=$hint_addr
  else
    case "$s" in
      momo) addr=$(jsonfilter -i "$cfg" -e '@.experimental.clash_api.external_controller');;
      nikkic) addr=$(jsonfilter -i "$cfg" -e '@.Listen');;
      *) tab=$(printf '\t')
         pair=$(yaml_controller_pair "$cfg") || pair=
         case "$pair" in
           *"$tab"true) addr=${pair%"$tab"true}; tlsaddr=yes;;
           *"$tab"false) addr=${pair%"$tab"false};;
           *) addr=; echo "unsupported yaml";;
         esac;;
    esac
  fi
  if printf '%s\n' "$addr" | grep -Eq '^[][0-9a-fA-F.:*]+$' && [ "$(printf '%s\n' "$addr" | wc -l)" -eq 1 ]; then echo "listen $addr"; fi
  if [ -n "$tlsaddr" ]; then echo "unsupported tls"; fi
  if [ -z "$peer_keys" ] && [ -n "$hint_fd" ] && [ -n "$hint_sock" ] && [ "$pid" = "$hint_pid" ] &&
     [ "$start" = "$hint_start" ] && [ "$mark" = "$hint_mark" ] &&
     [ "$(readlink "$p/fd/$hint_fd" 2>/dev/null)" = "socket:[$hint_sock]" ]; then
    echo "fd $hint_sock"
    echo "fdhint $hint_fd $hint_sock"
  elif [ -x "$p/fd" ]; then
    set -- /proc/net/tcp
    [ ! -e /proc/net/tcp6 ] || set -- "$@" /proc/net/tcp6
    # Only return listening descriptors. A live connection may disappear
    # during ls; never infer a listener from the port number alone. Recheck
    # the actual fd link before returning a listening socket inode.
    fds=$(ls -l "$p/fd/" 2>/dev/null | sed -n 's/^.* \([0-9][0-9]*\) -> socket:\[\([0-9][0-9]*\)\]$/\1 \2/p' |
      awk -v wanted="$peer_keys" '
        BEGIN { n=split(wanted,a," "); for(i=1;i<=n;i++) peers[a[i]]=1 }
        FILENAME=="-" {
          if ($2 in listen) print $1 ":" $2 ":fd:"
          if ($2 in connected) print $1 ":" $2 ":peer:" connected[$2]
          next
        }
        $4=="0A" {listen[$10]=1}
        $4=="01" && $10!="0" && (($2 "/" $3) in peers) {
          connected[$10]=$2 "/" $3
        }' "$@" -) || exit 1
    for link in $fds; do
      fd=${link%%:*}; tail=${link#*:}; sock=${tail%%:*}; tail=${tail#*:}
      if [ "$(readlink "$p/fd/$fd" 2>/dev/null)" = "socket:[$sock]" ]; then
        case "$tail" in
          fd:) echo "fd $sock"; echo "fdhint $fd $sock";;
          peer:*) echo "peer ${tail#peer:}";;
        esac
      fi
    done
  fi
  fi
  [ "$(readlink "$p/exe")" = "$exe" ] && trusted_exe "$exe" &&
    [ "$(awk '{print $22}' "$p/stat")" = "$start" ] &&
    [ "$(tr '\000' '\n' < "$p/cmdline")" = "$args" ] || exit 1
  currentmark=$(config_identity "$cfg" "$corecfg") || exit 1
  [ "$currentmark" = "$mark" ] || exit 1
  [ "$(readlink "$p/exe")" = "$exe" ] &&
    [ "$(awk '{print $22}' "$p/stat")" = "$start" ] || exit 1
done
latestroots=$(service_roots) || exit 1
[ "$latestroots" = "$roots" ] || exit 1
if [ "$inspect_listener" != yes ]; then echo done; exit 0; fi
set -- /proc/net/tcp
[ ! -e /proc/net/tcp6 ] || set -- "$@" /proc/net/tcp6
awk '$4=="0A"{print "tcp",$2,$10}' "$@" || exit 1
ip addr show | awk '$1=="inet" || $1=="inet6" {split($2,a,"/");print "local",a[1]}'
echo done
''';

// Only report fixed package IDs. Treat incomplete installations as unknown.
const _inventory = r'''
for s in nikki nikkic momo; do
  if [ -e "/etc/init.d/$s" ] || [ -e "/etc/config/$s" ] ||
     [ -e "/usr/share/luci/menu.d/luci-app-$s.json" ] ||
     [ -e "/usr/lib/opkg/info/$s.control" ] || [ -e "/usr/lib/opkg/info/luci-app-$s.control" ]; then
    echo "$s"
  fi
done
if [ -r /lib/apk/db/installed ]; then
  awk -F: '/^P:(luci-app-)?(nikki|nikkic|momo)$/{sub(/^luci-app-/,"",$2);print $2}' /lib/apk/db/installed
fi
echo done
''';

/// Decode the narrowly scoped JSON payload, preserving exact secret bytes.
/// Object responses permit an absent secret; the YAML scalar must be a string.
String _decodeControllerSecret(CommandExecResult result, {String? jsonKey}) {
  if (!result.ok) throw const UbusException('无法读取控制器密钥');
  try {
    final data = jsonDecode(result.stdout);
    if (jsonKey == null) {
      if (data is! String) throw const FormatException();
      return data;
    }
    if (data is! Map) throw const FormatException();
    final value = data[jsonKey];
    if (value != null && value is! String) throw const FormatException();
    return value as String? ?? '';
  } catch (_) {
    throw const UbusException('无法读取控制器密钥');
  }
}

class _Evidence {
  _Evidence(this.lines);
  final List<String> lines;
  List<String> fields(String tag) => [
    for (final l in lines)
      if (l.startsWith('$tag ')) l.substring(tag.length + 1),
  ];
  ControllerOwner? get owner {
    final candidates = fields('candidate');
    final owners = fields('owner');
    if (candidates.length != 1 || owners.length != 1) return null;
    final parts = owners.single.split(' ');
    if (parts.length != 3 ||
        parts.first != candidates.single ||
        parts.any((s) => s.isEmpty)) {
      return null;
    }
    final pid = int.tryParse(parts.first);
    return pid == null || pid <= 1
        ? null
        : (pid: pid, start: parts[1], config: parts[2]);
  }

  bool get stopped =>
      fields('root').isEmpty &&
      fields('candidate').isEmpty &&
      fields('owner').isEmpty;
  List<String> listeners(int port) {
    final hex = port.toRadixString(16).padLeft(4, '0').toUpperCase();
    return fields('tcp').where((l) => l.contains(':$hex ')).toList();
  }

  Iterable<String> get localAddresses => fields('local');

  bool ownsPeers(Set<ControllerPeer> peers) {
    final observed = fields('peer').toSet();
    return peers.every(
      (peer) => _procPeerKeys(peer).where(observed.contains).length == 1,
    );
  }

  Uri? endpoint(String host) {
    final entries = fields('listen');
    final ip = InternetAddress.tryParse(host);
    if (owner == null ||
        entries.length != 1 ||
        ip == null ||
        !fields('local').any((s) => InternetAddress.tryParse(s) == ip)) {
      return null;
    }
    final match = RegExp(r'^(?:\[([0-9a-fA-F:]+)\]|([0-9.]*|\*)):(\d+)$')
        .firstMatch(entries.single);
    if (match == null) return null;
    final configured = match[1] ?? match[2]!;
    if (!{'', '*', '::', '0.0.0.0'}.contains(configured) &&
        InternetAddress.tryParse(configured) != ip) {
      return null;
    }
    final port = int.tryParse(match[3]!);
    if (port == null || port < 1 || port > 65535) return null;
    final local = _procAddress(ip);
    final v4 = ip.type == InternetAddressType.IPv4;
    if (configured == '0.0.0.0' && !v4) return null;
    final matching = listeners(port).map((row) => row.split(' ')).where((parts) {
      final address = parts.first.split(':').first;
      return address == local ||
          address == '00000000000000000000000000000000' ||
          (v4 && (address == '00000000' ||
              address == '0000000000000000FFFF0000$local'));
    }).toList();
    final owned = fields('fd').toSet();
    // Listeners bound to a different address cannot accept this connection.
    // Every possible wildcard or exact listener still has to be ours.
    if (matching.isEmpty || matching.any((parts) =>
        parts.length != 2 || parts.last == '0' || !owned.contains(parts.last))) {
      return null;
    }
    return Uri(scheme: 'http', host: host, port: port);
  }

  String controllerMessage({int? port}) {
    if (fields('unsupported').contains('tls')) {
      return '仅支持已验证的 HTTP 控制器；尚未验证此 TLS 控制器的独立证书，不会发送密钥';
    }
    if (fields('unsupported').contains('yaml')) {
      return '无法安全解析生效的 YAML 控制器地址';
    }
    final requestedPort =
        port ??
        int.tryParse(fields('listen').singleOrNull?.split(':').last ?? '');
    if (requestedPort != null) {
      final sockets = listeners(requestedPort);
      if (sockets.isNotEmpty &&
          sockets.any((s) => !fields('fd').contains(s.split(' ').last))) {
        return '控制器端口已被其他进程占用或共享';
      }
    }
    return '未验证控制器监听地址或套接字归属，不会发送密钥';
  }
}

// A per-service parsing/index hint, scoped to the ubus instance and login.
// All values are bounded and quoted. No password, SID or config is sent as a
// hint. Ambiguous/failing results never populate it. Socket identity and
// uniqueness are read again by the current probe even on a hit.
typedef _ParseHint = ({String scope, String? sid, String preamble});
final _hints = Expando<Map<String, _ParseHint>>('plugin-parse-hints');

String? _hintFor(_Evidence ev, String host) {
  final owner = ev.owner;
  final addr = ev.fields('listen');
  if (owner == null ||
      ev.fields('unsupported').isNotEmpty ||
      !RegExp(
        r'^hash-[0-9]+-[0-9a-fA-F]{64}(?:\+hash-[0-9]+-[0-9a-fA-F]{64})?$',
      ).hasMatch(owner.config) ||
      !RegExp(r'^[0-9]{1,24}$').hasMatch(owner.start) ||
      addr.length != 1 ||
      addr.single.length > 64 ||
      !RegExp(r'^[0-9a-fA-F.*:\[\]]+$').hasMatch(addr.single)) {
    return null;
  }
  final endpoint = ev.endpoint(host) ?? ev.endpoint('127.0.0.1');
  if (endpoint == null) return null;
  final sockets = ev.listeners(endpoint.port);
  if (sockets.length != 1) return null;
  final inode = sockets.single.split(' ').last;
  final links = ev
      .fields('fdhint')
      .map((v) => v.split(' '))
      .where(
        (v) =>
            v.length == 2 &&
            v[1] == inode &&
            v.every((token) => RegExp(r'^[0-9]{1,24}$').hasMatch(token)),
      );
  final fd = links.firstOrNull?.first ?? '';
  return 'hint_mark=${UbusClient.shellQuote(owner.config)}; '
      'hint_addr=${UbusClient.shellQuote(addr.single)}; '
      'hint_pid=${owner.pid}; hint_start=${owner.start}; '
      'hint_fd=${UbusClient.shellQuote(fd)}; '
      'hint_sock=${UbusClient.shellQuote(fd.isEmpty ? '' : inode)}';
}

/// Constructible only by the audited, read-only router inspection below.
class RuntimeInspection {
  const RuntimeInspection._(this.script, this.id);
  final String script, id;
}

extension PluginProbe on UbusClient {
  Future<Map<String, dynamic>> readProxyUci(String id) async {
    if (id != 'openclash' && !pluginIds.contains(id)) return const {};
    try {
      final result = await call('uci', 'get', {'config': id});
      return asMap(result['values']);
    } on UbusException catch (e) {
      if (isMocked || (!e.accessDenied && e.code != 6 && e.code != -32002)) {
        return const {};
      }
    }
    // An RPC ACL can hide the package options even while process inspection
    // works. Read the fixed proxy package through the identity-bound SSH path.
    try {
      final result = await runRuntimeInspection(RuntimeInspection._(
        r'''ubus call uci get "{\"config\":\"$1\"}"''',
        id,
      ));
      return result.ok ? asMap(asMap(jsonDecode(result.stdout))['values']) : const {};
    } catch (_) {
      return const {};
    }
  }

  Future<_Evidence?> _inspectService(
    String id, {
    bool listener = true,
    Set<ControllerPeer> peers = const {},
  }) async {
    if (!pluginIds.contains(id) && id != 'openclash') return null;
    final base = baseUrl, binding = authBinding;
    for (int attempt = 0; attempt < 2; attempt++) {
      if (isDisposed || baseUrl != base || binding != authBinding) return null;
      try {
        final sid = sessionId;
        final cache = _hints[this] ??= {};
        final hint = attempt == 0 ? cache[id] : null;
        var script =
            hint != null && sid != null && hint.sid == sid && base == hint.scope
            ? _inspect.replaceFirst(
                'hint_mark=; hint_addr=; hint_pid=; hint_start=; hint_fd=; hint_sock=',
                hint.preamble,
              )
            : _inspect;
        if (peers.isNotEmpty) {
          final keys = peers.expand(_procPeerKeys).toSet().join(' ');
          script = script.replaceFirst("peer_keys=''", "peer_keys='$keys'");
        }
        final r = await runRuntimeInspection(
          RuntimeInspection._(
            listener
                ? script
                : script.replaceFirst(
                    'inspect_listener=yes',
                    'inspect_listener=no',
                  ),
            id,
          ),
        );
        if (isDisposed || baseUrl != base || authBinding != binding) {
          return null;
        }
        if (!isMocked && sid != null && !hasSession) {
          if (attempt == 0) continue;
          return null;
        }
        final lines = r.stdout.trim().split('\n');
        final complete = r.ok && lines.last == 'done';
        final evidence = complete ? _Evidence(lines) : null;
        final preamble = evidence == null
            ? null
            : _hintFor(evidence, Uri.parse(base).host);
        if (preamble != null && sid != null && sessionId == sid) {
          cache[id] = (scope: base, sid: sid, preamble: preamble);
        } else if (listener) {
          cache.remove(id);
        }
        if (AppLogger.instance.active) {
          AppLogger.instance.event('plugins.inspect', {
            'plugin': id,
            'attempt': attempt + 1,
            'mode': listener ? 'controller' : 'service',
            'usedHint': hint != null && hint.sid == sid && hint.scope == base,
            'exitCode': r.code,
            'complete': complete,
            'roots': evidence?.fields('root').length,
            'candidates': evidence?.fields('candidate').length,
            'processVerified': evidence?.owner != null,
            'listenConfigured': evidence?.fields('listen').isNotEmpty,
            'controllerVerified': evidence?.localAddresses.any(
              (s) => evidence.endpoint(s) != null,
            ),
            'loopbackVerified': evidence?.endpoint('127.0.0.1') != null,
            if (peers.isNotEmpty)
              'connectedPeersVerified': evidence?.ownsPeers(peers),
          });
        }
        // A stable, completed negative proof (including a foreign listener,
        // ambiguous roots or changed owner) is *never* converted into a yes.
        // Only transport failures/incomplete snapshots may be retried, without
        // hints or earlier results, on the still-current router.
        if (complete || attempt > 0) return evidence;
      } catch (e) {
        AppLogger.instance.failure('plugins.inspect', e);
      }
    }
    return null;
  }

  Future<({bool known, ControllerOwner? owner})> openClashState(
    FutureOr<RouterService?> row,
  ) async {
    final ev = await _inspectService('openclash', listener: false);
    final service = await row;
    return (
      known:
          ev?.owner != null ||
          (service != null && !service.running && ev?.stopped == true),
      owner: ev?.owner,
    );
  }

  Future<void> requireOpenClashService(
    String action, {
    int? newPort,
    ControllerOwner? expected,
  }) async {
    if (newPort != null && (newPort < 1 || newPort > 65535)) {
      throw const UbusException('控制器端口无效或已被占用');
    }
    final base = baseUrl;
    final svc = (await fetchServices())
        .where((s) => s.name == 'openclash')
        .firstOrNull;
    final ev = await _inspectService('openclash');
    if (isDisposed ||
        base != baseUrl ||
        svc == null ||
        ev == null ||
        (expected != null && ev.owner != expected) ||
        (ev.owner == null &&
            (svc.running ||
                !ev.stopped ||
                !{
                  'start',
                  'configure',
                  'enable',
                  'disable',
                }.contains(action))) ||
        (ev.owner != null && action == 'start')) {
      throw const UbusException('无法确认 OpenClash 服务归属');
    }
    if (newPort != null) {
      final occupied = ev.listeners(newPort).isNotEmpty;
      if (occupied &&
          ev.endpoint(Uri.parse(base).host)?.port != newPort &&
          ev.endpoint('127.0.0.1')?.port != newPort) {
        throw const UbusException('控制器端口无效或已被占用');
      }
    }
  }

  Future<ControllerOwner?> openClashOwner(
    String host,
    int port, {
    bool tunnel = false,
  }) async {
    final base = baseUrl;
    final ev = await _inspectService('openclash');
    if (isDisposed ||
        base != baseUrl ||
        ev?.endpoint(tunnel ? '127.0.0.1' : host)?.port != port) {
      return null;
    }
    return ev?.owner;
  }

  /// Resolve only to a local address and listener observed through the
  /// authenticated router session. No controller request is sent here.
  Future<Uri> verifiedControllerEndpoint(
    String id,
    ControllerOwner expected,
    String host,
    int port, {
    required bool tunnel,
  }) async {
    final binding = authBinding;
    final lookup = tunnel ? null : _lookupControllerAddresses(host);
    final ev = await _inspectService(id);
    if (ev?.owner != expected) throw const UbusException('无法确认服务归属');
    final evidence = ev!;
    final addresses = tunnel
        ? ['127.0.0.1', '::1', ...evidence.localAddresses]
        : await lookup!;
    if (isDisposed || binding != authBinding) {
      throw const UbusException('路由器已切换');
    }
    for (final address in addresses) {
      final endpoint = evidence.endpoint(address);
      if (endpoint?.port == port) return endpoint!;
    }
    if (!tunnel) {
      // LuCI may use a different NIC, or the controller may be loopback-only.
      // Only offer SSH for a verified listener of this instance on this port.
      final canTunnel = evidence.localAddresses.any(
        (address) => evidence.endpoint(address)?.port == port,
      );
      if (canTunnel) {
        throw UbusException(
          addresses.any(evidence.localAddresses.contains)
              ? '控制器监听在路由器的其他地址，请改用 SSH 隧道'
              : '无法验证控制器地址属于当前路由器，请改用 SSH 隧道',
          retryThroughSsh: true,
        );
      }
    }
    throw UbusException(evidence.controllerMessage(port: port));
  }

  Future<List<String>> _lookupControllerAddresses(String host) async {
    final numeric = InternetAddress.tryParse(host);
    if (numeric != null) return [numeric.address];
    try {
      final resolved = await InternetAddress.lookup(host)
          .timeout(const Duration(seconds: 5));
      return resolved.map((a) => a.address).toList();
    } on SocketException {
      return const [];
    } on TimeoutException {
      return const [];
    }
  }

  Future<void> verifyControllerEndpoint(
    String id,
    ControllerOwner expected,
    Uri endpoint, {
    Set<ControllerPeer> peers = const {},
  }) async {
    final evidence = await _inspectService(id, peers: peers);
    if (evidence == null ||
        evidence.owner != expected ||
        evidence.endpoint(endpoint.host) != endpoint) {
      throw UbusException(
        evidence?.controllerMessage(port: endpoint.port) ?? '无法确认服务归属',
        retryThroughSsh: evidence?.owner == expected && evidence!.localAddresses
            .any((host) => evidence.endpoint(host)?.port == endpoint.port),
      );
    }
    if (!evidence.ownsPeers(peers)) {
      throw const UbusException('无法验证实际 TCP 连接属于当前控制器，请改用 SSH 隧道', retryThroughSsh: true);
    }
  }

  Future<List<PluginRuntime>> pluginStates(List<RouterService> services) =>
      _readPluginStates(services, pluginIds);

  Future<({Set<String> ids, bool complete})> _proxyInventory() async {
    try {
      final probe = await runRuntimeInspection(
        const RuntimeInspection._(_inventory, 'inventory'),
      );
      final lines = probe.stdout.trim().split('\n');
      return (ids: lines.where(pluginIds.contains).toSet(),
          complete: probe.ok && lines.last == 'done');
    } catch (error) {
      AppLogger.instance.failure('plugins.inventory', error);
      return (ids: const <String>{}, complete: false);
    }
  }

  Future<List<PluginRuntime>> _readPluginStates(
    List<RouterService> services,
    Set<String> ids,
  ) => AppLogger.instance.trace('plugins.discover', () async {
        if (isDemo) {
          return [
            for (final s in services.where((s) => ids.contains(s.name)))
              PluginRuntime(
                s.name,
                manageable: true,
                enabled: s.enabled,
                owner: s.running
                    ? (
                        pid: s.name == 'nikki' ? 101 : 102,
                        start: 'demo',
                        config: s.name,
                      )
                    : null,
                profile: s.name == 'nikki' ? 'demo.yaml' : 'demo.json',
                controller: s.running
                    ? Uri.parse('http://demo.mywrt.local')
                    : null,
              ),
          ];
        }
        final binding = authBinding;
        final base = baseUrl;
        final host = Uri.parse(base).host;
        final byId = {for (final service in services) service.name: service};
        // MoMo has no sibling variant. Once its init entry is known, the
        // inventory adds no evidence to its existing UCI and ownership checks.
        final inventory = ids.length == 1 && ids.contains('momo') &&
                byId.containsKey('momo')
            ? null
            : _proxyInventory();
        final states = await Future.wait(
          ids.map((id) async {
            final svc = byId[id];
            final installed = svc != null ||
                (await inventory)?.ids.contains(id) == true;
            final configRead = installed ? readProxyUci(id) : tryUciGet(id);
            // A known installation needs both independent reads. Avoid
            // launching a shell inspection for absent packages.
            final inspection = installed ? _inspectService(id) : null;
            final config = await configRead;
            if (!installed && config.isEmpty) return null;
            if (isDisposed || authBinding != binding || baseUrl != base) return null;
            final ev = await (inspection ?? _inspectService(id));
            final section = asMap(config['config']);
            final enabled = section['enabled'] == null
                ? null
                : asBool(section['enabled']);
            final certain =
                svc != null &&
                section.isNotEmpty &&
                (enabled != null || ev?.owner != null) &&
                ev != null &&
                (ev.owner != null || (!svc.running && ev.stopped)) &&
                (id == 'momo' || (await inventory)?.complete == true);
            final endpoint = certain
                ? ev.endpoint(host) ??
                      ev.localAddresses.map(ev.endpoint).nonNulls.firstOrNull
                : null;
            return PluginRuntime(
              id,
              owner: ev?.owner,
              manageable: certain,
              enabled: enabled,
              profile: asStr(section['profile']) ?? '',
              controller: endpoint,
              message: !certain
                  ? '无法确认服务归属'
                  : ev.owner != null && endpoint == null
                  ? ev.controllerMessage()
                  : '',
            );
          }),
        );
        if (isDisposed || authBinding != binding || baseUrl != base) {
          throw const UbusException('路由器已切换');
        }
        final result = states.whereType<PluginRuntime>().toList();
        final variants = result.where((s) => s.id != 'momo').toList();
        if (variants.length > 1) {
          final live = variants.where((s) => s.running).toList();
          result.removeWhere((s) => s.id != 'momo');
          result.insert(
            0,
            live.length == 1 && variants.every((s) => s.manageable)
                ? live.single
                : const PluginRuntime(
                    'nikki',
                    conflict: true,
                    message: 'nikki 与 nikkic 同时存在，无法确定使用哪个服务',
                  ),
          );
        }
        return result;
      });

  Future<PluginRuntime> verifyPlugin(PluginRuntime expected) async {
    const changed = UbusException('服务状态已变化或无操作权限，请刷新');
    if (!pluginIds.contains(expected.id)) throw changed;
    final binding = authBinding;
    final base = baseUrl;
    final family = expected.isNikki ? const {'nikki', 'nikkic'} : const {'momo'};
    bool current() => !isDisposed && authBinding == binding && baseUrl == base;

    var rows = await fetchInitRows(family);
    if (!current()) throw changed;
    final needsFullTable = !rows.any((row) => row.name == expected.id);
    if (needsFullTable) rows = UbusClient.parseServices(await call('rc', 'list'));
    if (!current()) throw changed;
    var states = await _readPluginStates(rows, family);
    if (!current()) throw changed;
    if (!needsFullTable && expected.isNikki &&
        rows.length < family.length && states.any((p) => p.conflict)) {
      // An old vendor build can return only the requested entry even though
      // Nikki's other installed variant appears in its unfiltered table.
      final allRows = UbusClient.parseServices(await call('rc', 'list'));
      if (!current()) throw changed;
      if (allRows.where((row) => family.contains(row.name)).length > rows.length) {
        states = await _readPluginStates(allRows, family);
      }
    }
    final target = states.where((p) => p.id == expected.id).firstOrNull;
    if (!current() || target == null || !target.manageable ||
        !expected.sameInstance(target)) {
      throw changed;
    }
    return target;
  }

  Future<String> pluginControllerSecret(
    PluginRuntime expected,
    bool Function() current,
  ) async {
    if (isDemo || !current() || expected.controller == null) {
      throw const UbusException('无法确认服务归属');
    }
    await verifyPlugin(expected);
    if (!current()) throw const UbusException('路由器已切换');
    // Read just the active secret. Never copy credentials to another variant,
    // the OpenClash preferences, or the diagnostic payload.
    final String secret;
    if (expected.id == 'nikkic' || expected.id == 'momo') {
      final concord = expected.id == 'nikkic';
      // Preserve the JSON string's exact characters. jsonfilter's raw scalar
      // output is newline-delimited and execCommand trims it, so it cannot
      // distinguish a missing field from a failed read or preserve spaces.
      // Read only the controller-specific object, not the full proxy config.
      final result = await runRuntimeInspection(
        RuntimeInspection._(
          concord
              ? "/usr/bin/jsonfilter -i /etc/nikkic/run/controller.json -e '@'"
              : "/usr/bin/jsonfilter -i /etc/momo/run/config.json -e '@.experimental.clash_api'",
          concord ? 'nikkic-secret' : 'momo-secret',
        ),
      );
      secret = _decodeControllerSecret(
        result,
        jsonKey: concord ? 'Secret' : 'secret',
      );
    } else {
      // The generated YAML can override UCI mixin values. JSON quoting keeps
      // whitespace intact while returning only this single scalar.
      final result = await runRuntimeInspection(
        const RuntimeInspection._(r'''command -v yq >/dev/null || exit 127
yq -M -o=json '.secret // ""' /etc/nikki/run/config.yaml''', 'nikki-secret'),
      );
      if (result.code == 127) {
        throw const UbusException('缺少 yq，无法安全读取 Nikki 生效配置中的控制器密钥');
      }
      secret = _decodeControllerSecret(result);
    }
    if (secret.contains(RegExp(r'[\r\n]')) || !current()) {
      throw const UbusException('无法确认服务归属');
    }
    return secret;
  }
}
