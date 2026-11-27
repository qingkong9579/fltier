import '../model/acl.dart';
import '../model/network_config.dart';

/// 把 [NetworkConfig] 渲染成 EasyTier 核心接受的 TOML。
///
/// 这里的每一处判断都对应一次真实踩坑，改动前请先看测试
/// `test/toml_generator_test.dart`：
///
/// 1. 只写 `[flags]` 里**与默认值不同**的项——`no_tun` 在 Android 上恒为 true
///    （TUN 由 VpnService 建好交给核心），且 TOML 不允许同表重复键。
/// 2. `[dns]` 表头只能出现一次。写进 zone 循环里会在多 zone 时生成重复表头，
///    TOML 直接拒绝解析。
/// 3. TXT 记录的 RDATA 本身需要一层引号，再进 TOML 字符串要转义，
///    最终是 `value = "\"文本\""`。
/// 4. FEC 子项（kcp/quic）只在主开关打开时写，单独写不生效。
String generateToml(NetworkConfig c) {
  final b = StringBuffer();
  final instName = c.instanceName.isNotEmpty ? c.instanceName : c.networkName;

  b.writeln('instance_name = "${_esc(instName)}"');
  if (c.instanceId.isNotEmpty) {
    b.writeln('instance_id = "${_esc(c.instanceId)}"');
  }
  final hostname = c.hostname;
  if (hostname != null && hostname.isNotEmpty) {
    b.writeln('hostname = "${_esc(hostname)}"');
  }

  if (c.dhcp) {
    b.writeln('dhcp = true');
  } else {
    b.writeln('ipv4 = "${_esc(c.virtualIpv4.isEmpty ? '10.144.144.1/24' : c.virtualIpv4)}"');
  }

  final listeners = c.listenerUrls.where((e) => e.trim().isNotEmpty).toList();
  b.writeln('listeners = [');
  for (final l in listeners) {
    b.writeln('    "${_esc(l)}",');
  }
  b.writeln(']');

  final mapped = c.mappedListeners.where((e) => e.trim().isNotEmpty).toList();
  if (mapped.isNotEmpty) {
    b.writeln('mapped_listeners = [');
    for (final m in mapped) {
      b.writeln('    "${_esc(m)}",');
    }
    b.writeln(']');
  }

  final exits = c.exitNodes.where((e) => e.trim().isNotEmpty).toList();
  if (exits.isNotEmpty) {
    b.writeln('exit_nodes = [');
    for (final e in exits) {
      b.writeln('    "${_esc(e)}",');
    }
    b.writeln(']');
  }

  // 上游没有 enable_manual_routes 这个 TOML 键，它只是管理 API 的门控，
  // 所以开关只作 UI 门控，不写出。
  if (c.enableManualRoutes) {
    final routes = c.routes.where((e) => e.trim().isNotEmpty).toList();
    if (routes.isNotEmpty) {
      b.writeln('routes = [');
      for (final r in routes) {
        b.writeln('    "${_esc(r)}",');
      }
      b.writeln(']');
    }
  }

  final socks5 = c.socks5Port;
  if (socks5 != null && socks5 > 0) {
    b.writeln('socks5_proxy = "socks5://0.0.0.0:$socks5"');
  }

  b.writeln();
  b.writeln('[network_identity]');
  b.writeln('network_name = "${_esc(c.networkName)}"');
  if (c.networkSecret.isNotEmpty) {
    b.writeln('network_secret = "${_esc(c.networkSecret)}"');
  }

  for (final p in c.peerUrls.where((e) => e.trim().isNotEmpty)) {
    b.writeln();
    b.writeln('[[peer]]');
    b.writeln('uri = "${_esc(p.trim())}"');
  }

  // ---- [flags] ----
  final flags = <String>[];
  // Android 的 TUN 由 VpnService 建立后经 setTunFd 交给核心，恒为 true。
  flags.add('no_tun = true');
  if (!c.bindDevice) flags.add('bind_device = false');
  if (c.devName.isNotEmpty) flags.add('dev_name = "${_esc(c.devName)}"');
  if (c.mtu != null) flags.add('mtu = ${c.mtu}');
  if (c.latencyFirst) flags.add('latency_first = true');
  if (c.disableIpv6) flags.add('enable_ipv6 = false');
  if (c.disableP2p) flags.add('disable_p2p = true');
  if (c.p2pOnly) flags.add('p2p_only = true');
  if (c.lazyP2p) flags.add('lazy_p2p = true');
  if (c.needP2p) flags.add('need_p2p = true');
  if (c.enableExitNode) flags.add('enable_exit_node = true');
  if (!c.multiThread) flags.add('multi_thread = false');
  if (c.enableKcpProxy) flags.add('enable_kcp_proxy = true');
  if (c.disableKcpInput) flags.add('disable_kcp_input = true');
  if (c.enableQuicProxy) flags.add('enable_quic_proxy = true');
  if (c.disableQuicInput) flags.add('disable_quic_input = true');
  if (c.disableEncryption) flags.add('enable_encryption = false');
  if (c.disableTcpHolePunching) flags.add('disable_tcp_hole_punching = true');
  if (c.disableUdpHolePunching) flags.add('disable_udp_hole_punching = true');
  if (c.disableSymHolePunching) flags.add('disable_sym_hole_punching = true');
  if (c.disableUpnp) flags.add('disable_upnp = true');
  if (c.relayAllPeerRpc) flags.add('relay_all_peer_rpc = true');
  if (c.enableUdpBroadcastRelay) flags.add('enable_udp_broadcast_relay = true');
  if (c.enableRelayNetworkWhitelist) {
    flags.add('relay_network_whitelist = "${_esc(c.relayNetworkWhitelist)}"');
  }
  if (c.instanceRecvBpsLimit != null) {
    // 上游把 u64 序列化成带引号的字符串
    flags.add('instance_recv_bps_limit = "${c.instanceRecvBpsLimit}"');
  }
  if (c.encryptionAlgorithm != EncryptionAlgorithm.aesGcm) {
    flags.add('encryption_algorithm = "${c.encryptionAlgorithm.value}"');
  }
  if (c.dataCompressAlgo != CompressionAlgo.none) {
    flags.add('data_compress_algo = "${c.dataCompressAlgo.value}"');
  }
  // Magic DNS 在上游 flags 里叫 accept_dns
  if (c.enableMagicDns) flags.add('accept_dns = true');
  if (c.enablePrivateMode) flags.add('private_mode = true');
  // FEC：子项只在主开关打开时写，否则生成一份"看起来开了实际没生效"的配置
  if (c.enableUdpFec) {
    flags.add('enable_udp_fec = true');
    if (c.enableUdpFecKcp) flags.add('enable_udp_fec_kcp = true');
    if (c.enableUdpFecQuic) flags.add('enable_udp_fec_quic = true');
  }

  b.writeln();
  b.writeln('[flags]');
  for (final f in flags) {
    b.writeln(f);
  }

  _writeDns(b, c);

  if (c.enableVpnPortal) {
    b.writeln();
    b.writeln('[vpn_portal_config]');
    b.writeln('wireguard_listen = "0.0.0.0:${c.vpnPortalListenPort}"');
    for (final client in c.vpnPortalClients) {
      if (client.name.isEmpty || client.virtualIp.isEmpty) continue;
      b.writeln();
      b.writeln('[[vpn_portal_config.clients]]');
      b.writeln('name = "${_esc(client.name)}"');
      b.writeln('virtual_ip = "${_esc(client.virtualIp)}"');
    }
  }

  _writeAcl(b, c);

  // [[port_forward]]：上游用 bind_addr / dst_addr 各含 ip:port，
  // 不是分开的 ip 与 port 字段。ip 或 dst 为空的行跳过——写出半条会让核心拒绝。
  for (final pf in c.portForwards) {
    final bindIp = pf.bindIp.trim();
    final dstIp = pf.dstIp.trim();
    if (bindIp.isEmpty || dstIp.isEmpty) continue;
    b.writeln();
    b.writeln('[[port_forward]]');
    b.writeln('bind_addr = "${_esc(bindIp)}:${pf.bindPort}"');
    b.writeln('dst_addr = "${_esc(dstIp)}:${pf.dstPort}"');
    b.writeln('proto = "${_esc(pf.proto)}"');
  }

  for (final cidr in c.proxyCidrs.where((e) => e.trim().isNotEmpty)) {
    // 上游 ProxyNetworkConfig.allow 是 Option<Vec<String>>，
    // 写 allow = true 会因类型不符让整份解析失败；该字段核心也不读，故只写 cidr。
    b.writeln();
    b.writeln('[[proxy_network]]');
    b.writeln('cidr = "${_esc(cidr)}"');
  }

  return b.toString();
}

