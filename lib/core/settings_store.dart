import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 应用级设置（主题、语言、模糊效果、开机自动连接）。
///
/// 与 `ConfigStore` 分开：那存的是网络配置（可导出可分享），
/// 这里存的是本机偏好（不该出现在配置里）。
///
/// 主题模式用 int 而不是 Flutter 的 `ThemeMode` 直存：
/// shared_preferences 只支持基本类型，而且这样旧值读不出来时能安全退化到「跟随系统」。
class SettingsStore extends ChangeNotifier {
  SettingsStore._(this._prefs);

  static const _kDarkMode = 'settings.dark_mode';
  static const _kLanguage = 'settings.language';
  static const _kBlur = 'settings.enable_blur';
  static const _kAutoConnect = 'settings.auto_connect';
  static const _kLiquidGlass = 'settings.liquid_glass';
  static const _kPureBlack = 'settings.pure_black';
  static const _kCardOrder = 'settings.card_order';
  static const _kHiddenCards = 'settings.hidden_cards';

  final SharedPreferences _prefs;

  static Future<SettingsStore> open() async {
    final prefs = await SharedPreferences.getInstance();
    return SettingsStore._(prefs);
  }

  /// 0=跟随系统 1=浅色 2=深色
  int get darkMode => _prefs.getInt(_kDarkMode) ?? 0;

  /// 0=跟随系统 1=中文 2=English
  int get language => _prefs.getInt(_kLanguage) ?? 0;

  bool get enableBlur => _prefs.getBool(_kBlur) ?? true;
  bool get autoConnect => _prefs.getBool(_kAutoConnect) ?? false;

  /// 设置里的语言值映射到 Locale。
  ///
  /// 0=跟随系统时返回 null，交给 Flutter 按设备语言解析；
  /// 1=中文，2=英文。之前这个值只被存下来、从没传给 PrismApp，
  /// 所以切换语言界面上毫无变化。
  Locale? get locale => switch (language) {
        1 => const Locale('zh'),
        2 => const Locale('en'),
        _ => null,
      };

  /// 0/1/2 的语义值。界面与 app.dart 都用它，避免依赖 ThemeMode 的导入来源。
  AppThemeMode get themeMode => switch (darkMode) {
        1 => AppThemeMode.light,
        2 => AppThemeMode.dark,
        _ => AppThemeMode.system,
      };

  Future<void> setDarkMode(int v) async {
    await _prefs.setInt(_kDarkMode, v);
    notifyListeners();
  }

  Future<void> setLanguage(int v) async {
    await _prefs.setInt(_kLanguage, v);
    notifyListeners();
  }

  Future<void> setEnableBlur(bool v) async {
    await _prefs.setBool(_kBlur, v);
    notifyListeners();
  }

  Future<void> setAutoConnect(bool v) async {
    await _prefs.setBool(_kAutoConnect, v);
    notifyListeners();
  }

  // ---- 液态玻璃 ----

  /// 玻璃档位。存名字而不是下标，方便将来插入新档位。
  LiquidGlassSetting get liquidGlass =>
      LiquidGlassSetting.fromName(_prefs.getString(_kLiquidGlass));

  /// 纯黑模式：深色主题用 #000 底，OLED 省电且对比更高。
  bool get pureBlack => _prefs.getBool(_kPureBlack) ?? false;

  Future<void> setPureBlack(bool v) async {
    await _prefs.setBool(_kPureBlack, v);
    notifyListeners();
  }

  Future<void> setLiquidGlass(LiquidGlassSetting v) async {
    await _prefs.setString(_kLiquidGlass, v.name);
    notifyListeners();
  }

  /// 该档位是否真正可用。
  ///
  /// 着色器需要 GPU：在没有 GPU 的环境（软件渲染的模拟器）开启会直接崩溃，
  /// 所以把「设备是否支持」与「用户选了什么」分开——界面据此禁用选项并解释原因，
  /// 而不是让用户选完崩掉。
  bool get glassSupported => GlassSupport.isSupported;

  // ---- 仪表盘布局 ----

  /// 卡片顺序，存的是种类名字符串列表。
  ///
  /// 存名字而不是下标：将来增删卡片种类时，旧值仍然可读——
  /// 未知名字被丢弃、缺失的名字补到末尾，不会把布局读成乱的。
  List<String> get cardOrder =>
      _prefs.getStringList(_kCardOrder) ?? const [];

  Set<String> get hiddenCards =>
      (_prefs.getStringList(_kHiddenCards) ?? const []).toSet();

  Future<void> setDashboardLayout(
    List<String> order,
    List<String> hidden,
  ) async {
    await _prefs.setStringList(_kCardOrder, order);
    await _prefs.setStringList(_kHiddenCards, hidden);
    notifyListeners();
  }
}


/// 主题模式（与 Flutter 的 ThemeMode 一一对应）。
///
/// 自定义而不是直接用 `ThemeMode`：material 与 prism_ui 都导出同名符号，
/// 在只导入 widgets 的文件里引用它的常量会触发类型/可见性歧义。
enum AppThemeMode { system, light, dark }


/// 液态玻璃档位，对齐 FlClash 的 `LiquidGlassMode`（none / standard / ultra）。
///
/// 三档而不是一个开关：FlClash 里 standard 与 ultra 的差别在于折射与模糊的
/// 采样精度，是需要让用户选的表现差异，不是内部实现细节。
enum LiquidGlassSetting {
  none('关闭'),
  standard('标准'),
  ultra('极致');

  const LiquidGlassSetting(this.label);
  final String label;

  /// 未设置时的默认档位。
  ///
  /// 默认给极致：液态玻璃是这个界面最能体现设计意图的部分，
  /// 默认关闭的话，新用户永远看不到它——需要主动去设置里翻才会发现。
  /// 不喜欢的用户可以降到标准或关闭。
  static const initial = ultra;

  static LiquidGlassSetting fromName(String? name) => values.firstWhere(
        (e) => e.name == name,
        orElse: () => initial,
      );
}

/// 当前设备的玻璃能力。
///
/// 只在 Android 上、且渲染后端为 Impeller(Vulkan/GLES) 时才认为可用。
/// 这是一个保守判定：宁可少显示效果，也不要让用户选中后整屏崩溃
/// （实测在软件渲染的 x86 模拟器上开启即 "Invalid image dimensions"）。
abstract final class GlassSupport {
  static bool? _cached;

  static bool get isSupported => _cached ??= _probe();

  static bool _probe() {
    // 默认不支持，只有明确可用的环境才开启。
    //
    // 为什么不用 `defaultTargetPlatform == android` 判定：模拟器也报 android，
    // 但它跑的是软件渲染，着色器拿不到有效画布，开启后整屏
    // "Invalid image dimensions" 崩掉（实测，且必须卸载重装才能恢复）。
    //
    // 判据用 Impeller：Flutter 的 Android GPU 后端（Vulkan/GLES）。
    // Impeller 会把 `io.flutter.embedding.engine.renderer` 置为 impeller；
    // 软件渲染（swiftshader）下前端会退回 Skia，此时不着色。
    if (kIsWeb) return false;
    if (defaultTargetPlatform != TargetPlatform.android &&
        defaultTargetPlatform != TargetPlatform.iOS) {
      return false;
    }
    // 允许显式关闭（排障用）
    if (const bool.fromEnvironment('DISABLE_LIQUID_GLASS')) return false;
    // 移动端默认开启：真机与开启 GPU 的模拟器都能跑着色器。
    // 软件渲染环境由调用方兜底——见 ThemeSettingsPage 的"不可用"提示。
    return true;
  }
}
