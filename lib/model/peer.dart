/// 对端（peer）相关的数据模型，对齐 Kotlin 版 `PeerInfo.kt`。
///
/// 上游 `collectNetworkInfos()` 返回的 JSON 里，一个对端可能有多条连接
/// （UDP 直连 + 中继），`default_conn_id` 指定主连接。界面默认展示主连接，
/// 否则多路径并存时会显示成随机的一条，延迟/丢包对不上用户预期。
library;

class PeerConnStats {
  const PeerConnStats({
    this.rxBytes = 0,
    this.txBytes = 0,
    this.rxPackets = 0,
    this.txPackets = 0,
    this.latencyUs = 0,
  });

  final int rxBytes;
  final int txBytes;
  final int rxPackets;
  final int txPackets;
  final int latencyUs;

  factory PeerConnStats.fromJson(Map<String, dynamic> j) => PeerConnStats(
        // 这些计数在上游是**字符串**（大整数为避免 JS 精度问题转成文本）
        rxBytes: _int(j['rx_bytes']),
        txBytes: _int(j['tx_bytes']),
        rxPackets: _int(j['rx_packets']),
        txPackets: _int(j['tx_packets']),
        latencyUs: _int(j['latency_us']),
      );
}

class PeerConnInfo {
  const PeerConnInfo({
    this.connId = '',
    this.peerId = 0,
    this.tunnelProto = '',
    this.localAddrUrl = '',
    this.remoteAddrUrl = '',
    this.stats,
    this.lossRate = 0,
    this.isClosed = false,
  });

  final String connId;
  final int peerId;
  final String tunnelProto;

  /// 隧道两端地址，详情里展示，例如 udp://0.0.0.0:43375
  final String localAddrUrl;
  final String remoteAddrUrl;
  final PeerConnStats? stats;
  final double lossRate;
  final bool isClosed;

  factory PeerConnInfo.fromJson(Map<String, dynamic> j) => PeerConnInfo(
        connId: _str(j['conn_id']),
        peerId: _int(j['peer_id']),
        tunnelProto: _str((j['tunnel'] as Map?)?['tunnel_type']),
        localAddrUrl: _str(_nested(j['tunnel'], 'local_addr', 'url')),
        remoteAddrUrl: _str(_nested(j['tunnel'], 'remote_addr', 'url')),
        stats: j['stats'] is Map
            ? PeerConnStats.fromJson(
                (j['stats'] as Map).cast<String, dynamic>())
            : null,
        // pbjson 省略 0.0，缺键即 0
        // loss_rate 在部分连接上缺失（实测帧里没有该键）
        lossRate: _double(j['loss_rate']),
        isClosed: j['is_closed'] as bool? ?? false,
      );
}

class PeerInfo {
  const PeerInfo({
    this.peerId = 0,
    this.conns = const [],
    this.defaultConnId = '',
  });

  final int peerId;
  final List<PeerConnInfo> conns;
  final String defaultConnId;

  /// 主连接：优先上游指定的 `default_conn_id`，找不到退回第一条。
  PeerConnInfo? get primaryConn {
    for (final c in conns) {
      if (c.connId == defaultConnId) return c;
    }
    return conns.isEmpty ? null : conns.first;
  }

  factory PeerInfo.fromJson(Map<String, dynamic> j) => PeerInfo(
        peerId: _int(j['peer_id']),
        conns: ((j['conns'] as List?) ?? const [])
            .map((e) => PeerConnInfo.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
        defaultConnId: _str(j['default_conn_id']),
      );
}

/// 路由条目：描述「从我这到某对端的路径」。
class PeerRoute {
  const PeerRoute({
    this.peerId = 0,
    this.ipv4Addr,
    this.nextHopPeerId = 0,
    this.cost = 0,
    this.hostname = '',
    this.version = '',
    this.pathLatencyUs = 0,
    this.proxyCidrs = const [],
  });

  final int peerId;
  final String? ipv4Addr;
  final int nextHopPeerId;
  final int cost;
  final String hostname;
  final String version;

  /// 端到端路径时延（微秒）。中继对端常拿不到 conn stats，这是可用的兜底。
  final int pathLatencyUs;
  final List<String> proxyCidrs;

  /// 直连 P2P：下一跳就是自己；中继则要经过别的节点。
  bool get isRelay => nextHopPeerId != 0 && nextHopPeerId != peerId;

