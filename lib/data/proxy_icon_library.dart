import 'dart:convert';

import 'models.dart';

/// Built-in popular Clash / Zashboard / QuantumultX icon library presets.
class ProxyIconLibraryPreset {
  const ProxyIconLibraryPreset({
    required this.id,
    required this.name,
    required this.subtitle,
    required this.url,
    this.fallbackUrl,
  });

  final String id;
  final String name;
  final String subtitle;
  final String url;
  final String? fallbackUrl;

  static const List<ProxyIconLibraryPreset> presets = [
    ProxyIconLibraryPreset(
      id: 'orz3_color',
      name: 'Orz-3 彩色',
      subtitle: 'Orz-3/mini · 彩色圆角图标',
      url: 'https://testingcf.jsdelivr.net/gh/Orz-3/mini@master/miniColor.json',
      fallbackUrl:
          'https://raw.githubusercontent.com/Orz-3/mini/master/miniColor.json',
    ),
    ProxyIconLibraryPreset(
      id: 'orz3_alpha',
      name: 'Orz-3 透明',
      subtitle: 'Orz-3/mini · 透明底简约图标',
      url: 'https://testingcf.jsdelivr.net/gh/Orz-3/mini@master/mini.json',
      fallbackUrl:
          'https://raw.githubusercontent.com/Orz-3/mini/master/mini.json',
    ),
    ProxyIconLibraryPreset(
      id: 'qure_color',
      name: 'Qure 彩色',
      subtitle: 'Koolson/Qure · 彩色服务与地区',
      url:
          'https://testingcf.jsdelivr.net/gh/Koolson/Qure@master/Other/QureColor.json',
      fallbackUrl:
          'https://raw.githubusercontent.com/Koolson/Qure/master/Other/QureColor.json',
    ),
    ProxyIconLibraryPreset(
      id: 'qure_mini',
      name: 'Qure 简约',
      subtitle: 'Koolson/Qure · 极简纯色风格',
      url:
          'https://testingcf.jsdelivr.net/gh/Koolson/Qure@master/Other/Quremini.json',
      fallbackUrl:
          'https://raw.githubusercontent.com/Koolson/Qure/master/Other/Quremini.json',
    ),
  ];
}

/// A single icon entry inside a loaded icon library.
class ProxyIconEntry {
  ProxyIconEntry({required this.name, required this.url})
    : normalizedKey = normalizeIconKey(name);

  final String name;
  final String url;
  final String normalizedKey;

  String get displayName {
    final base = name.trim();
    final dot = base.lastIndexOf('.');
    return dot > 0 ? base.substring(0, dot) : base;
  }

  bool get isSvg => ProxyIconUrlHelper.isSvgUrl(url);

  Map<String, dynamic> toJson() => {'name': name, 'url': url};

  factory ProxyIconEntry.fromJson(Map<String, dynamic> json) {
    return ProxyIconEntry(
      name: asStr(json['name']) ?? '',
      url: asStr(json['url']) ?? asStr(json['icon']) ?? '',
    );
  }
}

/// A loaded remote or local icon library containing a collection of icons.
class ProxyIconLibrarySource {
  const ProxyIconLibrarySource({
    required this.id,
    required this.name,
    this.url = '',
    this.description = '',
    this.enabled = true,
    this.updatedAtMs = 0,
    this.icons = const [],
  });

  final String id;
  final String name;
  final String url;
  final String description;
  final bool enabled;
  final int updatedAtMs;
  final List<ProxyIconEntry> icons;

