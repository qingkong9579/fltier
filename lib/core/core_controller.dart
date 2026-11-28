import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../model/network_config.dart';
import '../model/node_info.dart';
import '../model/peer.dart';
import 'config_store.dart';
import 'core_client.dart';
import 'core_monitor.dart';
import 'toml_generator.dart';

/// 应用的全部可变状态：配置列表、运行状态、实时数据。
///
/// 分两层：
/// - **持久层**（[ConfigStore]）：网络配置，跨重启保留
/// - **运行层**（[CoreMonitor]）：对端与流量，只在运行时存在
///
/// 这里承担编排职责，顺序与错误的处理都在注释里说明原因——
/// 启动顺序错一步就是静默失败，值得记下来。
class CoreController extends ChangeNotifier {
  CoreController({
    CoreClient? client,
    ConfigStore? store,
    CoreMonitor? monitor,
  })  : _client = client ?? CoreClient.instance,
        _store = store,
        _monitor = monitor ?? CoreMonitor(client: client);

  // ignore: prefer_initializing_formals

  final CoreClient _client;
  ConfigStore? _store;
  final CoreMonitor _monitor;

  List<NetworkConfig> _configs = const [];
  NetworkConfig? _running;
  bool _vpnRunning = false;
  bool _busy = false;
  String? _error;
  List<PeerRoutePair> _peers = const [];
  DateTime? _startedAt;
  TrafficSample _traffic = TrafficSample.zero;
  NodeInfo _node = NodeInfo.empty;

  List<NetworkConfig> get configs => _configs;
  NetworkConfig? get runningConfig => _running;
  bool get vpnRunning => _vpnRunning;
  bool get busy => _busy;
  String? get error => _error;
  List<PeerRoutePair> get peers => _peers;
  TrafficSample get traffic => _traffic;
  NodeInfo get node => _node;
  bool get isRunning => _running != null;

  /// 本次连接已持续时长；未运行时为 null。
  Duration? get uptime =>
      _startedAt == null ? null : DateTime.now().difference(_startedAt!);

  StreamSubscription<List<PeerRoutePair>>? _peerSub;
  StreamSubscription<TrafficSample>? _trafficSub;
  StreamSubscription<NodeInfo>? _nodeSub;
  StreamSubscription<String>? _eventSub;

  /// 初始化：载入配置、订阅实时数据、恢复上次运行状态。
  Future<void> init() async {
    _store = await ConfigStore.open();
    _configs = _store!.load();
    if (_configs.isEmpty) {
      // 首次启动给一份默认配置，避免空白页
      _configs = [ConfigStore.defaultConfig()];
      await _store!.save(_configs);
    }

    _peerSub = _monitor.peers.listen((p) {
      _peers = p;
      notifyListeners();
    });
    _trafficSub = _monitor.traffic.listen((t) {
      _traffic = t;
      notifyListeners();
    });
    _nodeSub = _monitor.node.listen((n) {
      _node = n;
      notifyListeners();
      _checkRemoteCidrChanges();
      // 在这里推：peers/node/traffic 三个流各自独立到达，
      // 挂在 traffic 上会读到尚未更新的 _peers，导致通知里的
      // 直连数与界面显示不一致。node 是三者中最后完成的一环，
      // 此时 peers 与 traffic 都已是同一轮的数据。
      _pushNotificationStats();
    });

    // 磁贴/系统可能在没有界面的情况下停掉 VPN，这里接收通知并同步本地状态，
    // 否则 monitor 会继续轮询已死的实例，页面看起来"卡住"。
    _eventSub = _client.configServerEvents.listen((raw) {
      if (raw.contains('vpn_stopped')) _onVpnStoppedExternally();
    });

    // 给磁贴准备一份可启动的配置。
    //
    // last_running_* 只在"成功启动过"之后才有值，拿它当磁贴的启动源会让
    // 从没在应用内启动过的用户点磁贴只打开应用、起不了核心——实测如此。
    // 这里另存一份"候选配置"，磁贴优先用它。
    await _publishLaunchConfig();

    await refreshVpnState();
    // 磁贴可能在 Flutter 未运行时就把网络起来了：此时 _running 还是 null，
    // 界面会显示"未连接"而实际在跑，且 stop() 因 _running == null 直接返回，
    // 用户点停止没有任何反应。这里按 prefs 里记录的运行态把它接续回来。
    await _recoverRunningState();
    // 磁贴可能在我们起来之前就写下了动作
    await applyPendingTileAction();
    notifyListeners();
  }

