import 'models.dart';

/// Compact summary of PassWall / PassWall 2 on the router (shown in AppsView & cached).
class PassWallSummary {
  const PassWallSummary({
    this.installed = false,
    this.running = false,
    this.enabled = false,
    this.backend = 'passwall',
    this.version,
    this.tcpNodeId = '',
    this.tcpNodeLabel = '',
    this.udpNodeId = '',
    this.udpNodeLabel = '',
    this.tcpProxyMode = 'chnroute',
    this.nodeCount = 0,
    this.subscriptionCount = 0,
  });

  final bool installed;
  final bool running;
  final bool enabled;
  final String backend; // 'passwall' | 'passwall2'
  final String? version;
  final String tcpNodeId;
  final String tcpNodeLabel;
  final String udpNodeId;
  final String udpNodeLabel;
  final String tcpProxyMode;
  final int nodeCount;
  final int subscriptionCount;

  String get displayName => backend == 'passwall2' ? 'PassWall 2' : 'PassWall';

  String get modeLabel => passWallProxyModeLabel(tcpProxyMode);

  PassWallSummary copyWith({
    bool? installed,
    bool? running,
    bool? enabled,
    String? backend,
    String? version,
    String? tcpNodeId,
    String? tcpNodeLabel,
    String? udpNodeId,
    String? udpNodeLabel,
    String? tcpProxyMode,
    int? nodeCount,
    int? subscriptionCount,
  }) {
    return PassWallSummary(
      installed: installed ?? this.installed,
      running: running ?? this.running,
      enabled: enabled ?? this.enabled,
      backend: backend ?? this.backend,
      version: version ?? this.version,
      tcpNodeId: tcpNodeId ?? this.tcpNodeId,
      tcpNodeLabel: tcpNodeLabel ?? this.tcpNodeLabel,
      udpNodeId: udpNodeId ?? this.udpNodeId,
      udpNodeLabel: udpNodeLabel ?? this.udpNodeLabel,
      tcpProxyMode: tcpProxyMode ?? this.tcpProxyMode,
      nodeCount: nodeCount ?? this.nodeCount,
      subscriptionCount: subscriptionCount ?? this.subscriptionCount,
    );
  }

  Map<String, dynamic> toJson() => {
    'installed': installed,
    'running': running,
    'enabled': enabled,
    'backend': backend,
    'version': version,
    'tcpNodeId': tcpNodeId,
    'tcpNodeLabel': tcpNodeLabel,
    'udpNodeId': udpNodeId,
    'udpNodeLabel': udpNodeLabel,
    'tcpProxyMode': tcpProxyMode,
    'nodeCount': nodeCount,
    'subscriptionCount': subscriptionCount,
  };

  factory PassWallSummary.fromJson(Map<String, dynamic> json) {
    return PassWallSummary(
      installed: asBool(json['installed']),
      running: asBool(json['running']),
      enabled: asBool(json['enabled']),
      backend: asStr(json['backend']) ?? 'passwall',
      version: asStr(json['version']),
      tcpNodeId: asStr(json['tcpNodeId']) ?? '',
      tcpNodeLabel: asStr(json['tcpNodeLabel']) ?? '',
      udpNodeId: asStr(json['udpNodeId']) ?? '',
      udpNodeLabel: asStr(json['udpNodeLabel']) ?? '',
      tcpProxyMode: asStr(json['tcpProxyMode']) ?? 'chnroute',
      nodeCount: asInt(json['nodeCount']) ?? 0,
      subscriptionCount: asInt(json['subscriptionCount']) ?? 0,
    );
  }
}

/// Individual proxy server node under UCI `config nodes` in `/etc/config/passwall`.
class PassWallNode {
  const PassWallNode({
    required this.section,
    required this.remarks,
    this.type = '',
    this.protocol = '',
    this.address = '',
    this.port = 0,
    this.group = '',
  });

  final String section;
  final String remarks;
  final String type;
  final String protocol;
  final String address;
  final int port;
  final String group;

  String get displayLabel {
    final r = remarks.trim();
    if (r.isNotEmpty) return r;
    if (address.isNotEmpty && port > 0) return '$address:$port';
    if (address.isNotEmpty) return address;
    return section;
  }