  ProxyIconLibrarySource copyWith({
    String? name,
    String? url,
    String? description,
    bool? enabled,
    int? updatedAtMs,
    List<ProxyIconEntry>? icons,
  }) {
    return ProxyIconLibrarySource(
      id: id,
      name: name ?? this.name,
      url: url ?? this.url,
      description: description ?? this.description,
      enabled: enabled ?? this.enabled,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      icons: icons ?? this.icons,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'url': url,
    'description': description,
    'enabled': enabled,
    'updatedAtMs': updatedAtMs,
    'icons': [for (final i in icons) i.toJson()],
  };

  factory ProxyIconLibrarySource.fromJson(Map<String, dynamic> json) {
    final rawIcons = asList(json['icons']);
    final icons = <ProxyIconEntry>[];
    for (final item in rawIcons) {
      if (item is Map) {
        final entry = ProxyIconEntry.fromJson(asMap(item));
        if (entry.name.isNotEmpty && entry.url.isNotEmpty) {
          icons.add(entry);
        }
      }
    }
    return ProxyIconLibrarySource(
      id: asStr(json['id']) ?? 'lib_${DateTime.now().microsecondsSinceEpoch}',
      name: asStr(json['name']) ?? '自定义图标库',
      url: asStr(json['url']) ?? '',
      description: asStr(json['description']) ?? '',
      enabled: asBool(json['enabled'], fallback: true),
      updatedAtMs: asInt(json['updatedAtMs']) ?? 0,
      icons: icons,
    );
  }
}

/// A Zashboard-compatible `icon-reflect-list` mapping rule (`name -> icon`).
class ProxyIconReflectRule {
  const ProxyIconReflectRule({
    required this.id,
    required this.name,
    required this.icon,
    this.isRegex = false,
  });

  final String id;
  final String name;
  final String icon;
  final bool isRegex;

  ProxyIconReflectRule copyWith({
    String? name,
    String? icon,
    bool? isRegex,
  }) {
    return ProxyIconReflectRule(
      id: id,
      name: name ?? this.name,
      icon: icon ?? this.icon,
      isRegex: isRegex ?? this.isRegex,
    );
  }

  Map<String, dynamic> toJson() => {
    'uuid': id,
    'name': name,
    'icon': icon,
    if (isRegex) 'isRegex': true,
  };

  /// Zashboard `icon-reflect-list` compatible export map.
  Map<String, dynamic> toZashboardJson() => {
    'name': name,
    'icon': icon,
    'uuid': id,
  };

  factory ProxyIconReflectRule.fromJson(Map<String, dynamic> json) {
    final id =
        asStr(json['uuid']) ??
        asStr(json['id']) ??
        'rule_${DateTime.now().microsecondsSinceEpoch}';
    return ProxyIconReflectRule(
      id: id,
      name: asRawStr(json['name']) ?? '',
      icon: asStr(json['icon']) ?? asStr(json['url']) ?? '',
      isRegex: asBool(json['isRegex']),
    );
  }
}

/// Result of parsing a remote URL or pasted/imported JSON document.
class ParsedProxyIconImport {
  const ParsedProxyIconImport({
    this.library,
    this.reflectRules = const [],
  });

  final ProxyIconLibrarySource? library;
  final List<ProxyIconReflectRule> reflectRules;

  bool get isEmpty => library == null && reflectRules.isEmpty;
}

/// Normalizes an icon filename or token (strips extension, lowercases, removes
/// punctuation/separators) for fast fuzzy lookup.
String normalizeIconKey(String raw) {
  var s = raw.trim();
  final dot = s.lastIndexOf('.');
  if (dot > 0) {
    final ext = s.substring(dot + 1).toLowerCase();
    if (ext == 'png' ||
        ext == 'webp' ||
        ext == 'jpg' ||
        ext == 'jpeg' ||
        ext == 'gif' ||
        ext == 'svg' ||
        ext == 'ico') {
      s = s.substring(0, dot);
    }
  }
  return s
      .toLowerCase()
      .replaceAll(RegExp(r'[\s_\-\+\(\)\[\]\{\}·•/\\]+'), '')
      .trim();
}

abstract final class ProxyIconUrlHelper {
  static final RegExp _rawGithubRe = RegExp(
    r'^https?://raw\.githubusercontent\.com/([^/]+)/([^/]+)/(?:refs/heads/)?([^/]+)/(.+)$',
    caseSensitive: false,
  );