  /// 执行磁贴留下的动作。
  ///
  /// 磁贴只写标记、不启停任何东西（见 TileState 的注释），真正的启动
  /// 走这里 —— 与用户点界面按钮完全同一条路径，所以 DHCP 等待、残留
  /// 实例清理、状态登记都只有一份实现。
  Future<void> applyPendingTileAction() async {
    final action = await _client.consumeTileAction();
    if (action == null) return;

    if (action == 'stop') {
      await stop();
      return;
    }

    // start：已在运行就什么都不做，避免重复启动撞 already exists
    if (_running != null || _vpnRunning) return;
    final config = _store?.lastRunningId == null
        ? _configs.firstOrNull
        : _configs
                .where((c) => c.instanceId == _store!.lastRunningId)
                .firstOrNull ??
            _configs.firstOrNull;
    if (config == null) return;
    await start(config);
  }

  /// VPN 被外部停掉（磁贴、通知按钮、系统回收）时的收尾。
  ///
  /// 与 stop() 的区别：核心实例可能已被原生侧删除，这里只做本地状态与
  /// 轮询的清理，不再调一次 deleteInstance。
  void _onVpnStoppedExternally() {
    if (_running == null && !_vpnRunning) return;
    _monitor.stop();
    _running = null;
    _startedAt = null;
    _vpnRunning = false;
    _busy = false;
    _peers = const [];
    _traffic = TrafficSample.zero;
    _node = NodeInfo.empty;
    _lastNotifPush = null;
    _store?.setLastRunningId(null);
    notifyListeners();
  }

  /// 把可用配置渲染成 TOML 存进 prefs，供磁贴冷启动使用。
  ///
  /// 优先级（与磁贴侧一致）：
  ///   1. 上次成功启动过的网络（last_running_id）
  ///   2. 排列在第一位的配置
  ///   3. 都没有 → 不写，磁贴只能打开应用
  ///
  /// 每次配置增删改或重排都要重发：否则磁贴读到的是旧 TOML，
  /// 用已经改掉的参数去启动。
  Future<void> _publishLaunchConfig() async {
    final store = _store;
    if (store == null) return;

    final id = store.lastRunningId;
    final config = _configs.where((c) => c.instanceId == id).firstOrNull ??
        (_configs.isEmpty ? null : _configs.first);
    if (config == null) return;

    final name = config.instanceName.isNotEmpty
        ? config.instanceName
        : config.networkName;
    try {
      final toml = generateToml(config);
      await store.setLaunchConfig(config.instanceId, name, toml);
    } catch (_) {
      // 配置不完整时生成会失败；不写就好，磁贴会走打开应用的路径
    }
  }

  /// 上一次建 TUN 时用到的远端网段集合。
  ///
  /// Android 的路由只能在 establish() 时确定，运行时加不进去。所以一旦
  /// 对端公布了新的代理网段，唯一能让系统路由跟上的办法就是重建 TUN ——
  /// 官方客户端也是这么做的（ProxyCidrsUpdated -> 重启实例）。
  Set<String> _activeRemoteCidrs = <String>{};

  /// 上次推送通知的时间。轮询是 1 Hz，通知没必要跟着刷新那么勤。
  DateTime? _lastNotifPush;

  /// 把状态推给前台服务刷新系统通知。
  ///
  /// 节流到 2 秒：Android 对通知更新有频率限制，1 Hz 既无必要也更容易被丢掉。
  void _pushNotificationStats() {
    if (!_vpnRunning) return;
    final now = DateTime.now();
    final last = _lastNotifPush;
    if (last != null && now.difference(last).inMilliseconds < 2000) return;
    _lastNotifPush = now;

    final direct = _peers.where((p) => !p.route.isRelay).length;
    _client
        .pushStats(
          ip: _node.virtualIpv4,
          peers: _peers.length,
          direct: direct,
          upBps: _traffic.txRate,
          downBps: _traffic.rxRate,
          uptimeSec: uptime?.inSeconds ?? 0,
        )
        .catchError((_) => const CoreResult(ok: false));
  }