  String get groupLabel => group.trim().isEmpty ? '默认分组' : group.trim();

  String get protocolBadge {
    final p = protocol.trim();
    if (p.isNotEmpty) return p.toUpperCase();
    final t = type.trim();
    if (t.isNotEmpty) return t;
    return 'Node';
  }

  String get subtitle {
    final parts = <String>[
      protocolBadge,
      if (address.isNotEmpty) port > 0 ? '$address:$port' : address,
    ];
    return parts.join(' · ');
  }
}

/// Subscription entry under UCI `config subscribe_list`.
class PassWallSubscription {
  const PassWallSubscription({
    required this.section,
    required this.remark,
    required this.url,
    this.enabled = true,
  });

  final String section;
  final String remark;
  final String url;
  final bool enabled;

  PassWallSubscription copyWith({
    String? section,
    String? remark,
    String? url,
    bool? enabled,
  }) {
    return PassWallSubscription(
      section: section ?? this.section,
      remark: remark ?? this.remark,
      url: url ?? this.url,
      enabled: enabled ?? this.enabled,
    );
  }
}

/// Full UCI configuration & nodes snapshot for PassWall workspace.
class PassWallConfig {
  const PassWallConfig({
    this.backend = 'passwall',
    this.globalSection = '@global[0]',
    this.installed = false,
    this.running = false,
    this.enabled = false,
    this.uciEnabled = false,
    this.version,
    this.tcpNode = 'nil',
    this.udpNode = 'same',
    this.tcpProxyMode = 'chnroute',
    this.udpProxyMode = 'chnroute',
    this.localhostProxy = true,
    this.clientProxy = true,
    this.dnsShunt = 'chinadns-ng',
    this.remoteDns = '1.1.1.1',
    this.nodes = const [],
    this.subscriptions = const [],
  });

  final String backend;
  final String globalSection;
  final bool installed;
  final bool running;
  final bool enabled;
  final bool uciEnabled;
  final String? version;
  final String tcpNode;
  final String udpNode;
  final String tcpProxyMode;
  final String udpProxyMode;
  final bool localhostProxy;
  final bool clientProxy;
  final String dnsShunt;
  final String remoteDns;
  final List<PassWallNode> nodes;
  final List<PassWallSubscription> subscriptions;

  String get displayName => backend == 'passwall2' ? 'PassWall 2' : 'PassWall';

  PassWallNode? nodeById(String id) {
    final clean = id.trim();
    if (clean.isEmpty || clean == 'nil' || clean == 'same') return null;
    for (final n in nodes) {
      if (n.section == clean) return n;
    }
    return null;
  }

  String get activeTcpNodeLabel {
    final n = nodeById(tcpNode);
    if (n != null) return n.displayLabel;
    if (tcpNode.isEmpty || tcpNode == 'nil') return '未选择主节点';
    return tcpNode;
  }

  String get activeUdpNodeLabel {
    final u = udpNode.trim();
    if (u == 'same') return '与 TCP 相同';
    if (u.isEmpty || u == 'nil') return '不代理';
    return nodeById(u)?.displayLabel ?? u;
  }

  List<String> get nodeGroups {
    final seen = <String>{};
    final out = <String>[];
    for (final n in nodes) {
      final g = n.groupLabel;
      if (seen.add(g)) out.add(g);
    }
    return out;
  }

  PassWallSummary toSummary() => PassWallSummary(
    installed: installed,
    running: running,
    enabled: enabled,
    backend: backend,
    version: version,
    tcpNodeId: tcpNode,
    tcpNodeLabel: activeTcpNodeLabel,
    udpNodeId: udpNode,
    udpNodeLabel: activeUdpNodeLabel,
    tcpProxyMode: tcpProxyMode,
    nodeCount: nodes.length,
    subscriptionCount: subscriptions.length,
  );
}

String passWallProxyModeLabel(String mode) {
  return switch (mode.trim().toLowerCase()) {
    'chnroute' => '绕过大陆',
    'gfwlist' => 'GFW 列表',
    'global' => '全局代理',
    'disable' || 'direct' => '直连关闭',
    'returnhome' => '回国模式',
    'proxy' => '规则代理',
    _ => mode.isEmpty ? '绕过大陆' : mode,
  };
}