  static bool isValidIconSource(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return false;
    final lower = s.toLowerCase();
    return lower.startsWith('https://') ||
        lower.startsWith('http://') ||
        lower.startsWith('data:image/');
  }

  static bool isSvgUrl(String raw) {
    final lower = raw.trim().toLowerCase();
    if (lower.startsWith('data:image/svg')) return true;
    final uri = Uri.tryParse(lower);
    final path = uri?.path ?? lower;
    return path.endsWith('.svg');
  }

  /// Optionally rewrites `raw.githubusercontent.com` icon URLs to jsDelivr CDN
  /// (`testingcf.jsdelivr.net/gh/...`) for reliable loading in mainland China.
  static String resolveDisplayUrl(
    String raw, {
    required bool cdnAcceleration,
  }) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty || !cdnAcceleration) return trimmed;
    final m = _rawGithubRe.firstMatch(trimmed);
    if (m == null) return trimmed;
    final owner = m.group(1)!;
    final repo = m.group(2)!;
    final branch = m.group(3)!;
    final path = m.group(4)!;
    return 'https://testingcf.jsdelivr.net/gh/$owner/$repo@$branch/$path';
  }
}

/// Parses Clash/QuantumultX icon gallery JSONs (Orz-3, Qure, etc.) and
/// Zashboard `icon-reflect-list` JSON / settings backups.
abstract final class ProxyIconLibraryParser {
  static ParsedProxyIconImport parse(
    String rawText, {
    String? sourceUrl,
    String? fallbackName,
  }) {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return const ParsedProxyIconImport();
    final Object? decoded;
    try {
      decoded = jsonDecode(trimmed);
    } catch (_) {
      return const ParsedProxyIconImport();
    }

    final nowMs = DateTime.now().millisecondsSinceEpoch;
    final cleanUrl = (sourceUrl ?? '').trim();

    if (decoded is Map) {
      final map = asMap(decoded);

      // 1. Standard Clash / QuantumultX / Orz-3 / Qure Icon Gallery JSON:
      //    {"name": "...", "description": "...", "icons": [{"name": "...", "url": "..."}]}
      if (map['icons'] is List) {
        final entries = <ProxyIconEntry>[];
        for (final item in asList(map['icons'])) {
          if (item is Map) {
            final e = ProxyIconEntry.fromJson(asMap(item));
            if (e.name.isNotEmpty &&
                ProxyIconUrlHelper.isValidIconSource(e.url)) {
              entries.add(e);
            }
          }
        }
        if (entries.isNotEmpty) {
          final name =
              asStr(map['name']) ??
              fallbackName ??
              _deriveNameFromUrl(cleanUrl) ??
              '在线图标库';
          final desc = asStr(map['description']) ?? '';
          final id = cleanUrl.isNotEmpty
              ? 'url_${cleanUrl.hashCode.toUnsigned(32)}'
              : 'local_$nowMs';
          return ParsedProxyIconImport(
            library: ProxyIconLibrarySource(
              id: id,
              name: name,
              url: cleanUrl,
              description: desc,
              enabled: true,
              updatedAtMs: nowMs,
              icons: entries,
            ),
          );
        }
      }

      // 2. Zashboard settings export JSON:
      //    {"config/icon-reflect-list": "[{\"name\":...,\"icon\":...,\"uuid\":...}]"}
      //    or {"icon-reflect-list": [...]}
      final rawReflect =
          map['config/icon-reflect-list'] ??
          map['icon-reflect-list'] ??
          map['iconReflectList'];
      if (rawReflect != null) {
        final rules = _parseReflectListValue(rawReflect, nowMs);
        if (rules.isNotEmpty) {
          return ParsedProxyIconImport(reflectRules: rules);
        }
      }

      // 3. Flat key-value map: {"香港节点": "https://.../HK.png", ...}
      final flatRules = <ProxyIconReflectRule>[];
      var idx = 0;
      map.forEach((k, v) {
        if (v is String && ProxyIconUrlHelper.isValidIconSource(v)) {
          final key = k.trim();
          if (key.isNotEmpty) {
            flatRules.add(
              ProxyIconReflectRule(
                id: 'rule_${nowMs}_${idx++}',
                name: key,
                icon: v.trim(),
              ),
            );
          }
        }
      });
      if (flatRules.isNotEmpty) {
        return ParsedProxyIconImport(reflectRules: flatRules);
      }
    }

    if (decoded is List) {
      // Distinguish Zashboard reflect-list (`[{"name": ..., "icon": ..., "uuid": ...}]`)
      // from a raw icon library list (`[{"name": "HK.png", "url": "..."}]`).
      final hasIconField = decoded.any(
        (e) => e is Map && e.containsKey('icon'),
      );
      if (hasIconField) {
        final rules = _parseReflectListValue(decoded, nowMs);
        if (rules.isNotEmpty) {
          return ParsedProxyIconImport(reflectRules: rules);
        }
      }
      final entries = <ProxyIconEntry>[];
      for (final item in decoded) {
        if (item is Map) {
          final e = ProxyIconEntry.fromJson(asMap(item));
          if (e.name.isNotEmpty &&
              ProxyIconUrlHelper.isValidIconSource(e.url)) {
            entries.add(e);
          }
        }
      }
      if (entries.isNotEmpty) {
        final name =
            fallbackName ?? _deriveNameFromUrl(cleanUrl) ?? '自定义图标库';
        final id = cleanUrl.isNotEmpty
            ? 'url_${cleanUrl.hashCode.toUnsigned(32)}'
            : 'local_$nowMs';
        return ParsedProxyIconImport(
          library: ProxyIconLibrarySource(
            id: id,
            name: name,
            url: cleanUrl,
            enabled: true,
            updatedAtMs: nowMs,
            icons: entries,
          ),
        );
      }
    }

    return const ParsedProxyIconImport();
  }

