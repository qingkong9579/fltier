/// EasyTier 网络配置模型，对齐 Kotlin 版 `NetworkConfig.kt` 的字段集合。
///
/// 这里的枚举值与上游 protobuf 的**枚举名**一致（不是序号），因为 TOML 里
/// `data_compress_algo = "Lzo"` 走的是名字匹配；写数字会被核心拒绝。
library;

import 'acl.dart';

enum CompressionAlgo {
  none('None'),
  zstd('Zstd'),
  lzo('Lzo');

  const CompressionAlgo(this.value);
  final String value;

  static CompressionAlgo fromValue(String v) =>
      values.firstWhere((e) => e.value == v, orElse: () => none);
}

enum EncryptionAlgorithm {
  aesGcm('aes-gcm'),
  aes256Gcm('aes-256-gcm'),
  chacha20('chacha20'),
  xor('xor');

  const EncryptionAlgorithm(this.value);
  final String value;

  static EncryptionAlgorithm fromValue(String v) =>
      values.firstWhere((e) => e.value == v, orElse: () => aesGcm);
}

/// `[dns.zone[].records[]]` 支持的 RR 类型（上游 `DnsRecordType`）。
enum DnsRecordType {
  a('A'),
  aaaa('AAAA'),
  cname('CNAME'),
  ns('NS'),
  soa('SOA'),
  ptr('PTR'),
  hinfo('HINFO'),
  mx('MX'),
  txt('TXT'),
  srv('SRV'),
  naptr('NAPTR'),
  cert('CERT'),
  sshfp('SSHFP'),
  tlsa('TLSA'),
  csync('CSYNC'),
  svcb('SVCB'),
  https('HTTPS'),
  openpgpkey('OPENPGPKEY'),
  caa('CAA'),
  aname('ANAME');

  const DnsRecordType(this.value);
  final String value;

  static DnsRecordType fromValue(String v) => values.firstWhere(
        (e) => e.value.toUpperCase() == v.toUpperCase(),
        orElse: () => a,
      );
}

class DnsRecord {
  const DnsRecord({
    this.name = '',
    this.type = DnsRecordType.a,
    this.ttl,
    this.value = '',
  });

  final String name;
  final DnsRecordType type;
  final int? ttl;

  /// RDATA 的 presentation 格式，不含 owner/TTL/class/type 前缀。
  /// MX 写 `10 mail`，SRV 写 `10 5 5060 sip`，TXT 需自带引号（渲染层会补）。
  final String value;

  DnsRecord copyWith({String? name, DnsRecordType? type, int? ttl, String? value}) =>
      DnsRecord(
        name: name ?? this.name,
        type: type ?? this.type,
        ttl: ttl ?? this.ttl,
        value: value ?? this.value,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'type': type.value,
        'ttl': ttl,
        'value': value,
      };

  factory DnsRecord.fromJson(Map<String, dynamic> j) => DnsRecord(
        name: j['name'] as String? ?? '',
        type: DnsRecordType.fromValue(j['type'] as String? ?? 'A'),
        ttl: j['ttl'] as int?,
        value: j['value'] as String? ?? '',
      );
}

class DnsZone {
  const DnsZone({this.origin = '', this.ttl, this.records = const []});

  final String origin;
  final int? ttl;
  final List<DnsRecord> records;

  DnsZone copyWith({String? origin, int? ttl, List<DnsRecord>? records}) => DnsZone(
        origin: origin ?? this.origin,
        ttl: ttl ?? this.ttl,
        records: records ?? this.records,
      );

  Map<String, dynamic> toJson() => {
        'origin': origin,
        'ttl': ttl,
        'records': records.map((r) => r.toJson()).toList(),
      };

