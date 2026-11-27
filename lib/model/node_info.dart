/// 本机节点信息，来自 `collectNetworkInfos` 的 `my_node_info`。
///
/// 这些字段全部是核心已经在返回的，之前只解析了对端列表，把本机身份丢掉了——
/// 而「我的虚拟 IP 是多少」「我能不能被直连」恰恰是用户最常问的。
library;

/// NAT 类型，决定打洞成功率。
class StunInfo {
  const StunInfo({this.udpNatType = '', this.tcpNatType = ''});

  final String udpNatType;
  final String tcpNatType;

  bool get isEmpty => udpNatType.isEmpty && tcpNatType.isEmpty;

  /// 是否容易直连。FullCone / Restricted 打洞成功率高，
  /// Symmetric（对称型）几乎只能靠中继。
  bool get isEasyToConnect {
    const easy = {'FullCone', 'Restricted', 'PortRestricted'};
    return easy.contains(udpNatType) || easy.contains(tcpNatType);
  }

  factory StunInfo.fromJson(Map<String, dynamic> j) => StunInfo(
        udpNatType: j['udp_nat_type'] as String? ?? '',
        tcpNatType: j['tcp_nat_type'] as String? ?? '',
      );

  static const empty = StunInfo();
}

class NodeInfo {
  const NodeInfo({
    this.hostname = '',
    this.version = '',
    this.peerId = 0,
    this.virtualIpv4 = '',
    this.virtualIpv6 = '',
    this.publicIpv4 = '',
    this.listeners = const [],
    this.stunInfo = StunInfo.empty,
  });

  final String hostname;
  final String version;
  final int peerId;

  /// 带前缀长，例如 `10.126.126.4/24`
  final String virtualIpv4;
  final String virtualIpv6;

  /// 核心探测到的公网地址；没有时为空。
  final String publicIpv4;

  final List<String> listeners;
  final StunInfo stunInfo;

  String get displayHostname => hostname.isEmpty ? 'localhost' : hostname;

  factory NodeInfo.fromJson(Map<String, dynamic> j) {
    final stun = j['stun_info'];

    // virtual_ipv4 是 {address: {addr: <u32>}, network_length: n}
    final v4 = j['virtual_ipv4'];
    final ips = j['ips'];
    final publicV4 =
        ips is Map ? (ips['public_ipv4'] is Map ? ips['public_ipv4'] : null) : null;

    return NodeInfo(
      hostname: j['hostname'] as String? ?? '',
      version: j['version'] as String? ?? '',
      peerId: _int(j['peer_id']),
      virtualIpv4: _ipv4Of(v4),
      virtualIpv6: _ipv6Of(j['virtual_ipv6']),
      publicIpv4: _ipv4Of(publicV4),
      listeners: [
        for (final l in (j['listeners'] as List?) ?? const [])
          if (l is Map && l['url'] is String) l['url'] as String,
      ],
      stunInfo: stun is Map
          ? StunInfo.fromJson(stun.cast<String, dynamic>())
          : StunInfo.empty,
    );
  }

  static const empty = NodeInfo();
}

String _ipv4Of(Object? raw) {
  if (raw is! Map) return '';
  final inner = raw['address'];
  final addr = inner is Map ? inner['addr'] : null;
  final n = _int(addr);
  if (n == 0) return '';
  final ip =
      '${(n >> 24) & 0xFF}.${(n >> 16) & 0xFF}.${(n >> 8) & 0xFF}.${n & 0xFF}';
  final len = _int(raw['network_length']);
  return len > 0 ? '$ip/$len' : ip;
}

/// IPv6 在 pbjson 里被拆成四个 u32 段。
String _ipv6Of(Object? raw) {
  if (raw is! Map) return '';
  final parts = [1, 2, 3, 4].map((i) => _int(raw['part$i'])).toList();
  if (parts.every((p) => p == 0)) return '';
  // 每段 u32 拆成两段 16 位，再按十六进制拼
  final groups = <String>[];
  for (final p in parts) {
    groups.add(((p >> 16) & 0xFFFF).toRadixString(16));
    groups.add((p & 0xFFFF).toRadixString(16));
  }
  return groups.join(':');
}

int _int(Object? v) {
  if (v is int) return v;
  if (v is num) return v.toInt();
  if (v is String) return int.tryParse(v) ?? 0;
  return 0;
}