  static List<ProxyIconReflectRule> _parseReflectListValue(
    Object? raw,
    int nowMs,
  ) {
    Object? listObj = raw;
    if (raw is String) {
      try {
        listObj = jsonDecode(raw);
      } catch (_) {
        return const [];
      }
    }
    if (listObj is! List) return const [];
    final rules = <ProxyIconReflectRule>[];
    var idx = 0;
    for (final item in listObj) {
      if (item is! Map) continue;
      final m = asMap(item);
      final name = (asRawStr(m['name']) ?? '').trim();
      final icon = (asStr(m['icon']) ?? asStr(m['url']) ?? '').trim();
      if (name.isEmpty || !ProxyIconUrlHelper.isValidIconSource(icon)) {
        continue;
      }
      final id = asStr(m['uuid']) ?? asStr(m['id']) ?? 'rule_${nowMs}_${idx++}';
      rules.add(
        ProxyIconReflectRule(
          id: id,
          name: name,
          icon: icon,
          isRegex: asBool(m['isRegex']),
        ),
      );
    }
    return rules;
  }

  static String? _deriveNameFromUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.pathSegments.isEmpty) return null;
    final last = uri.pathSegments.last.trim();
    if (last.isEmpty) return null;
    return last.replaceFirst(RegExp(r'\.json$', caseSensitive: false), '');
  }
}

/// Fast indexed resolver that matches Mihomo proxy group names against:
/// 1. User custom `icon-reflect-list` rules (exact, then keyword/regex),
/// 2. Mihomo config `group.icon` (unless [preferLibraryOverConfig] is true),
/// 3. Enabled icon libraries via exact name, bilingual Clash aliases, and token match.
class ProxyIconResolver {
  ProxyIconResolver({
    required this.libraries,
    required this.reflectRules,
    this.preferLibraryOverConfig = false,
    this.cdnAcceleration = true,
  }) {
    _buildIndex();
  }

