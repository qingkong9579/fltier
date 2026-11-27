import 'dart:async';

import 'package:flutter/foundation.dart';
import 'dart:convert';

import '../model/node_info.dart';
import '../model/peer.dart';
import 'core_client.dart';

/// 从核心拉取运行信息：对端列表、流量、节点信息。
///
/// 数据源是 `collectNetworkInfos()` 返回的 JSON（pbjson 编码的
/// `NetworkInstanceRunningInfo` 数组）。这里只做解析与轮询，
/// 不持有界面状态——状态归 `CoreController`。
///
/// 轮询间隔 1 秒：流量曲线的精度取决于采样率，2 秒以上曲线会出现明显台阶。
class CoreMonitor {
  CoreMonitor({CoreClient? client, this.interval = const Duration(seconds: 1)})
      : _client = client ?? CoreClient.instance;

  final CoreClient _client;
  final Duration interval;

  Timer? _timer;
  final _peers = StreamController<List<PeerRoutePair>>.broadcast();
  final _traffic = StreamController<TrafficSample>.broadcast();
  final _node = StreamController<NodeInfo>.broadcast();

  Stream<List<PeerRoutePair>> get peers => _peers.stream;
  Stream<TrafficSample> get traffic => _traffic.stream;
  Stream<NodeInfo> get node => _node.stream;

  PeerRouteStats _last = const PeerRouteStats();
  DateTime? _lastAt;

  void start() {
    _timer?.cancel();
    _timer = Timer.periodic(interval, (_) => _poll());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  void dispose() {
    stop();
    _peers.close();
    _traffic.close();
    _node.close();
  }

  Future<void> _poll() async {
    final res = await _client.collectInfos();
    final json = res.json;
    if (!res.ok || json == null || json.isEmpty) {
      return;
    }
    Object? decoded;
    try {
      decoded = jsonDecode(json);
    } catch (e) {
      return;
    }

    final map = _firstInstanceOf(decoded);
    if (map == null) {
      return;
    }

    try {
      final parsed = parsePeers(map);
      _peers.add(parsed);
      final node = map['my_node_info'];
      if (node is Map) {
        _node.add(NodeInfo.fromJson(node.cast<String, dynamic>()));
      }
      _traffic.add(_sampleOf(map));
    } catch (e) {
      // 解析失败不能让轮询停掉：下一次采样还有机会成功
      debugPrint('peer parse failed: $e');
    }
  }

  /// 从核心返回值里取出第一个实例的信息。
  ///
  /// `collectNetworkInfos()` 的实际返回是：
  /// `{"map": {"<实例名>": {"my_node_info": {...}, "routes": [...], ...}}}`
  /// ——不是数组，也不是扁平对象。之前按数组解析，永远得到 0 个对端（实测）。
  static Map<String, dynamic>? _firstInstanceOf(Object? decoded) {
    if (decoded is! Map) return null;
    final map = decoded.cast<String, dynamic>();
    final instances = map["map"];
    if (instances is Map && instances.isNotEmpty) {
      final first = instances.values.first;
      if (first is Map) return first.cast<String, dynamic>();
    }
    // 兼容旧形状：直接就是实例字段
    if (map.containsKey('my_node_info') || map.containsKey('routes')) return map;
    return null;
  }

  /// 解析对端列表。
  ///
  /// 上游把路由（`routes`）与对端（`peers`）分开给：路由说明「怎么到这个
  /// peer_id」，对端说明「这个 peer 有哪些连接」。两边按 peer_id 合并成
  /// 一行，才能同时拿到「是否中继」和「延迟/丢包」。
  static List<PeerRoutePair> parsePeers(Map<String, dynamic> info) {
    // 上游已经给出合并好的 `peer_route_pairs`（route + peer 成对），
    // 直接用它，不要自己按 peer_id 合并——它已经是权威配对。
    final pairs = info['peer_route_pairs'];
    if (pairs is List && pairs.isNotEmpty) {
      return pairs
          .whereType<Map>()
          .map((e) => PeerRoutePair.fromJson(e.cast<String, dynamic>()))
          .toList();
    }
    // 兜底：老版本只有 routes + peers 两个分开的数组
    final routes = ((info['routes'] as List?) ?? const [])
        .whereType<Map>()
        .map((e) => PeerRoute.fromJson(e.cast<String, dynamic>()))
        .toList();
    final peersById = <int, PeerInfo>{};
    for (final p in (info['peers'] as List?) ?? const []) {
      if (p is! Map) continue;
      final peer = PeerInfo.fromJson(p.cast<String, dynamic>());
      peersById[peer.peerId] = peer;
    }
    return [
      for (final r in routes) PeerRoutePair(route: r, peer: peersById[r.peerId]),
    ];
  }

  TrafficSample _sampleOf(Map<String, dynamic> info) {
    // 累加所有对端连接上的收发字节；核心的 node_info 里没有汇总流量，
    // 逐连接累加是唯一能反映真实吞吐的来源。
    var rx = 0;
    var tx = 0;
    for (final p in (info['peers'] as List?) ?? const []) {
      if (p is! Map) continue;
      final peer = PeerInfo.fromJson(p.cast<String, dynamic>());
      for (final c in peer.conns) {
        rx += c.stats?.rxBytes ?? 0;
        tx += c.stats?.txBytes ?? 0;
      }
    }

    final now = DateTime.now();
    final prev = _last;
    final prevAt = _lastAt;
    _last = PeerRouteStats(rxBytes: rx, txBytes: tx);
    _lastAt = now;

    if (prevAt == null) {
      return const TrafficSample(rxRate: 0, txRate: 0);
    }
    final dt = now.difference(prevAt).inMilliseconds / 1000.0;
    if (dt <= 0) return const TrafficSample(rxRate: 0, txRate: 0);

    // 计数器可能因实例重启而变小，负数按 0 处理
    final rxRate = ((rx - prev.rxBytes) / dt).clamp(0.0, double.infinity).toDouble();
    final txRate = ((tx - prev.txBytes) / dt).clamp(0.0, double.infinity).toDouble();
    return TrafficSample(
      rxRate: rxRate,
      txRate: txRate,
      totalRxBytes: rx,
      totalTxBytes: tx,
    );
  }
}

class PeerRouteStats {
  const PeerRouteStats({this.rxBytes = 0, this.txBytes = 0});
  final int rxBytes;
  final int txBytes;
}

class TrafficSample {
  const TrafficSample({
    required this.rxRate,
    required this.txRate,
    this.totalRxBytes = 0,
    this.totalTxBytes = 0,
  });

  /// 字节/秒
  final double rxRate;
  final double txRate;

  /// 本次运行累计收发。核心给的是各连接的累加值，
  /// 实例重启会归零——接口速率那种情况不存在。
  final int totalRxBytes;
  final int totalTxBytes;

  static const zero = TrafficSample(rxRate: 0, txRate: 0);
}
