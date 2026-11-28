import 'dart:async';

import 'package:flutter/services.dart';

/// EasyTier 核心的 Dart 侧入口。
///
/// 原生侧（`EasyTierBridge.kt`）只做转发，返回值统一是
/// `{ok: bool, error?: String, json?: String}`，所以这里不需要异常来表达
/// "配置非法"这类预期内的失败——那会让调用方到处写 try。
class CoreClient {
  CoreClient._();

  static final instance = CoreClient._();

  static const _channel = MethodChannel('top.sfunction.tier/core');
  static const _events = EventChannel('top.sfunction.tier/events');

  /// 配置服务器推送的事件（远程下发的网络变更）。
  Stream<String>? _configServerEvents;
  Stream<String> get configServerEvents =>
      _configServerEvents ??= _events.receiveBroadcastStream().map((e) => e as String);

  Future<CoreResult> _invoke(String method, [Map<String, dynamic>? args]) async {
    final raw = await _channel.invokeMapMethod<String, dynamic>(method, args);
    if (raw == null) return const CoreResult(ok: false, error: 'null response');
    return CoreResult(
      ok: raw['ok'] == true,
      error: raw['error'] as String?,
      json: raw['json'] as String?,
    );
  }

  /// 校验 TOML，不启动实例。
  Future<CoreResult> parseConfig(String toml) =>
      _invoke('parseConfig', {'config': toml});

  /// 用 TOML 启动网络实例。
  Future<CoreResult> runNetwork(String toml) =>
      _invoke('runNetwork', {'config': toml});

  Future<CoreResult> setTunFd(String instanceName, int fd) =>
      _invoke('setTunFd', {'instanceName': instanceName, 'fd': fd});

  Future<CoreResult> deleteInstance(String instanceName) =>
      _invoke('deleteInstance', {'instanceName': instanceName});

  /// 只保留指定实例，其余全部停止。
  Future<CoreResult> retainSingle(String instanceName) =>
      _invoke('retainSingle', {'instanceName': instanceName});

  Future<CoreResult> stopAll() => _invoke('stopAll');

  /// 运行中网络的完整信息（JSON 字符串）。
  Future<CoreResult> collectInfos({int maxLength = 1 << 20}) =>
      _invoke('collectInfos', {'maxLength': maxLength});

  Future<CoreResult> listInstances() => _invoke('listInstances');

  /// 取走磁贴留下的待办动作（start / stop），没有则返回 null。
  ///
  /// 磁贴本身不启停任何东西，只写这一条动作，由这里消费后走正常的
  /// start()/stop()，保证只有一条启动路径。
  Future<String?> consumeTileAction() async {
    final res = await _invoke('consumeTileAction');
    if (!res.ok) return null;
    final v = res.json;
    return (v == null || v.isEmpty) ? null : v;
  }

  /// 把当前统计推给前台服务，用于刷新系统通知。
  ///
  /// 复用 Flutter 已解析好的数据，避免原生侧再轮询一遍 collectNetworkInfos。
  Future<CoreResult> pushStats({
    required String ip,
    required int peers,
    required int direct,
    required double upBps,
    required double downBps,
    required int uptimeSec,
  }) =>
      _invoke('pushStats', {
        'ip': ip,
        'peers': peers,
        'direct': direct,
        'upBps': upBps,
        'downBps': downBps,
        'uptimeSec': uptimeSec,
      });

  Future<CoreResult> callJsonRpc(
    String serviceName,
    String methodName,
    String payload, {
    String? domainName,
  }) =>
      _invoke('callJsonRpc', {
        'serviceName': serviceName,
        'methodName': methodName,
        'domainName': domainName,
        'payload': payload,
      });

  Future<CoreResult> startConfigServer({
    required String url,
    String? hostname,
    required String machineId,
    bool secureMode = false,
  }) =>
      _invoke('startConfigServer', {
        'url': url,
        'hostname': hostname,
        'machineId': machineId,
        'secureMode': secureMode,
      });

  Future<CoreResult> stopConfigServer() => _invoke('stopConfigServer');

  Future<CoreResult> isConfigServerConnected() => _invoke('isConfigServerConnected');

  Future<CoreResult> lastError() => _invoke('lastError');

  // ---- VPN 服务 ----

  /// 请求系统 VPN 授权。返回 ok=true 表示已授权，可直接 [startVpn]。
  Future<CoreResult> prepareVpn() => _invoke('prepareVpn');

  /// 启动 VPN 前台服务：原生侧 establish TUN 后把 fd 交给核心。
  Future<CoreResult> startVpn({
    required String instanceName,
    required String ipv4Address,
    List<String> proxyCidrs = const [],
  }) =>
      _invoke('startVpn', {
        'instanceName': instanceName,
        'ipv4Address': ipv4Address,
        'proxyCidrs': proxyCidrs,
      });

  Future<CoreResult> stopVpn() => _invoke('stopVpn');

  Future<bool> isVpnRunning() async {
    final raw = await _channel.invokeMapMethod<String, dynamic>('isVpnRunning');
    return raw?['running'] == true;
  }
}

class CoreResult {
  const CoreResult({required this.ok, this.error, this.json});

  final bool ok;
  final String? error;
  final String? json;

  @override
  String toString() => 'CoreResult(ok: $ok, error: $error)';
}