  final List<ProxyIconLibrarySource> libraries;
  final List<ProxyIconReflectRule> reflectRules;
  final bool preferLibraryOverConfig;
  final bool cdnAcceleration;

  // Normalized key -> best URL (prefers non-SVG raster URLs for Flutter Image).
  final Map<String, String> _exactIndex = {};
  final List<({String key, String url})> _entries = [];
  final Map<String, String?> _cache = {};

  void _buildIndex() {
    for (final lib in libraries) {
      if (!lib.enabled) continue;
      for (final icon in lib.icons) {
        if (icon.normalizedKey.isEmpty ||
            !ProxyIconUrlHelper.isValidIconSource(icon.url)) {
          continue;
        }
        final existing = _exactIndex[icon.normalizedKey];
        if (existing == null ||
            (ProxyIconUrlHelper.isSvgUrl(existing) && !icon.isSvg)) {
          _exactIndex[icon.normalizedKey] = icon.url;
        }
        if (!icon.isSvg) {
          _entries.add((key: icon.normalizedKey, url: icon.url));
        }
      }
    }
  }

  String? resolve({required String groupName, String configIcon = ''}) {
    final cacheKey = '$groupName\u0000$configIcon';
    if (_cache.containsKey(cacheKey)) {
      return _cache[cacheKey];
    }
    final resolved = _resolveUncached(groupName, configIcon);
    final finalUrl = resolved == null || resolved.isEmpty
        ? null
        : ProxyIconUrlHelper.resolveDisplayUrl(
            resolved,
            cdnAcceleration: cdnAcceleration,
          );
    _cache[cacheKey] = finalUrl;
    return finalUrl;
  }

  String? _resolveUncached(String groupName, String configIcon) {
    final trimmedName = groupName.trim();
    if (trimmedName.isEmpty) return null;

    // 1. Custom Zashboard icon-reflect-list rules (exact match first)
    final lowerName = trimmedName.toLowerCase();
    for (final r in reflectRules) {
      final rn = r.name.trim();
      if (rn.isEmpty || !ProxyIconUrlHelper.isValidIconSource(r.icon)) continue;
      if (!r.isRegex && rn.toLowerCase() == lowerName) {
        return r.icon;
      }
    }
    // Second pass: regex or keyword substring match
    for (final r in reflectRules) {
      final rn = r.name.trim();
      if (rn.isEmpty || !ProxyIconUrlHelper.isValidIconSource(r.icon)) continue;
      final isSlashRegex =
          rn.length >= 3 && rn.startsWith('/') && rn.endsWith('/');
      if (r.isRegex || isSlashRegex) {
        final pattern = isSlashRegex ? rn.substring(1, rn.length - 1) : rn;
        try {
          if (RegExp(pattern, caseSensitive: false).hasMatch(trimmedName)) {
            return r.icon;
          }
        } catch (_) {}
      } else if (lowerName.contains(rn.toLowerCase())) {
        return r.icon;
      }
    }

    final hasConfigIcon = ProxyIconUrlHelper.isValidIconSource(configIcon);

    // 2. Mihomo config native `icon` field (default precedence)
    if (!preferLibraryOverConfig && hasConfigIcon) {
      return configIcon;
    }

    // 3. Loaded Icon Library smart lookup
    final fromLibrary = _matchFromLibraries(trimmedName);
    if (fromLibrary != null) {
      return fromLibrary;
    }

    // 4. Fallback to config icon if preferLibraryOverConfig was enabled
    if (hasConfigIcon) {
      return configIcon;
    }
    return null;
  }