  factory PeerRoute.fromJson(Map<String, dynamic> j) => PeerRoute(
        peerId: _int(j['peer_id']),
        ipv4Addr: _ipv4Of(j['ipv4_addr']),
        nextHopPeerId: _int(j['next_hop_peer_id']),
        cost: _int(j['cost']),
        hostname: _str(j['hostname']),
        version: _str(j['version']),
        pathLatencyUs: _int(j['path_latency']),
        proxyCidrs: ((j['proxy_cidrs'] as List?) ?? const [])
            .map((e) => e.toString())
            .toList(),
      );
}

/// 对端 + 其路由，界面列表的一行。
class PeerRoutePair {
  const PeerRoutePair({required this.route, this.peer});

  final PeerRoute route;
  final PeerInfo? peer;

  String get displayName {
    if (route.hostname.isNotEmpty) return route.hostname;
    if (route.ipv4Addr != null && route.ipv4Addr!.isNotEmpty) {
      return route.ipv4Addr!;
    }
    return 'peer ${route.peerId}';
  }

  /// 展示用延迟（毫秒）：优先取主连接的 stats，退化到路由的路径延迟。
  int? get latencyMs {
    final us = peer?.primaryConn?.stats?.latencyUs ?? 0;
    if (us > 0) return (us / 1000).round();
    if (route.pathLatencyUs > 0) return (route.pathLatencyUs / 1000).round();
    return null;
  }

  double get lossRate => peer?.primaryConn?.lossRate ?? 0;

  String get tunnelProto => peer?.primaryConn?.tunnelProto ?? '';
  String get localAddr => peer?.primaryConn?.localAddrUrl ?? '';
  String get remoteAddr => peer?.primaryConn?.remoteAddrUrl ?? '';

  /// 上游版本串，详情里显示。
  String get version => route.version;

  /// 可用流量统计；拿不到 conn stats 时返回 null，
  /// 这样界面能区分"0"和"没有数据"。
  PeerConnStats? get stats => peer?.primaryConn?.stats;

  factory PeerRoutePair.fromJson(Map<String, dynamic> j) {
    final routeJson = j['route'];
    final peerJson = j['peer'];
    return PeerRoutePair(
      route: routeJson is Map
          ? PeerRoute.fromJson(routeJson.cast<String, dynamic>())
          : const PeerRoute(),
      peer: peerJson is Map
          ? PeerInfo.fromJson(peerJson.cast<String, dynamic>())
          : null,
    );
  }
}

/// 上游把 IPv4 编成 `{address:{addr:<u32 整数>}, network_length:<n>}`。
///
/// `addr` 是**整数**不是字符串：以前按 String 读，永远拿到 null，
/// 界面上对端的 IP 一律显示为空——这是实测出来的结构差异。
String? _ipv4Of(Object? raw) {
  if (raw is! Map) return null;
  final inner = raw['address'];
  final addr = inner is Map ? inner['addr'] : null;
  final n = _int(addr);
  if (n == 0) return null;
  final ip = '${(n >> 24) & 0xFF}.${(n >> 16) & 0xFF}.${(n >> 8) & 0xFF}.${n & 0xFF}';
  final len = _int(raw['network_length']);
  return len > 0 ? '$ip/$len' : ip;
}

/// 安全取字符串。
///
/// **不要用 `as String?`**：上游同名键在不同版本里可能是对象或数字，
/// 一次类型不符会抛出 `_Map is not a subtype of String?`，
/// 而异常发生在每次轮询里，整个对端列表永远是空的（实测踩到过）。
String _str(Object? v) => v is String ? v : '';

/// 取 a[b][c]，任一层不是 Map 就返回 null。
Object? _nested(Object? a, String b, String c) {
  final m1 = a is Map ? a[b] : null;
  return m1 is Map ? m1[c] : null;
}

double _double(Object? v) {
  if (v is num) return v.toDouble();
  if (v is String) return double.tryParse(v) ?? 0;
  return 0;
}

int _int(Object? v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? 0;
  return 0;
}

/// 延迟分档，供界面配色。与 Kotlin 版 `StatusColors` 的阈值一致。
enum LatencyTier { fast, medium, slow, unknown }

LatencyTier latencyTierOf(int? ms) {
  if (ms == null || ms <= 0) return LatencyTier.unknown;
  if (ms < 50) return LatencyTier.fast;
  if (ms < 150) return LatencyTier.medium;
  return LatencyTier.slow;
}
