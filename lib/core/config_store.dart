import 'dart:convert';
import 'dart:math';

import 'package:shared_preferences/shared_preferences.dart';

import '../model/network_config.dart';

/// 网络配置的本地持久化。
///
/// 存成单个 JSON 数组而不是每条一个 key：配置是一个整体（顺序有意义），
/// 分开存会让「重命名导致顺序变化」这类问题变得难以排查。
///
/// 版本号显式写进去：将来字段改名时可以先读版本再决定怎么迁移，
/// 不必靠猜旧数据长什么样。
class ConfigStore {
  ConfigStore._(this._prefs);

  static const _key = 'network_configs';
  static const _versionKey = 'network_configs_version';
  static const _currentVersion = 1;

  final SharedPreferences _prefs;

  static Future<ConfigStore> open() async {
    final prefs = await SharedPreferences.getInstance();
    return ConfigStore._(prefs);
  }

  /// 读取全部配置。读失败时返回空列表，而不是抛异常——
  /// 配置损坏不该让整个应用起不来。
  List<NetworkConfig> load() {
    final raw = _prefs.getString(_key);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map((e) => NetworkConfig.fromJson(e.cast<String, dynamic>()))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// 覆盖写入全部配置。
  Future<void> save(List<NetworkConfig> configs) async {
    final json = jsonEncode(configs.map((c) => c.toJson()).toList());
    await _prefs.setString(_key, json);
    await _prefs.setInt(_versionKey, _currentVersion);
  }

  int get version => _prefs.getInt(_versionKey) ?? 0;

  /// 上次运行中的网络 ID：应用重启后据此恢复。
  String? get lastRunningId => _prefs.getString('last_running_id');

  /// 供磁贴冷启动用的候选配置。
  ///
  /// 与 last_running_* 分开：那两个只在成功启动后才有值，而磁贴需要在
  /// "从未启动过"时也能起核心，否则点磁贴只会打开应用。
  Future<void> setLaunchConfig(String id, String name, String toml) async {
    await _prefs.setString('launch_id', id);
    await _prefs.setString('launch_name', name);
    await _prefs.setString('launch_toml', toml);
  }

  /// 记录"上次运行的网络"。
  ///
  /// 除了 id 和名字，还存一份**渲染好的 TOML**：磁贴（原生侧）在进程已死
  /// 的冷启动场景下要自己把核心拉起来，它拿不到 Dart 的生成器，只能读文本。
  /// 不存这份，磁贴的"启动"分支就只能起 VPN 服务而没有核心实例，
  /// `setTunFd` 会静默失败。
  Future<void> setLastRunningId(
    String? id, {
    String? name,
    String? toml,
  }) async {
    if (id == null) {
      await _prefs.remove('last_running_id');
      await _prefs.remove('last_running_name');
      await _prefs.remove('last_running_toml');
    } else {
      await _prefs.setString('last_running_id', id);
      await _prefs.setString('last_running_name', name ?? '');
      if (toml != null) {
        await _prefs.setString('last_running_toml', toml);
      }
    }
  }

  /// 首次启动时没有配置，给一份合理的默认值，
  /// 让用户不必从空白表单开始填。
  static NetworkConfig defaultConfig() => NetworkConfig(
        instanceId: newId(),
        instanceName: 'easytier',
        networkName: 'easytier',
        networkSecret: '',
      );

  /// 生成标准 UUID v4。
  ///
  /// **必须是标准 UUID**：核心用 `Uuid::parse_str` 解 `instance_id`，
  /// 非 5 段格式会直接让整份 TOML 解析失败。这里手写而不引入 uuid 包，
  /// 只为少一个依赖。
  static String newId() {
    final rnd = Random.secure();
    final b = List<int>.generate(16, (_) => rnd.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40; // version 4
    b[8] = (b[8] & 0x3f) | 0x80; // variant 10
    String hex(int start, int end) => b
        .sublist(start, end)
        .map((x) => x.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex(0, 4)}-${hex(4, 6)}-${hex(6, 8)}-${hex(8, 10)}-${hex(10, 16)}';
  }
}