  String? _matchFromLibraries(String groupName) {
    if (_exactIndex.isEmpty) return null;

    // 3a. Direct normalized name match
    final fullKey = normalizeIconKey(groupName);
    if (fullKey.isNotEmpty) {
      final direct = _exactIndex[fullKey];
      if (direct != null) return direct;
    }

    // 3b. Strip leading emojis/symbols and try exact match
    final asciiTokens = RegExp(r'[A-Za-z0-9]+')
        .allMatches(groupName)
        .map((m) => m.group(0)!.toLowerCase())
        .toList();
    if (asciiTokens.isNotEmpty) {
      final joinedAscii = asciiTokens.join();
      final hit = _exactIndex[joinedAscii];
      if (hit != null) return hit;
    }

    // 3c. Bilingual Clash/OpenClash alias table (regions, streaming, apps, routing)
    final lower = groupName.toLowerCase();
    for (final entry in _aliasRules) {
      var matched = false;
      for (final kw in entry.keywords) {
        if (lower.contains(kw)) {
          matched = true;
          break;
        }
      }
      if (!matched) continue;
      for (final candidateKey in entry.iconKeys) {
        final hit = _exactIndex[candidateKey];
        if (hit != null) return hit;
      }
    }

    // 3d. Individual ASCII tokens (longest first, length >= 3) exact match
    if (asciiTokens.isNotEmpty) {
      final sortedTokens = [...asciiTokens]
        ..sort((a, b) => b.length.compareTo(a.length));
      for (final tok in sortedTokens) {
        if (tok.length < 3) continue;
        final hit = _exactIndex[tok];
        if (hit != null) return hit;
      }
      // Substring match against library entries for distinctive tokens (length >= 4)
      for (final tok in sortedTokens) {
        if (tok.length < 4) continue;
        for (final entry in _entries) {
          if (entry.key == tok || entry.key.contains(tok)) {
            return entry.url;
          }
        }
      }
    }

    return null;
  }