  /// 从持久化的运行态恢复 `_running`。
  ///
  /// 只有能对上实际存在的配置、且 VPN 确实在跑时才恢复；否则清掉陈旧记录，
  /// 避免把"上次崩溃留下的痕迹"当成正在运行。
  Future<void> _recoverRunningState() async {
    final id = _store?.lastRunningId;
    if (id == null) return;

    final config = _configs.where((c) => c.instanceId == id).firstOrNull;
    if (config == null) {
      await _store?.setLastRunningId(null);
      return;
    }

    // VPN 没在跑，但记录还在：说明之前停得不彻底。
    //
    // 只清记录是不够的——进程若仍活着，核心实例对象还在内存里，
    // 下次 start() 调 runNetworkInstance 会撞 "instance already exists"，
    // 于是应用再也启动不了。必须把实例一并删掉。
    if (!_vpnRunning) {
      await _deleteInstanceQuietly(config);
      await _store?.setLastRunningId(null);
      return;
    }

    _running = config;
    // 启动时间没有持久化，用进程启动时刻近似，至少时长会正常走
    _startedAt = DateTime.now();
    _monitor.start();
  }

  /// 远端网段变了就重建隧道，让系统路由跟上。
  ///
  /// 只在长时间没有重建时执行一次，避免对端频繁上下线导致反复重连。
  Future<void> _checkRemoteCidrChanges() async {
    if (!_vpnRunning || _busy || _rebuilding) return;
    final now = DateTime.now();
    if (_lastRebuild != null &&
        now.difference(_lastRebuild!).inSeconds < 20) {
      return;
    }

    final current = (await _remoteProxyCidrs()).toSet();
    if (current.difference(_activeRemoteCidrs).isEmpty) return;

    final config = _running;
    if (config == null) return;

    _rebuilding = true;
    _lastRebuild = now;
    try {
      // 走正常的 stop/start，重建 TUN 以获得新的路由表
      await stop();
      await start(config);
    } catch (_) {
      // 重建失败不该让应用卡在 busy 状态
    } finally {
      _rebuilding = false;
    }
  }

  bool _rebuilding = false;
  DateTime? _lastRebuild;

  /// 收集所有对端公布的 proxy_cidrs。
  ///
  /// 这些是"对端背后的局域网网段"。核心通过 OSPF 路由知道它们，但
  /// Android 的路由表是独立的 —— 不把它们加进 VpnService，发往这些
  /// 网段的包会走默认网关而不是隧道，表现为对端局域网完全不可达。
  ///
  /// 注意：路由必须在 establish 时确定，运行时加不进去，所以只能在这里
  /// 一次性取走。对端晚于此刻才连上时不会自动补路由。
  Future<List<String>> _remoteProxyCidrs() async {
    final found = <String>{};
    try {
      final res = await _client.collectInfos();
      final raw = res.json;
      if (raw == null || raw.isEmpty) return const [];
      for (final m in RegExp(r'"proxy_cidrs"\s*:\s*\[([^\]]*)\]').allMatches(raw)) {
        for (final q in RegExp(r'"([^"]+)"').allMatches(m.group(1) ?? '')) {
          final cidr = q.group(1);
          if (cidr != null && _ipv4CidrPattern.hasMatch(cidr)) found.add(cidr);
        }
      }
    } catch (_) {
      // 拿不到就不加，总比起不来好
    }
    return found.toList();
  }

  static final _ipv4CidrPattern = RegExp(r'^\d{1,3}(\.\d{1,3}){3}/\d{1,2}$');