/// 追加 `[dns]` 段。
///
/// 核心在 TOML **解析阶段**就调用 `compile_dns()` 完整校验，任何一条记录
/// 不合规都会让整份配置解析失败。所以这里先过滤掉不完整的记录。
void _writeDns(StringBuffer b, NetworkConfig c) {
  final domain = c.dnsDomain.trim();
  final zones = <DnsZone>[];
  for (final z in c.dnsZones) {
    final origin = z.origin.trim();
    if (origin.isEmpty) continue;
    final records = z.records
        .where((r) => r.name.trim().isNotEmpty && r.value.trim().isNotEmpty)
        .map((r) => r.copyWith(name: r.name.trim(), value: r.value.trim()))
        .toList();
    if (records.isEmpty) continue;
    zones.add(DnsZone(origin: origin, ttl: z.ttl, records: records));
  }
  if (domain.isEmpty && zones.isEmpty) return;

  b.writeln();
  // 表头只能出现一次：写进 zone 循环会在多 zone 时生成重复 [dns]，TOML 拒绝。
  b.writeln('[dns]');
  if (domain.isNotEmpty) {
    b.writeln('domain = "${_esc(domain)}"');
  }
  for (final z in zones) {
    b.writeln();
    b.writeln('[[dns.zone]]');
    b.writeln('origin = "${_esc(z.origin)}"');
    if (z.ttl != null) b.writeln('ttl = ${z.ttl}');
    b.writeln('records = [');
    for (final r in z.records) {
      b.writeln('    ${_renderRecord(r)},');
    }
    b.writeln(']');
  }
}

