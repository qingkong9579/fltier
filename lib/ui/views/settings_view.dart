import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../core/settings_store.dart';
import '../icons/app_glyphs.dart';

/// 设置页。
///
/// 结构照 FlClash 的 Tools/设置：
/// - **分组卡**：每个分组是一张 Card，组内用 ListRow，行间自动缩进分隔
/// - **分段控件**：主题模式这类三分选择用 `SegmentedControl`，不用下拉框
/// - **开关行**：开关放在 trailing，与标题同一行
/// - **右侧箭头**：进入二级页的行用 chevronForward 结尾
///
/// 分组顺序按使用频率排：连接 → 外观 → 核心 → 关于。
class SettingsView extends StatelessWidget {
  const SettingsView({
    super.key,
    required this.settings,
    this.onOpenConfigServer,
    this.onOpenTheme,
    this.onOpenAbout,
  });

  /// 设置存储。为 null 时所有开关显示默认值但不写入（载入未完成）。
  final SettingsStore? settings;

  final VoidCallback? onOpenConfigServer;
  final VoidCallback? onOpenTheme;
  final VoidCallback? onOpenAbout;

  @override
  Widget build(BuildContext context) {
    final s = settings;
    return ListView(
      padding: EdgeInsets.fromLTRB(0, context.contentTopPadding, 0, 140),
      children: [
        _GroupHeader(title: '连接'),
        _Group(
          children: [
            _ChevronRow(
              glyph: AppGlyphs.cloudSync,
              title: '配置服务器',
              subtitle: '远程下发网络配置',
              onTap: onOpenConfigServer,
            ),
            _SwitchRow(
              glyph: AppGlyphs.vpn,
              title: '开机自动连接',
              subtitle: '启动应用后自动恢复上次的网络',
              value: s?.autoConnect ?? false,
              onChanged: (v) => s?.setAutoConnect(v),
            ),
          ],
        ),
        const ListSectionGap(),
        _GroupHeader(title: '外观'),
        _Group(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      GlyphIcon(
                        AppGlyphs.palette,
                        size: 20,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 12),
                      Text('主题模式', style: AppTextStyle.body.of(context)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SegmentedControl<int>(
                    segments: const [(0, '跟随系统'), (1, '浅色'), (2, '深色')],
                    value: s?.darkMode ?? 0,
                    onChanged: (v) => s?.setDarkMode(v),
                    stretches: true,
                    size: TonalButtonSize.section,
                  ),
                ],
              ),
            ),
            _Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      GlyphIcon(
                        AppGlyphs.language,
                        size: 20,
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 12),
                      Text('语言', style: AppTextStyle.body.of(context)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SegmentedControl<int>(
                    segments: const [(0, '跟随系统'), (1, '中文'), (2, 'English')],
                    value: s?.language ?? 0,
                    onChanged: (v) => s?.setLanguage(v),
                    stretches: true,
                    size: TonalButtonSize.section,
                  ),
                ],
              ),
            ),
            _Divider(),
            // 液态玻璃：三级模式，作为外观下的二级菜单。
            // 副标题直接显示当前档位，不点进去也知道现在是什么。
            _ChevronRow(
              glyph: AppGlyphs.liquidGlass,
              title: '液态玻璃',
              subtitle: (s?.liquidGlass ?? LiquidGlassSetting.initial).label,
              onTap: onOpenTheme,
            ),
            _Divider(),
            _SwitchRow(
              glyph: AppGlyphs.pureBlack,
              title: '纯黑模式',
              subtitle: '深色主题使用纯黑底，适合 OLED 屏',
              value: s?.pureBlack ?? false,
              onChanged: (v) => s?.setPureBlack(v),
            ),
          ],
        ),
        const ListSectionGap(),
        _GroupHeader(title: '核心'),
        _Group(
          children: [
            _ChevronRow(
              glyph: AppGlyphs.speed,
              title: 'UDP 前向纠错',
              subtitle: '弱网加速 · 实验性',
              onTap: () {},
            ),
            _Divider(),
            _ChevronRow(
              glyph: AppGlyphs.dns,
              title: 'Magic DNS',
              subtitle: '静态记录 0 条',
              onTap: () {},
            ),
          ],
        ),
        const ListSectionGap(),
        _GroupHeader(title: '关于'),
        _Group(
          children: [
            _ChevronRow(
              glyph: AppGlyphs.info,
              title: '版本与致谢',
              subtitle: '核心 2.7.1 · GPL-3.0',
              onTap: onOpenAbout,
            ),
          ],
        ),
        const SizedBox(height: 20),
        Center(
          child: Text(
            'FlTier 1.0.0',
            style: AppTextStyle.caption1.of(context).copyWith(
                  color: Theme.of(context)
                      .colorScheme
                      .onSurfaceVariant
                      .withValues(alpha: 0.6),
                ),
          ),
        ),
      ],
    );
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return ListHeader(title: title, atTop: true);
  }
}

/// 一组设置项：一张卡内多行。
class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Card(
        padding: EdgeInsets.zero,
        child: Column(children: children),
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 48),
      child: Container(
        height: 0.5,
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08),
      ),
    );
  }
}

/// 带图标和右箭头的行，点击进二级页。
class _ChevronRow extends StatelessWidget {
  const _ChevronRow({
    required this.glyph,
    required this.title,
    this.subtitle,
    this.onTap,
  });

  final Glyph glyph;
  final String title;
  final String? subtitle;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: ListRow(
        leading: GlyphIcon(glyph, size: 20, color: scheme.onSurfaceVariant),
        title: Text(title, style: AppTextStyle.body.of(context)),
        subtitle: subtitle == null
            ? null
            : Text(
                subtitle!,
                style: AppTextStyle.footnote.of(context).copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
        trailing: GlyphIcon(
          AppGlyphs.chevronForward,
          size: 16,
          color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.glyph,
    required this.title,
    this.subtitle,
    required this.value,
    this.onChanged,
  });

  final Glyph glyph;
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListRow(
      leading: GlyphIcon(glyph, size: 20, color: scheme.onSurfaceVariant),
      title: Text(title, style: AppTextStyle.body.of(context)),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle!,
              style: AppTextStyle.footnote.of(context).copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
      trailing: Switch(value: value, onChanged: onChanged),
    );
  }
}
