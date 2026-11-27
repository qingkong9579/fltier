import 'dart:io';

import 'package:fltier/core/toml_generator.dart';
import 'package:fltier/model/acl.dart';
import 'package:fltier/model/network_config.dart';

/// 把若干样例配置写到 `build/toml-samples/`，供 `toml-check` 用真实核心解析。
///
/// 为什么要这么做：Dart 侧的单测只能保证"字符串长成预期样子"，不能保证
/// 核心真的接受它。上一轮就是靠真实解析器才发现重复表头和 TXT 转义的问题。
void main() {
  final dir = Directory('build/toml-samples')..createSync(recursive: true);

  final samples = <String, NetworkConfig>{
    'basic': NetworkConfig(
      instanceId: '11111111-2222-3333-4444-555555555555',
      instanceName: 'test',
      networkName: 'easytier',
      networkSecret: 'secret',
    ),
    'fec_lzo': NetworkConfig(
      instanceId: '11111111-2222-3333-4444-555555555555',
      instanceName: 'test',
      networkName: 'easytier',
      networkSecret: 'secret',
      enableUdpFec: true,
      enableUdpFecKcp: true,
      enableUdpFecQuic: true,
      dataCompressAlgo: CompressionAlgo.lzo,
      enableMagicDns: true,
    ),
    'dns_single': NetworkConfig(
      instanceId: '11111111-2222-3333-4444-555555555555',
      instanceName: 'test',
      networkName: 'easytier',
      networkSecret: 'secret',
      enableMagicDns: true,
      dnsDomain: 'et.net.',
      dnsZones: const [
        DnsZone(origin: 'et.net.', ttl: 60, records: [
          DnsRecord(name: 'nas', value: '10.144.144.5'),
          DnsRecord(name: 'files', type: DnsRecordType.cname, value: 'nas'),
          DnsRecord(name: 'info', type: DnsRecordType.txt, value: 'hello world'),
          DnsRecord(name: 'mail', type: DnsRecordType.mx, value: '10 nas'),
        ]),
      ],
    ),
    'dns_multi_zone': NetworkConfig(
      instanceId: '11111111-2222-3333-4444-555555555555',
      instanceName: 'test',
      networkName: 'easytier',
      networkSecret: 'secret',
      enableMagicDns: true,
      dnsZones: const [
        DnsZone(origin: 'a.local.', records: [DnsRecord(name: 'x', value: '10.0.0.1')]),
        DnsZone(origin: 'b.local.', records: [DnsRecord(name: 'y', value: '10.0.0.2')]),
      ],
    ),
    'full': NetworkConfig(
      instanceId: '11111111-2222-3333-4444-555555555555',
      instanceName: 'full',
      networkName: 'easytier',
      networkSecret: 'secret',
      hostname: 'phone',
      peerUrls: const ['tcp://public.easytier.top:11010'],
      mappedListeners: const ['tcp://1.2.3.4:11010'],
      exitNodes: const ['10.0.0.1'],
      enableManualRoutes: true,
      routes: const ['192.168.1.0/24'],
      socks5Port: 1080,
      mtu: 1380,
      instanceRecvBpsLimit: 1048576,
      enableExitNode: true,
      multiThread: false,
      enableKcpProxy: true,
      disableUpnp: true,
      encryptionAlgorithm: EncryptionAlgorithm.chacha20,
      dataCompressAlgo: CompressionAlgo.zstd,
      enablePrivateMode: true,
      enableVpnPortal: true,
      vpnPortalListenPort: 22022,
      vpnPortalClients: const [
        VpnPortalClient(name: 'laptop', virtualIp: '10.14.14.2/24'),
      ],
      proxyCidrs: const ['192.168.1.0/24'],
      enableUdpFec: true,
    ),
  };

  // 界面里「添加区域」+「添加记录」得到的最小结构：
  // 默认 origin et.net.、一条 A 记录、一条 TXT（不手写引号）
  samples['dns_from_ui'] = NetworkConfig(
    instanceId: '11111111-2222-3333-4444-555555555555',
    instanceName: 'test',
    networkName: 'easytier',
    networkSecret: 'secret',
    enableMagicDns: true,
    dnsDomain: 'et.net.',
    dnsZones: const [
      DnsZone(origin: 'et.net.', records: [
        DnsRecord(name: 'nas', type: DnsRecordType.a, value: '10.144.144.5'),
        DnsRecord(name: 'info', type: DnsRecordType.txt, value: '无需加引号'),
      ]),
    ],
  );

  // 端口转发：界面里「添加转发」得到的最小结构
  samples['port_forward'] = NetworkConfig(
    instanceId: '11111111-2222-3333-4444-555555555555',
    instanceName: 'test',
    networkName: 'easytier',
    networkSecret: 'secret',
    portForwards: const [
      PortForward(bindIp: '0.0.0.0', bindPort: 8080, dstIp: '10.144.144.5', dstPort: 80),
      PortForward(
        bindIp: '0.0.0.0',
        bindPort: 5353,
        dstIp: '10.144.144.9',
        dstPort: 53,
        proto: 'udp',
      ),
      // 不完整的一条：应被生成器跳过而不是写出半条
      PortForward(bindIp: '', bindPort: 1, dstIp: '10.0.0.1', dstPort: 2),
    ],
  );

  // ACL：入站默认拒绝 + 两条放行规则
  samples['acl_rules'] = NetworkConfig(
    instanceId: '11111111-2222-3333-4444-555555555555',
    instanceName: 'test',
    networkName: 'easytier',
    networkSecret: 'secret',
    aclChains: const [
      AclChain(
        name: 'inbound-guard',
        type: AclChainType.inbound,
        defaultAction: AclAction.drop,
        rules: [
          AclRule(
            name: 'allow-ssh',
            action: AclAction.allow,
            protocol: AclProtocol.tcp,
            ports: ['22'],
            priority: 1000,
          ),
          AclRule(
            name: 'allow-web',
            action: AclAction.allow,
            protocol: AclProtocol.tcp,
            ports: ['80', '443'],
            destinationIps: ['10.144.144.5/32'],
            priority: 1100,
            stateful: true,
          ),
          // 名字为空应被跳过
          AclRule(action: AclAction.drop),
        ],
      ),
      AclChain(
        name: 'forward-guard',
        type: AclChainType.forward,
        defaultAction: AclAction.allow,
        rules: [
          AclRule(
            name: 'block-icmp',
            action: AclAction.drop,
            protocol: AclProtocol.icmp,
          ),
        ],
      ),
    ],
  );

  for (final entry in samples.entries) {
    final toml = generateToml(entry.value);
    final f = File('${dir.path}/${entry.key}.toml')..writeAsStringSync(toml);
    stdout.writeln('wrote ${f.path}');
  }
}
