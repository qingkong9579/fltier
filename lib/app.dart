import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import 'core/settings_store.dart';
import 'ui/app_localizations.dart';
import 'ui/l10n.dart';
import 'ui/home.dart';

/// FlTier —— 基于 FlClash 的 Flutter + prism_ui 技术栈重建的 EasyTier 客户端。
///
/// 许可证提示：本工程依赖 prism_ui（GPL-3.0），因此整体以 GPL-3.0 分发。
///
/// 主题来自 `ColorScheme.fromSeed`：FlClash 正是用同一个种子色生成整套
/// 明暗配色与 elevated 变体，所以主色只给一个种子，其余层次会自动成立。
class EasyTierApp extends StatefulWidget {
  const EasyTierApp({super.key});

  /// FlClash 默认主色（`common/constant.dart` 的 `defaultPrimaryColor`）。
  static const seedColor = Color(0xFF007AFF);

  @override
  State<EasyTierApp> createState() => _EasyTierAppState();
}

class _EasyTierAppState extends State<EasyTierApp> {
  /// 应用级设置在启动时载入；未就绪前用系统主题，避免闪一下再切。
  SettingsStore? _settings;

  @override
  void initState() {
    super.initState();
    SettingsStore.open().then((s) {
      if (!mounted) return;
      setState(() => _settings = s);
      s.addListener(_onSettingsChanged);
    });
  }

  @override
  void dispose() {
    _settings?.removeListener(_onSettingsChanged);
    _settings?.dispose();
    super.dispose();
  }

  void _onSettingsChanged() => setState(() {});

  /// 把设置里的档位翻译成 prism 需要的质量值。
  LiquidGlassQuality? get _liquidGlassQuality {
    final s = _settings;
    if (s == null || !s.glassSupported) return null;
    return switch (s.liquidGlass) {
      LiquidGlassSetting.none => null,
      LiquidGlassSetting.standard => LiquidGlassQuality.standard,
      LiquidGlassSetting.ultra => LiquidGlassQuality.ultra,
    };
  }

  late final ThemeData _light = ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: EasyTierApp.seedColor,
      brightness: Brightness.light,
    ),
  );

  /// 深色主题。纯黑模式开启时把 surface 压到纯黑。
  ///
  /// 缓存而不是每次 build 现算：`ColorScheme.fromSeed` 会跑一遍材质配色
  /// 算法，每帧重建既浪费又会让下游的 `Theme` 判定为"变了"而整棵重建。
  late final ThemeData _darkNormal = ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: EasyTierApp.seedColor,
      brightness: Brightness.dark,
    ),
  );

  late final ThemeData _darkPureBlack = ThemeData(
    colorScheme: ColorScheme.fromSeed(
      seedColor: EasyTierApp.seedColor,
      brightness: Brightness.dark,
    ).copyWith(
      surface: const Color(0xFF000000),
      surfaceContainerLowest: const Color(0xFF000000),
    ),
  );

  ThemeData get _dark =>
      _settings?.pureBlack == true ? _darkPureBlack : _darkNormal;

  @override
  Widget build(BuildContext context) {
    return PrismApp(
      title: 'EasyTier',
      theme: _light,
      darkTheme: _dark,
      // 主题模式由设置页驱动；未载入时跟随系统
      themeMode: switch (_settings?.themeMode ?? AppThemeMode.system) {
        AppThemeMode.light => ThemeMode.light,
        AppThemeMode.dark => ThemeMode.dark,
        AppThemeMode.system => ThemeMode.system,
      },
      // 玻璃胶囊的档位由设置页决定。
      //
      // 只有在设备支持时才真正启用：着色器要 GPU，在软件渲染环境开启会
      // 整屏崩溃（"Invalid image dimensions"），且会污染 GPU 状态。
      // GlassSupport 判定不支持时无论用户选什么都回落到实色胶囊。
      liquidGlass: _liquidGlassQuality,
      // prism 的 AppBar / ScaffoldBar 都靠 ViewScope 判断「手机还是桌面」，
      // 没有它会在断言处直接崩。FlClash 是在 AppViewScope 里按宽度实时算的，
      // 这里用 LayoutBuilder 做同样的事：宽度 < 600 视为手机。
      builder: (context, child) => LayoutBuilder(
        builder: (context, constraints) => ViewScope(
          size: Size(constraints.maxWidth, constraints.maxHeight),
          isMobile: constraints.maxWidth < 600,
          child: child!,
        ),
      ),
      // **必须注册**：prism 的浮层组约会取 UiLocalizations（比如关闭按钮的
      // 无障碍文案）。缺了它断言失败、异常被手势回调吞掉，浮层完全不出现，
      // 且没有任何报错——这个坑实测花了两轮才定位到。
      // 语言由设置驱动；null 表示跟随系统
      locale: _settings?.locale,
      supportedLocales: AppStrings.supportedLocales,
      localizationsDelegates: const [
        ...AppStrings.localizationsDelegates,
        AppUiLocalizations.delegate,
        DefaultWidgetsLocalizations.delegate,
      ],
      home: HomePage(settings: _settings),
    );
  }
}