  /// Ordered from more-specific services/regions to broader routing categories.
  static const List<({List<String> keywords, List<String> iconKeys})>
  _aliasRules = [
    // AI / LLM
    (
      keywords: ['openai', 'chatgpt', 'gpt'],
      iconKeys: ['openai', 'chatgpt', 'ai', 'bot'],
    ),
    (
      keywords: ['claude', 'anthropic'],
      iconKeys: ['claude', 'ai', 'openai', 'bot'],
    ),
    (
      keywords: ['gemini', 'bard'],
      iconKeys: ['gemini', 'google', 'ai', 'openai'],
    ),
    (
      keywords: ['copilot'],
      iconKeys: ['copilot', 'microsoft', 'ai', 'openai'],
    ),
    (
      keywords: ['ai', '人工智能', '大模型'],
      iconKeys: ['ai', 'openai', 'chatgpt', 'bot'],
    ),

    // Streaming & Entertainment
    (keywords: ['netflix', '奈飞', '网飞'], iconKeys: ['netflix', 'nf']),
    (keywords: ['youtube', '油管', 'ytb'], iconKeys: ['youtube', 'ytb']),
    (
      keywords: ['disney', '迪士尼'],
      iconKeys: ['disneyplus', 'disney', 'disneyp'],
    ),
    (
      keywords: ['bilibili', '哔哩哔哩', 'b站'],
      iconKeys: ['bilibili', 'bili'],
    ),
    (keywords: ['spotify', '声破天'], iconKeys: ['spotify']),
    (keywords: ['tiktok', '抖音'], iconKeys: ['tiktok', 'douyin']),
    (keywords: ['emby'], iconKeys: ['emby', 'media']),
    (keywords: ['bahamut', '巴哈姆特'], iconKeys: ['bahamut']),
    (keywords: ['hbo', 'max'], iconKeys: ['hbomax', 'hbo']),
    (keywords: ['twitch'], iconKeys: ['twitch']),
    (keywords: ['hulu'], iconKeys: ['hulu']),
    (keywords: ['prime', 'amazon'], iconKeys: ['primevideo', 'amazon']),
    (
      keywords: ['国外媒体', '国际媒体', '流媒体', 'globalmedia', 'streaming'],
      iconKeys: ['globalmedia', 'streaming', 'media', 'foreignmedia', 'youtube'],
    ),
    (
      keywords: ['国内媒体', '港台媒体', 'asianmedia', 'domesticmedia'],
      iconKeys: ['domesticmedia', 'asianmedia', 'bilibili', 'media'],
    ),

    // Messaging & Social
    (
      keywords: ['telegram', '电报', 'tg', '✈️'],
      iconKeys: ['telegram', 'tg'],
    ),
    (keywords: ['twitter', '推特'], iconKeys: ['twitter', 'x']),
    (keywords: ['discord'], iconKeys: ['discord']),
    (keywords: ['instagram', 'ins'], iconKeys: ['instagram']),
    (keywords: ['facebook', 'meta'], iconKeys: ['facebook']),
    (keywords: ['whatsapp'], iconKeys: ['whatsapp']),
    (keywords: ['line'], iconKeys: ['line']),
    (keywords: ['reddit'], iconKeys: ['reddit']),
    (keywords: ['wechat', '微信'], iconKeys: ['wechat']),

    // Big Tech & Services
    (keywords: ['github'], iconKeys: ['github']),
    (
      keywords: ['google', '谷歌', 'fcm'],
      iconKeys: ['google', 'googlefcm', 'googlesearch'],
    ),
    (
      keywords: ['apple', '苹果', 'icloud', 'appstore', '🍎'],
      iconKeys: ['apple', 'icloud', 'appstore'],
    ),
    (
      keywords: ['microsoft', '微软', 'onedrive', 'bing', 'office'],
      iconKeys: ['microsoft', 'onedrive', 'bing'],
    ),
    (keywords: ['paypal', '贝宝'], iconKeys: ['paypal']),
    (keywords: ['cloudflare', 'cf'], iconKeys: ['cloudflare']),
    (keywords: ['docker'], iconKeys: ['docker']),
    (keywords: ['speedtest', '测速'], iconKeys: ['speedtest', 'auto']),
    (keywords: ['scholar', '学术'], iconKeys: ['scholar', 'google']),
    (keywords: ['crypto', '币安', 'binance', 'okx'], iconKeys: ['crypto', 'binance']),

    // Gaming
    (keywords: ['steam'], iconKeys: ['steam', 'game']),
    (keywords: ['epic'], iconKeys: ['epic', 'game']),
    (keywords: ['nintendo', '任天堂', 'switch'], iconKeys: ['nintendo', 'game']),
    (keywords: ['playstation', 'sony', 'psn'], iconKeys: ['playstation', 'game']),
    (keywords: ['xbox'], iconKeys: ['xbox', 'microsoft', 'game']),
    (
      keywords: ['游戏', 'game', 'gaming', '🎮'],
      iconKeys: ['game', 'steam', 'gaming'],
    ),

    // Regions & Countries
    (
      keywords: ['香港', '🇭🇰', 'hongkong', 'hong kong', 'hk'],
      iconKeys: ['hk', 'hongkong'],
    ),
    (
      keywords: ['台湾', '台灣', '🇹🇼', 'taiwan', 'tw'],
      iconKeys: ['tw', 'taiwan'],
    ),
    (
      keywords: ['日本', '🇯🇵', 'japan', 'jp'],
      iconKeys: ['jp', 'japan'],
    ),
    (
      keywords: ['新加坡', '狮城', '獅城', '🇸🇬', 'singapore', 'sg'],
      iconKeys: ['sg', 'singapore'],
    ),
    (
      keywords: ['美国', '美國', '🇺🇸', 'united states', 'america', 'usa', 'us'],
      iconKeys: ['us', 'unitedstates', 'usa', 'america'],
    ),
    (
      keywords: ['韩国', '韓國', '🇰🇷', 'korea', 'kr'],
      iconKeys: ['kr', 'korea', 'southkorea'],
    ),
    (
      keywords: ['英国', '英國', '🇬🇧', 'united kingdom', 'britain', 'uk'],
      iconKeys: ['uk', 'unitedkingdom', 'gb'],
    ),
    (
      keywords: ['德国', '德國', '🇩🇪', 'germany', 'de'],
      iconKeys: ['de', 'germany'],
    ),
    (
      keywords: ['法国', '法國', '🇫🇷', 'france', 'fr'],
      iconKeys: ['fr', 'france'],
    ),
    (
      keywords: ['加拿大', '🇨🇦', 'canada', 'ca'],
      iconKeys: ['ca', 'canada'],
    ),
    (
      keywords: ['澳大利亚', '澳洲', '🇦🇺', 'australia', 'au'],
      iconKeys: ['au', 'australia'],
    ),
    (
      keywords: ['俄罗斯', '俄国', '🇷🇺', 'russia', 'ru'],
      iconKeys: ['ru', 'russia'],
    ),
    (
      keywords: ['印度', '🇮🇳', 'india', 'in'],
      iconKeys: ['in', 'india'],
    ),
    (
      keywords: ['荷兰', '荷蘭', '🇳🇱', 'netherlands', 'nl'],
      iconKeys: ['nl', 'netherlands'],
    ),
    (
      keywords: ['瑞士', '🇨🇭', 'switzerland'],
      iconKeys: ['ch', 'switzerland'],
    ),
    (
      keywords: ['土耳其', '🇹🇷', 'turkey', 'tr'],
      iconKeys: ['tr', 'turkey'],
    ),
    (
      keywords: ['阿根廷', '🇦🇷', 'argentina'],
      iconKeys: ['ar', 'argentina'],
    ),
    (
      keywords: ['巴西', '🇧🇷', 'brazil'],
      iconKeys: ['br', 'brazil'],
    ),
    (
      keywords: ['马来西亚', '馬來西亞', '🇲🇾', 'malaysia'],
      iconKeys: ['my', 'malaysia'],
    ),
    (
      keywords: ['越南', '🇻🇳', 'vietnam'],
      iconKeys: ['vn', 'vietnam'],
    ),
    (
      keywords: ['泰国', '泰國', '🇹🇭', 'thailand'],
      iconKeys: ['th', 'thailand'],
    ),
    (
      keywords: ['菲律宾', '菲律賓', '🇵🇭', 'philippines'],
      iconKeys: ['ph', 'philippines'],
    ),
    (
      keywords: ['欧洲', '歐洲', '🇪🇺', 'europe', 'eu'],
      iconKeys: ['eu', 'europeanunion', 'europe'],
    ),

    // Core Proxy / Routing Categories (keep after specific services/regions)
    (
      keywords: ['广告', '去广告', '拦截', '隐私', 'adblock', 'reject', 'hijack', '🛑', '🍃'],
      iconKeys: ['reject', 'adblock', 'advertising', 'ban', 'privacy', 'guard'],
    ),
    (
      keywords: ['漏网之鱼', '兜底', '最终', 'final', '🐟'],
      iconKeys: ['final', 'fish', 'worldmap', 'global'],
    ),
    (
      keywords: ['直连', '国内', '大陆', '中国', 'direct', 'china', 'domestic', '🎯', '🇨🇳'],
      iconKeys: ['direct', 'cn', 'china', 'domestic', 'chinamap'],
    ),
    (
      keywords: ['自动', '测速', '优选', 'auto', 'urltest', '♻️', '⚡'],
      iconKeys: ['auto', 'urltest', 'speedtest', 'flash', 'rocket'],
    ),
    (
      keywords: ['故障', '转移', '容灾', 'fallback'],
      iconKeys: ['fallback', 'available', 'auto'],
    ),
    (
      keywords: ['均衡', '负载', 'loadbalance', 'balance'],
      iconKeys: ['loadbalance', 'balance', 'available'],
    ),
    (
      keywords: ['手动', '切换', 'select', 'manual'],
      iconKeys: ['select', 'proxy', 'rocket', 'global'],
    ),
    (
      keywords: ['节点', '代理', '全球', 'proxy', 'global', '🚀', '🌍'],
      iconKeys: ['proxy', 'global', 'rocket', 'worldmap', 'airport'],
    ),
  ];
}