String _renderRecord(DnsRecord r) {
  final parts = <String>[
    'name = "${_esc(r.name)}"',
    'type = "${r.type.value}"',
  ];
  if (r.ttl != null) parts.add('ttl = ${r.ttl}');
  // TXT 的 RDATA 是带引号的 character-string；用户已自带引号时不重复加，
  // 但仍要整体转义进 TOML 字符串。
  var rdata = r.value.trim();
  if (r.type == DnsRecordType.txt) {
    if (!(rdata.startsWith('"') && rdata.endsWith('"') && rdata.length >= 2)) {
      rdata = '"$rdata"';
    }
  }
  parts.add('value = "${_esc(rdata)}"');
  return '{ ${parts.join(', ')} }';
}

String _esc(String v) => v.replaceAll('\\', r'\\').replaceAll('"', r'\"');


/// 保存前的结构校验。
///
/// 只查「会让核心整份拒绝」的硬错误；语义问题（比如 RDATA 语法）
/// 交给核心，因为那需要完整的 DNS 解析器。返回 null 表示通过。
String? validateConfig(NetworkConfig c) {
  if (c.networkName.trim().isEmpty) return '网络名称不能为空';

  // 核心用 Uuid::parse_str 解 instance_id，非标准 UUID 会让整份 TOML 被拒绝。
  // 之前用「时间戳-序号」生成，实测报 invalid group count: expected 5, found 2。
  if (c.instanceId.isNotEmpty && !_uuid.hasMatch(c.instanceId)) {
    return '实例 ID 必须是标准 UUID（5 段，形如 xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx）';
  }

  if (!c.dhcp) {
    final ip = c.virtualIpv4.trim();
    if (!_ipv4Cidr.hasMatch(ip)) return '虚拟 IPv4 需带前缀长，例如 10.144.144.1/24';
  }

  for (final p in c.peerUrls) {
    final v = p.trim();
    if (v.isEmpty) continue;
    if (!v.contains('://')) return '节点地址需带协议，例如 tcp://host:11010';
  }

  for (final cidr in c.proxyCidrs) {
    final v = cidr.trim();
    if (v.isEmpty) continue;
    if (!_ipv4Cidr.hasMatch(v)) return '代理网段格式不对：$v';
  }

  // DNS：有记录必须有 origin，记录必须有 name 和 value。
  // 核心在解析阶段就会 compile_dns，任何一条不合规都整份拒绝。
  for (final z in c.dnsZones) {
    if (z.origin.trim().isEmpty && z.records.isNotEmpty) {
      return '存在 DNS 记录时必须填写区原点';
    }
    for (final r in z.records) {
      if (r.name.trim().isEmpty || r.value.trim().isEmpty) {
        return '每条 DNS 记录都需要名称和值';
      }
    }
  }
  return null;
}

