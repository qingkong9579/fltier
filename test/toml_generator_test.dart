import 'package:fltier/core/config_store.dart';
import 'package:fltier/core/toml_generator.dart';
import 'package:fltier/model/network_config.dart';
import 'package:flutter_test/flutter_test.dart';

NetworkConfig _base({
  List<DnsZone> zones = const [],
  String dnsDomain = '',
  bool fec = false,
  bool fecKcp = false,
  bool fecQuic = false,
  CompressionAlgo compress = CompressionAlgo.none,
}) =>
    NetworkConfig(
      instanceId: '11111111-2222-3333-4444-555555555555',
      instanceName: 'test',
      networkName: 'easytier',
      networkSecret: 'secret',
      dnsZones: zones,
      dnsDomain: dnsDomain,
      enableUdpFec: fec,
      enableUdpFecKcp: fecKcp,
      enableUdpFecQuic: fecQuic,
      dataCompressAlgo: compress,
    );

void main() {
  group('基础结构', () {
    test('顶层键在表头之前', () {
      final out = generateToml(_base());
      final firstTable = out.indexOf('[');
      final instanceName = out.indexOf('instance_name');
      expect(instanceName, greaterThanOrEqualTo(0));
      expect(instanceName, lessThan(firstTable));
    });

    test('no_tun 只出现一次', () {
      final out = generateToml(_base());
      final count = 'no_tun = true'.allMatches(out).length;
      expect(count, 1, reason: 'TOML 不允许同表重复键');
    });

    test('默认值不写入 flags', () {
      final out = generateToml(_base());
      expect(out.contains('mtu ='), isFalse);
      expect(out.contains('encryption_algorithm'), isFalse);
      expect(out.contains('data_compress_algo'), isFalse);
    });
  });

  group('FEC', () {
    test('主开关关闭时不写任何 FEC 项', () {
      final out = generateToml(_base(fec: false, fecKcp: true, fecQuic: true));
      expect(out.contains('enable_udp_fec'), isFalse,
          reason: '子项单独存在不生效，不能写出');
    });

    test('主开关打开时写出全部三项', () {
      final out = generateToml(_base(fec: true, fecKcp: true, fecQuic: true));
      expect(out.contains('enable_udp_fec = true'), isTrue);
      expect(out.contains('enable_udp_fec_kcp = true'), isTrue);
      expect(out.contains('enable_udp_fec_quic = true'), isTrue);
    });
  });

  group('压缩算法', () {
    test('Lzo 写成枚举名而不是序号', () {
      final out = generateToml(_base(compress: CompressionAlgo.lzo));
      expect(out.contains('data_compress_algo = "Lzo"'), isTrue);
      expect(out.contains('= 3'), isFalse);
    });
  });

  group('Magic DNS', () {
    test('无记录时不写 [dns]', () {
      final out = generateToml(_base());
      expect(out.contains('[dns]'), isFalse);
    });

    test('多 zone 只有一个 [dns] 表头', () {
      final out = generateToml(_base(zones: [
        const DnsZone(origin: 'a.local.', records: [
          DnsRecord(name: 'x', value: '10.0.0.1'),
        ]),
        const DnsZone(origin: 'b.local.', records: [
          DnsRecord(name: 'y', value: '10.0.0.2'),
        ]),
      ]));
      final headers = RegExp(r'^\[dns\]$', multiLine: true).allMatches(out).length;
      expect(headers, 1,
          reason: '重复表头会让 TOML 解析直接失败（实测 duplicate key）');
      expect('[[dns.zone]]'.allMatches(out).length, 2);
    });

    test('TXT 记录做双层转义', () {
      final out = generateToml(_base(zones: [
        const DnsZone(origin: 'et.net.', records: [
          DnsRecord(name: 'info', type: DnsRecordType.txt, value: 'hello world'),
        ]),
      ]));
      expect(out.contains(r'value = "\"hello world\""'), isTrue,
          reason: '未转义会生成 value = ""text""，TOML 解析失败（实测）');
    });

    test('TXT 已带引号时不再重复包裹', () {
      final out = generateToml(_base(zones: [
        const DnsZone(origin: 'et.net.', records: [
          DnsRecord(name: 'info', type: DnsRecordType.txt, value: '"quoted"'),
        ]),
      ]));
      expect(out.contains(r'value = "\"quoted\""'), isTrue);
      expect(out.contains(r'""quoted""'), isFalse);
    });

    test('缺 origin 的 zone 被丢弃', () {
      final out = generateToml(_base(zones: [
        const DnsZone(records: [DnsRecord(name: 'x', value: '1.2.3.4')]),
      ]));
      expect(out.contains('[dns]'), isFalse);
    });

    test('缺 name 或 value 的记录被丢弃', () {
      final out = generateToml(_base(zones: [
        const DnsZone(origin: 'et.net.', records: [
          DnsRecord(name: '', value: '1.2.3.4'),
          DnsRecord(name: 'y', value: ''),
        ]),
      ]));
      expect(out.contains('[dns]'), isFalse,
          reason: '记录全被过滤后不该留下空的 [dns] 段');
    });

    test('MX 的 RDATA 原样保留', () {
      final out = generateToml(_base(zones: [
        const DnsZone(origin: 'et.net.', records: [
          DnsRecord(name: 'mail', type: DnsRecordType.mx, value: '10 nas'),
        ]),
      ]));
      expect(out.contains('value = "10 nas"'), isTrue);
    });
  });

  group('实例 ID', () {
    test('生成的 ID 是标准 UUID v4', () {
      final id = ConfigStore.newId();
      expect(
        RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$')
            .hasMatch(id),
        isTrue,
        reason: '核心用 Uuid::parse_str 解析，非 5 段格式会让整份 TOML 被拒绝',
      );
    });

    test('两次生成不重复', () {
      final ids = {for (var i = 0; i < 100; i++) ConfigStore.newId()};
      expect(ids.length, 100);
    });

    test('非 UUID 的 instanceId 被校验拦下', () {
      final problem = validateConfig(NetworkConfig(
        instanceId: '1795758790738274-38274',
        networkName: 'easytier',
      ));
      expect(problem, isNotNull);
      expect(problem, contains('UUID'));
    });

    test('标准 UUID 通过校验', () {
      final problem = validateConfig(NetworkConfig(
        instanceId: ConfigStore.newId(),
        networkName: 'easytier',
      ));
      expect(problem, isNull);
    });
  });

  group('转义', () {
    test('网络名里的引号被转义', () {
      final out = generateToml(NetworkConfig(
        instanceId: 'id',
        networkName: 'a"b',
        networkSecret: 'x',
      ));
      expect(out.contains(r'network_name = "a\"b"'), isTrue);
    });
  });
}