  /// 等核心分配到虚拟 IPv4。
  ///
  /// DHCP 是异步的：`runNetwork` 只负责把实例拉起来，地址要等它跟网络
  /// 协商完才出现在 `collectInfos` 里。最多等 3 秒，拿不到就返回 null，
  /// 由调用方回落到默认网段（此时虽然可能不通，但至少 TUN 能建起来，
  /// 界面也有东西可显示）。
  Future<String?> _awaitDhcpAddress() async {
    for (var i = 0; i < 15; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      try {
        final res = await _client.collectInfos();
        final ip = _parseVirtualIpv4(res);
        if (ip != null && ip.isNotEmpty) return ip;
      } catch (_) {
        // 核心刚起来时 RPC 可能还没就绪，继续等
      }
    }
    return null;
  }

  /// 从 collectInfos 的返回里取本机虚拟 IPv4。
  ///
  /// 返回形状是 `{map: {<instance>: {my_node_info: {...}}}}`，
  /// 与 CoreMonitor 共用同一套解析，避免两处对不上。
  String? _parseVirtualIpv4(CoreResult res) {
    final raw = res.json;
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final outer = decoded.cast<String, dynamic>();
      Map<String, dynamic>? instance;
      final instances = outer['map'];
      if (instances is Map && instances.isNotEmpty) {
        final first = instances.values.first;
        if (first is Map) instance = first.cast<String, dynamic>();
      }
      instance ??= outer.containsKey('my_node_info') ? outer : null;
      if (instance == null) return null;

      final node = instance['my_node_info'];
      if (node is! Map) return null;
      final ip = NodeInfo.fromJson(node.cast<String, dynamic>()).virtualIpv4;
      return ip.isEmpty ? null : ip;
    } catch (_) {
      return null;
    }
  }

  /// 删实例，失败不抛：实例可能本就不存在，那不是错误。
  Future<void> _deleteInstanceQuietly(NetworkConfig config) async {
    final name = config.instanceName.isNotEmpty
        ? config.instanceName
        : config.networkName;
    try {
      await _client.deleteInstance(name);
    } catch (_) {
      // 调用方走到这里本来就是"清理残留"，失败不影响后续
    }
  }

  @override
  void dispose() {
    _peerSub?.cancel();
    _trafficSub?.cancel();
    _nodeSub?.cancel();
    _eventSub?.cancel();
    _monitor.dispose();
    super.dispose();
  }

  void _setError(String? e) {
    _error = e;
    notifyListeners();
  }

  /// 启动指定网络。
  ///
  /// 四步顺序不能变：
  /// 1. `prepareVpn` 拿系统授权
  /// 2. `runNetwork` 起核心实例——必须先于第 3 步，否则 `setTunFd`
  ///    找不到实例，会静默失败
  /// 3. `startVpn` 起前台服务，由它 establish TUN 并把 fd 交给核心
  /// 4. 开始轮询实时数据
  Future<bool> start(NetworkConfig config) async {
    if (_busy) return false;
    _busy = true;
    _error = null;
    notifyListeners();

    final prepared = await _client.prepareVpn();
    if (!prepared.ok) {
      _busy = false;
      _setError(prepared.error ?? 'VPN 授权被拒绝');
      return false;
    }

    final toml = generateToml(config);

    // 兜底：同名实例可能还挂在核心内存里（上一次停得不彻底、或用户
    // 强杀进程前状态没落盘）。不清掉的话 runNetwork 会直接报
    // "instance already exists"，表现为应用再也起不了网络。
    await _deleteInstanceQuietly(config);

    final run = await _client.runNetwork(toml);
    if (!run.ok) {
      _busy = false;
      _setError(run.error ?? '核心启动失败');
      return false;
    }

    // DHCP 模式下地址由核心向网络申请，启动时还不知道。
    // 原先写死 10.144.144.1/24 是 EasyTier 的默认网段，与实际网络
    // （例如 10.126.126.0/24）不符，导致 tun0 上没有任何到对端网段的
    // 路由，访问对端直接 Network is unreachable。
    // 这里先等核心把地址定下来，再用真实地址建 TUN。
    final ipv4 = config.dhcp
        ? (await _awaitDhcpAddress() ?? '10.144.144.1/24')
        : config.virtualIpv4;
    final remoteCidrs = await _remoteProxyCidrs();
    final vpn = await _client.startVpn(
      instanceName: config.instanceName.isNotEmpty
          ? config.instanceName
          : config.networkName,
      ipv4Address: ipv4,
      // 两件事合在一起交给 VpnService：
      //  * config.proxyCidrs —— 用户显式声明的网段
      //  * 远端对端公布的网段 —— 核心已经知道要走哪个对端，但系统
      //    路由表里没有，包根本进不了 tun0（访问对端局域网不通的根因）
      proxyCidrs: [...config.proxyCidrs, ...remoteCidrs],
    );
    if (!vpn.ok) {
      // VPN 起不来就把核心实例收掉，避免留下没接 TUN 的空跑实例
      await _client.deleteInstance(config.instanceName);
      _busy = false;
      _setError(vpn.error ?? 'VPN 服务启动失败');
      return false;
    }

    _running = config;
    _startedAt = DateTime.now();
    _vpnRunning = true;
    _activeRemoteCidrs = remoteCidrs.toSet();
    _busy = false;
    _monitor.start();
    // 磁贴（原生侧）要读这个名字来显示副标题、并在点击时恢复上次网络，
    // 所以除了 id 还要存 name。
    await _store?.setLastRunningId(
      config.instanceId,
      name: config.instanceName.isNotEmpty ? config.instanceName : config.networkName,
      // 磁贴冷启动要靠这份 TOML 自己拉起核心
      toml: toml,
    );
    notifyListeners();
    return true;
  }

  /// 停止当前网络。
  Future<void> stop() async {
    final running = _running;
    if (running == null) return;
    _busy = true;
    notifyListeners();

    _monitor.stop();
    await _client.stopVpn();
    await _client.deleteInstance(
      running.instanceName.isNotEmpty ? running.instanceName : running.networkName,
    );

    _running = null;
    _startedAt = null;
    _vpnRunning = false;
    _busy = false;
    _peers = const [];
    _traffic = TrafficSample.zero;
    _node = NodeInfo.empty;
    _lastNotifPush = null;
    await _store?.setLastRunningId(null);
    notifyListeners();
  }

  /// 从原生侧读 VPN 真实状态，不靠本地猜测。
  Future<void> refreshVpnState() async {
    final alive = await _client.isVpnRunning();
    if (alive != _vpnRunning) {
      _vpnRunning = alive;
      notifyListeners();
    }
  }

  // ---- 配置增删改 ----

  Future<void> addConfig(NetworkConfig config) async {
    _configs = [..._configs, config];
    await _store?.save(_configs);
    await _publishLaunchConfig();
    notifyListeners();
  }

  Future<void> updateConfig(NetworkConfig config) async {
    _configs = [
      for (final c in _configs) c.instanceId == config.instanceId ? config : c,
    ];
    // 正在跑的实例同步更新引用，否则界面显示旧参数
    if (_running?.instanceId == config.instanceId) {
      _running = config;
    }
    await _store?.save(_configs);
    await _publishLaunchConfig();
    notifyListeners();
  }

  Future<void> deleteConfig(NetworkConfig config) async {
    // 删之前先停，否则会留下一个孤儿实例
    if (_running?.instanceId == config.instanceId) {
      await stop();
    }
    _configs = _configs.where((c) => c.instanceId != config.instanceId).toList();
    await _store?.save(_configs);
    await _publishLaunchConfig();
    notifyListeners();
  }

  /// 按给定顺序替换配置列表。持久层存的顺序就是显示顺序，所以要落库。
  Future<void> applyOrder(List<NetworkConfig> ordered) async {
    _configs = [...ordered];
    await _store?.save(_configs);
    // 排序会改变"第一份配置"是谁，磁贴的兜底候选要跟着变
    await _publishLaunchConfig();
    notifyListeners();
  }

  /// 供界面显示一次性错误（导入未实现之类）。
  void setError(String? message) {
    _error = message;
    notifyListeners();
  }

  Future<void> duplicateConfig(NetworkConfig config) async {
    final copy = NetworkConfig.fromJson({
      ...config.toJson(),
      'instanceId': ConfigStore.newId(),
      'instanceName': '${config.displayName} 副本',
    });
    await addConfig(copy);
  }
}