final _ipv4Cidr = RegExp(r'^(\d{1,3}\.){3}\d{1,3}/\d{1,2}$');

final _uuid = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
);


/// 追加 `[acl]` 段。
///
/// 结构由真实核心逐层探测确认（写错会拒绝整份配置）：
/// - `acl` 是**单个 struct**，且只接受 `acl_v1` 这一个键；
/// - `acl_v1` 含 `chains` 与 `group`；
/// - chain 的 `chain_type` 取 Inbound / Outbound / Forward；
/// - rule 的 `protocol` / `action` 都是**枚举名字符串**，写数字会被拒绝。
///
/// 没有链条时不写这一段：`[acl] acl_v1 = {}` 虽然能过解析，但等于启用了一套
/// 空规则，语义上不等于「不启用访问控制」。
void _writeAcl(StringBuffer b, NetworkConfig c) {
  final chains = c.aclChains.where((ch) => ch.name.trim().isNotEmpty).toList();
  if (chains.isEmpty) return;

  b.writeln();
  b.writeln('[acl.acl_v1]');
  // group 是必需的键，空表即可（用于规则分组，暂未在界面暴露）
  b.writeln('group = {}');

  for (final chain in chains) {
    b.writeln();
    b.writeln('[[acl.acl_v1.chains]]');
    b.writeln('name = "${_esc(chain.name.trim())}"');
    b.writeln('chain_type = "${chain.type.value}"');
    b.writeln('description = ""');
    b.writeln('enabled = ${chain.enabled}');
    b.writeln('default_action = "${chain.defaultAction.value}"');

    for (final r in chain.rules) {
      final name = r.name.trim();
      if (name.isEmpty) continue;
      b.writeln();
      b.writeln('[[acl.acl_v1.chains.rules]]');
      b.writeln('name = "${_esc(name)}"');
      b.writeln('action = "${r.action.value}"');
      b.writeln('protocol = "${r.protocol.value}"');
      b.writeln('ports = [');
      for (final p in r.ports.where((e) => e.trim().isNotEmpty)) {
        b.writeln('    "${_esc(p.trim())}",');
      }
      b.writeln(']');
      for (final pair in {
        'source_ports': r.sourcePorts,
        'source_ips': r.sourceIps,
        'destination_ips': r.destinationIps,
      }.entries) {
        final vals = pair.value.where((e) => e.trim().isNotEmpty).toList();
        if (vals.isEmpty) continue;
        b.writeln('${pair.key} = [');
        for (final v in vals) {
          b.writeln('    "${_esc(v.trim())}",');
        }
        b.writeln(']');
      }
      b.writeln('enabled = ${r.enabled}');
      b.writeln('priority = ${r.priority}');
      b.writeln('stateful = ${r.stateful}');
    }
  }
}