  factory DnsZone.fromJson(Map<String, dynamic> j) => DnsZone(
        origin: j['origin'] as String? ?? '',
        ttl: j['ttl'] as int?,
        records: ((j['records'] as List?) ?? const [])
            .map((e) => DnsRecord.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class NetworkConfig {
  const NetworkConfig({
    required this.instanceId,
    this.instanceName = '',
    this.networkName = 'easytier',
    this.networkSecret = '',
    this.hostname,
    this.devName = '',
    this.dhcp = true,
    this.virtualIpv4 = '10.144.144.1/24',
    this.peerUrls = const [],
    this.listenerUrls = defaultListenerUrls,
    this.mappedListeners = const [],
    this.proxyCidrs = const [],
    this.exitNodes = const [],
    this.enableManualRoutes = false,
    this.routes = const [],
    this.socks5Port,
    this.mtu,
    this.instanceRecvBpsLimit,
    this.latencyFirst = false,
    this.multiThread = true,
    this.bindDevice = true,
    this.disableIpv6 = false,
    this.disableP2p = false,
    this.p2pOnly = false,
    this.lazyP2p = false,
    this.needP2p = false,
    this.enableExitNode = false,
    this.relayAllPeerRpc = false,
    this.enableKcpProxy = false,
    this.disableKcpInput = false,
    this.enableQuicProxy = false,
    this.disableQuicInput = false,
    this.disableEncryption = false,
    this.disableTcpHolePunching = false,
    this.disableUdpHolePunching = false,
    this.disableSymHolePunching = false,
    this.disableUpnp = false,
    this.enableUdpBroadcastRelay = false,
    this.enableRelayNetworkWhitelist = false,
    this.relayNetworkWhitelist = '*',
    this.enableMagicDns = false,
    this.enablePrivateMode = false,
    this.enableVpnPortal = false,
    this.vpnPortalListenPort = 22022,
    this.vpnPortalClients = const [],
    this.portForwards = const [],
    this.aclChains = const [],
    this.encryptionAlgorithm = EncryptionAlgorithm.aesGcm,
    this.dataCompressAlgo = CompressionAlgo.none,
    // 上游 2.7.1 新增
    this.enableUdpFec = false,
    this.enableUdpFecKcp = false,
    this.enableUdpFecQuic = false,
    this.dnsDomain = '',
    this.dnsZones = const [],
  });

  final String instanceId;
  final String instanceName;
  final String networkName;
  final String networkSecret;
  final String? hostname;
  final String devName;
  final bool dhcp;
  final String virtualIpv4;
  final List<String> peerUrls;
  /// 新配置默认监听的全部协议。
  ///
  /// 覆盖 EasyTier 支持的传输方式，让任意对端都能用最合适的协议连进来；
  /// 端口沿用上游惯例：11010 给 tcp/udp，11011 给 wg/ws，11012 给 wss/quic，
  /// 11013 给 faketcp。端口不重复，避免同端口绑定两次。
  static const defaultListenerUrls = <String>[
    'tcp://0.0.0.0:11010',
    'udp://0.0.0.0:11010',
    'wg://0.0.0.0:11011',
    'ws://0.0.0.0:11011/',
    'wss://0.0.0.0:11012/',
    'quic://0.0.0.0:11012',
    'faketcp://0.0.0.0:11013',
  ];

  final List<String> listenerUrls;
  final List<String> mappedListeners;
  final List<String> proxyCidrs;
  final List<String> exitNodes;
  final bool enableManualRoutes;
  final List<String> routes;
  final int? socks5Port;
  final int? mtu;
  final int? instanceRecvBpsLimit;

  final bool latencyFirst;
  final bool multiThread;
  final bool bindDevice;
  final bool disableIpv6;
  final bool disableP2p;
  final bool p2pOnly;
  final bool lazyP2p;
  final bool needP2p;
  final bool enableExitNode;
  final bool relayAllPeerRpc;
  final bool enableKcpProxy;
  final bool disableKcpInput;
  final bool enableQuicProxy;
  final bool disableQuicInput;
  final bool disableEncryption;
  final bool disableTcpHolePunching;
  final bool disableUdpHolePunching;
  final bool disableSymHolePunching;
  final bool disableUpnp;
  final bool enableUdpBroadcastRelay;
  final bool enableRelayNetworkWhitelist;
  final String relayNetworkWhitelist;
  final bool enableMagicDns;
  final bool enablePrivateMode;
  final bool enableVpnPortal;
  final int vpnPortalListenPort;
  final List<VpnPortalClient> vpnPortalClients;

  /// `[[port_forward]]` 列表。
  final List<PortForward> portForwards;

  /// ACL 链列表；为空表示不写 `[acl]` 段（不启用访问控制）。
  final List<AclChain> aclChains;
  final EncryptionAlgorithm encryptionAlgorithm;
  final CompressionAlgo dataCompressAlgo;

  /// `[flags] enable_udp_fec`：UDP 滑动窗口前向纠错（上游 #2684）。
  /// 实验性；官方文档记录了低丢包下吞吐回退，弱网才有收益。
  final bool enableUdpFec;

  /// 子项单独开启无效，必须同时开 [enableUdpFec]。
  final bool enableUdpFecKcp;
  final bool enableUdpFecQuic;

  /// `[dns] domain`，留空走核心默认的 `et.net.`。
  final String dnsDomain;

  /// `[[dns.zone]]`，写错会让整份 TOML 解析失败。
  final List<DnsZone> dnsZones;

  String get displayName => instanceName.isNotEmpty ? instanceName : networkName;

  NetworkConfig copyWith({
    String? instanceName,
    String? networkName,
    String? networkSecret,
    String? hostname,
    String? devName,
    bool? dhcp,
    String? virtualIpv4,
    List<String>? peerUrls,
    List<String>? listenerUrls,
    List<String>? mappedListeners,
    List<String>? proxyCidrs,
    List<String>? exitNodes,
    bool? enableManualRoutes,
    List<String>? routes,
    int? socks5Port,
    int? mtu,
    int? instanceRecvBpsLimit,
    bool? latencyFirst,
    bool? multiThread,
    bool? bindDevice,
    bool? disableIpv6,
    bool? disableP2p,
    bool? p2pOnly,
    bool? lazyP2p,
    bool? needP2p,
    bool? enableExitNode,
    bool? relayAllPeerRpc,
    bool? enableKcpProxy,
    bool? disableKcpInput,
    bool? enableQuicProxy,
    bool? disableQuicInput,
    bool? disableEncryption,
    bool? disableTcpHolePunching,
    bool? disableUdpHolePunching,
    bool? disableSymHolePunching,
    bool? disableUpnp,
    bool? enableUdpBroadcastRelay,
    bool? enableRelayNetworkWhitelist,
    String? relayNetworkWhitelist,
    bool? enableMagicDns,
    bool? enablePrivateMode,
    bool? enableVpnPortal,
    int? vpnPortalListenPort,
    List<VpnPortalClient>? vpnPortalClients,
    List<PortForward>? portForwards,
    List<AclChain>? aclChains,
    EncryptionAlgorithm? encryptionAlgorithm,
    CompressionAlgo? dataCompressAlgo,
    bool? enableUdpFec,
    bool? enableUdpFecKcp,
    bool? enableUdpFecQuic,
    String? dnsDomain,
    List<DnsZone>? dnsZones,
  }) =>
      NetworkConfig(
        instanceId: instanceId,
        instanceName: instanceName ?? this.instanceName,
        networkName: networkName ?? this.networkName,
        networkSecret: networkSecret ?? this.networkSecret,
        hostname: hostname ?? this.hostname,
        devName: devName ?? this.devName,
        dhcp: dhcp ?? this.dhcp,
        virtualIpv4: virtualIpv4 ?? this.virtualIpv4,
        peerUrls: peerUrls ?? this.peerUrls,
        listenerUrls: listenerUrls ?? this.listenerUrls,
        mappedListeners: mappedListeners ?? this.mappedListeners,
        proxyCidrs: proxyCidrs ?? this.proxyCidrs,
        exitNodes: exitNodes ?? this.exitNodes,
        enableManualRoutes: enableManualRoutes ?? this.enableManualRoutes,
        routes: routes ?? this.routes,
        socks5Port: socks5Port ?? this.socks5Port,
        mtu: mtu ?? this.mtu,
        instanceRecvBpsLimit: instanceRecvBpsLimit ?? this.instanceRecvBpsLimit,
        latencyFirst: latencyFirst ?? this.latencyFirst,
        multiThread: multiThread ?? this.multiThread,
        bindDevice: bindDevice ?? this.bindDevice,
        disableIpv6: disableIpv6 ?? this.disableIpv6,
        disableP2p: disableP2p ?? this.disableP2p,
        p2pOnly: p2pOnly ?? this.p2pOnly,
        lazyP2p: lazyP2p ?? this.lazyP2p,
        needP2p: needP2p ?? this.needP2p,
        enableExitNode: enableExitNode ?? this.enableExitNode,
        relayAllPeerRpc: relayAllPeerRpc ?? this.relayAllPeerRpc,
        enableKcpProxy: enableKcpProxy ?? this.enableKcpProxy,
        disableKcpInput: disableKcpInput ?? this.disableKcpInput,
        enableQuicProxy: enableQuicProxy ?? this.enableQuicProxy,
        disableQuicInput: disableQuicInput ?? this.disableQuicInput,
        disableEncryption: disableEncryption ?? this.disableEncryption,
        disableTcpHolePunching: disableTcpHolePunching ?? this.disableTcpHolePunching,
        disableUdpHolePunching: disableUdpHolePunching ?? this.disableUdpHolePunching,
        disableSymHolePunching: disableSymHolePunching ?? this.disableSymHolePunching,
        disableUpnp: disableUpnp ?? this.disableUpnp,
        enableUdpBroadcastRelay: enableUdpBroadcastRelay ?? this.enableUdpBroadcastRelay,
        enableRelayNetworkWhitelist:
            enableRelayNetworkWhitelist ?? this.enableRelayNetworkWhitelist,
        relayNetworkWhitelist: relayNetworkWhitelist ?? this.relayNetworkWhitelist,
        enableMagicDns: enableMagicDns ?? this.enableMagicDns,
        enablePrivateMode: enablePrivateMode ?? this.enablePrivateMode,
        enableVpnPortal: enableVpnPortal ?? this.enableVpnPortal,
        vpnPortalListenPort: vpnPortalListenPort ?? this.vpnPortalListenPort,
        vpnPortalClients: vpnPortalClients ?? this.vpnPortalClients,
        portForwards: portForwards ?? this.portForwards,
        aclChains: aclChains ?? this.aclChains,
        encryptionAlgorithm: encryptionAlgorithm ?? this.encryptionAlgorithm,
        dataCompressAlgo: dataCompressAlgo ?? this.dataCompressAlgo,
        enableUdpFec: enableUdpFec ?? this.enableUdpFec,
        enableUdpFecKcp: enableUdpFecKcp ?? this.enableUdpFecKcp,
        enableUdpFecQuic: enableUdpFecQuic ?? this.enableUdpFecQuic,
        dnsDomain: dnsDomain ?? this.dnsDomain,
        dnsZones: dnsZones ?? this.dnsZones,
      );

  Map<String, dynamic> toJson() => {
        'instanceId': instanceId,
        'instanceName': instanceName,
        'networkName': networkName,
        'networkSecret': networkSecret,
        'hostname': hostname,
        'devName': devName,
        'dhcp': dhcp,
        'virtualIpv4': virtualIpv4,
        'peerUrls': peerUrls,
        'listenerUrls': listenerUrls,
        'mappedListeners': mappedListeners,
        'proxyCidrs': proxyCidrs,
        'exitNodes': exitNodes,
        'enableManualRoutes': enableManualRoutes,
        'routes': routes,
        'socks5Port': socks5Port,
        'mtu': mtu,
        'instanceRecvBpsLimit': instanceRecvBpsLimit,
        'latencyFirst': latencyFirst,
        'multiThread': multiThread,
        'bindDevice': bindDevice,
        'disableIpv6': disableIpv6,
        'disableP2p': disableP2p,
        'p2pOnly': p2pOnly,
        'lazyP2p': lazyP2p,
        'needP2p': needP2p,
        'enableExitNode': enableExitNode,
        'relayAllPeerRpc': relayAllPeerRpc,
        'enableKcpProxy': enableKcpProxy,
        'disableKcpInput': disableKcpInput,
        'enableQuicProxy': enableQuicProxy,
        'disableQuicInput': disableQuicInput,
        'disableEncryption': disableEncryption,
        'disableTcpHolePunching': disableTcpHolePunching,
        'disableUdpHolePunching': disableUdpHolePunching,
        'disableSymHolePunching': disableSymHolePunching,
        'disableUpnp': disableUpnp,
        'enableUdpBroadcastRelay': enableUdpBroadcastRelay,
        'enableRelayNetworkWhitelist': enableRelayNetworkWhitelist,
        'relayNetworkWhitelist': relayNetworkWhitelist,
        'enableMagicDns': enableMagicDns,
        'enablePrivateMode': enablePrivateMode,
        'enableVpnPortal': enableVpnPortal,
        'vpnPortalListenPort': vpnPortalListenPort,
        'vpnPortalClients': vpnPortalClients.map((c) => c.toJson()).toList(),
        'portForwards': portForwards.map((p) => p.toJson()).toList(),
        'aclChains': aclChains.map((c) => c.toJson()).toList(),
        'encryptionAlgorithm': encryptionAlgorithm.value,
        'dataCompressAlgo': dataCompressAlgo.value,
        'enableUdpFec': enableUdpFec,
        'enableUdpFecKcp': enableUdpFecKcp,
        'enableUdpFecQuic': enableUdpFecQuic,
        'dnsDomain': dnsDomain,
        'dnsZones': dnsZones.map((z) => z.toJson()).toList(),
      };

  factory NetworkConfig.fromJson(Map<String, dynamic> j) => NetworkConfig(
        instanceId: j['instanceId'] as String? ?? '',
        instanceName: j['instanceName'] as String? ?? '',
        networkName: j['networkName'] as String? ?? 'easytier',
        networkSecret: j['networkSecret'] as String? ?? '',
        hostname: j['hostname'] as String?,
        devName: j['devName'] as String? ?? '',
        dhcp: j['dhcp'] as bool? ?? true,
        virtualIpv4: j['virtualIpv4'] as String? ?? '10.144.144.1/24',
        peerUrls: _strList(j['peerUrls']),
        listenerUrls: _strList(j['listenerUrls']),
        mappedListeners: _strList(j['mappedListeners']),
        proxyCidrs: _strList(j['proxyCidrs']),
        exitNodes: _strList(j['exitNodes']),
        enableManualRoutes: j['enableManualRoutes'] as bool? ?? false,
        routes: _strList(j['routes']),
        socks5Port: j['socks5Port'] as int?,
        mtu: j['mtu'] as int?,
        instanceRecvBpsLimit: j['instanceRecvBpsLimit'] as int?,
        latencyFirst: j['latencyFirst'] as bool? ?? false,
        multiThread: j['multiThread'] as bool? ?? true,
        bindDevice: j['bindDevice'] as bool? ?? true,
        disableIpv6: j['disableIpv6'] as bool? ?? false,
        disableP2p: j['disableP2p'] as bool? ?? false,
        p2pOnly: j['p2pOnly'] as bool? ?? false,
        lazyP2p: j['lazyP2p'] as bool? ?? false,
        needP2p: j['needP2p'] as bool? ?? false,
        enableExitNode: j['enableExitNode'] as bool? ?? false,
        relayAllPeerRpc: j['relayAllPeerRpc'] as bool? ?? false,
        enableKcpProxy: j['enableKcpProxy'] as bool? ?? false,
        disableKcpInput: j['disableKcpInput'] as bool? ?? false,
        enableQuicProxy: j['enableQuicProxy'] as bool? ?? false,
        disableQuicInput: j['disableQuicInput'] as bool? ?? false,
        disableEncryption: j['disableEncryption'] as bool? ?? false,
        disableTcpHolePunching: j['disableTcpHolePunching'] as bool? ?? false,
        disableUdpHolePunching: j['disableUdpHolePunching'] as bool? ?? false,
        disableSymHolePunching: j['disableSymHolePunching'] as bool? ?? false,
        disableUpnp: j['disableUpnp'] as bool? ?? false,
        enableUdpBroadcastRelay: j['enableUdpBroadcastRelay'] as bool? ?? false,
        enableRelayNetworkWhitelist: j['enableRelayNetworkWhitelist'] as bool? ?? false,
        relayNetworkWhitelist: j['relayNetworkWhitelist'] as String? ?? '*',
        enableMagicDns: j['enableMagicDns'] as bool? ?? false,
        enablePrivateMode: j['enablePrivateMode'] as bool? ?? false,
        enableVpnPortal: j['enableVpnPortal'] as bool? ?? false,
        vpnPortalListenPort: j['vpnPortalListenPort'] as int? ?? 22022,
        vpnPortalClients: ((j['vpnPortalClients'] as List?) ?? const [])
            .map((e) => VpnPortalClient.fromJson(e as Map<String, dynamic>))
            .toList(),
        portForwards: ((j['portForwards'] as List?) ?? const [])
            .map((e) => PortForward.fromJson(e as Map<String, dynamic>))
            .toList(),
        aclChains: ((j['aclChains'] as List?) ?? const [])
            .map((e) => AclChain.fromJson(e as Map<String, dynamic>))
            .toList(),
        encryptionAlgorithm:
            EncryptionAlgorithm.fromValue(j['encryptionAlgorithm'] as String? ?? 'aes-gcm'),
        dataCompressAlgo: CompressionAlgo.fromValue(j['dataCompressAlgo'] as String? ?? 'None'),
        enableUdpFec: j['enableUdpFec'] as bool? ?? false,
        enableUdpFecKcp: j['enableUdpFecKcp'] as bool? ?? false,
        enableUdpFecQuic: j['enableUdpFecQuic'] as bool? ?? false,
        dnsDomain: j['dnsDomain'] as String? ?? '',
        dnsZones: ((j['dnsZones'] as List?) ?? const [])
            .map((e) => DnsZone.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

/// 端口转发条目，对应 `[[port_forward]]`。
///
/// 上游字段是 `bind_addr` / `dst_addr`（各含 ip:port），不是分开的 ip/port。
class PortForward {
  const PortForward({
    this.bindIp = '',
    this.bindPort = 65535,
    this.dstIp = '',
    this.dstPort = 65535,
    this.proto = 'tcp',
  });

  final String bindIp;
  final int bindPort;
  final String dstIp;
  final int dstPort;

  /// tcp / udp
  final String proto;

  PortForward copyWith({
    String? bindIp,
    int? bindPort,
    String? dstIp,
    int? dstPort,
    String? proto,
  }) =>
      PortForward(
        bindIp: bindIp ?? this.bindIp,
        bindPort: bindPort ?? this.bindPort,
        dstIp: dstIp ?? this.dstIp,
        dstPort: dstPort ?? this.dstPort,
        proto: proto ?? this.proto,
      );

  Map<String, dynamic> toJson() => {
        'bindIp': bindIp,
        'bindPort': bindPort,
        'dstIp': dstIp,
        'dstPort': dstPort,
        'proto': proto,
      };

  factory PortForward.fromJson(Map<String, dynamic> j) => PortForward(
        bindIp: j['bindIp'] as String? ?? '',
        bindPort: j['bindPort'] as int? ?? 65535,
        dstIp: j['dstIp'] as String? ?? '',
        dstPort: j['dstPort'] as int? ?? 65535,
        proto: j['proto'] as String? ?? 'tcp',
      );
}

class VpnPortalClient {
  const VpnPortalClient({this.name = '', this.virtualIp = ''});

  final String name;

  /// 必须自带前缀长，例如 `10.14.14.2/24`（上游类型是 Ipv4Inet）。
  final String virtualIp;

  VpnPortalClient copyWith({String? name, String? virtualIp}) =>
      VpnPortalClient(
        name: name ?? this.name,
        virtualIp: virtualIp ?? this.virtualIp,
      );

  Map<String, dynamic> toJson() => {'name': name, 'virtualIp': virtualIp};

  factory VpnPortalClient.fromJson(Map<String, dynamic> j) => VpnPortalClient(
        name: j['name'] as String? ?? '',
        virtualIp: j['virtualIp'] as String? ?? '',
      );
}

List<String> _strList(Object? v) =>
    ((v as List?) ?? const []).map((e) => e.toString()).toList();
