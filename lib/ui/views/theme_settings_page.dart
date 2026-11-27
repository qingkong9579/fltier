import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../core/settings_store.dart';
import '../icons/app_glyphs.dart';

/// 区块之间的固定间距。
///
/// FlClash 的主题页用同一个常量串起所有区块（`infoSectionSpacing`），
/// 并且**不给区块加独立的分组标题**——标题就在卡片里当第一行。
/// 之前这里用了 `ListHeader` + `ListSectionGap`：ListHeader 自带一份上内边距，
/// ListSectionGap 的高度又正好等于那份内边距，叠加后间距翻倍，页面被撑得很散。
const _sectionGap = 12.0;

/// 主题设置页。
///
/// 结构照 FlClash 的 `views/theme.dart`：
/// - 每个设置项是一张卡，卡内首行是「图标 + 标题」
/// - 区块之间只用一段固定间距，不叠分组标题
/// - 液态玻璃三档，每档带预览块
class ThemeSettingsPage extends StatefulWidget {
  const ThemeSettingsPage({super.key, required this.settings});

  final SettingsStore? settings;

  @override
  State<ThemeSettingsPage> createState() => _ThemeSettingsPageState();
}

class _ThemeSettingsPageState extends State<ThemeSettingsPage> {
  final _barListenable = ChangeNotifier();
  final _loading = ValueNotifier(false);

  @override
  void dispose() {
    _barListenable.dispose();
    _loading.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.settings;
    final scheme = Theme.of(context).colorScheme;
    final supported = s?.glassSupported ?? false;

    return PrismScaffold(
      bar: ScaffoldBar(
        isCompact: false,
        listenable: _barListenable,
        loading: _loading,
        builder: (context) => const AppBar(
          title: Text('主题'),
          centerTitle: true,
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          context.contentTopPadding,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          // 主题模式
          _SectionCard(
            glyph: AppGlyphs.sun,
            title: '主题模式',
            child: SegmentedControl<int>(
              segments: const [
                (0, '跟随系统'),
                (1, '浅色'),
                (2, '深色'),
              ],
              value: s?.darkMode ?? 0,
              onChanged: (v) => s?.setDarkMode(v),
              stretches: true,
              size: TonalButtonSize.section,
            ),
          ),
          const SizedBox(height: _sectionGap),

          // 液态玻璃（三档 + 预览）
          _SectionCard(
            glyph: AppGlyphs.liquidGlass,
            title: '液态玻璃',
            // 可用性放在标题行右侧，与标题同一基线
            trailing: Text(
              supported ? '' : '不可用',
              style: AppTextStyle.caption2.of(context).copyWith(
                    color: supported ? scheme.onSurfaceVariant : scheme.error,
                  ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    for (final mode in LiquidGlassSetting.values) ...[
                      Expanded(
                        child: _GlassOption(
                          mode: mode,
                          selected: mode == s?.liquidGlass,
                          enabled: supported,
                          onTap: () => s?.setLiquidGlass(mode),
                        ),
                      ),
                      if (mode != LiquidGlassSetting.values.last)
                        const SizedBox(width: 8),
                    ],
                  ],
                ),
                if (!supported) ...[
                  const SizedBox(height: 10),
                  Text(
                    '当前渲染环境不支持液态玻璃：该效果需要 GPU 着色器，'
                    '软件渲染下会失败。真机上可正常使用。',
                    style: AppTextStyle.caption2.of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: _sectionGap),

          // 纯黑模式
          Card(
            padding: EdgeInsets.zero,
            child: ListRow(
              leading: GlyphIcon(
                AppGlyphs.pureBlack,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
              title: const Text('纯黑模式'),
              subtitle: Text(
                '深色主题使用纯黑底，适合 OLED 屏',
                style: AppTextStyle.footnote.of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
              trailing: Switch(
                value: s?.pureBlack ?? false,
                onChanged: (v) => s?.setPureBlack(v),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 统一区块：卡内首行「图标 + 标题（+ 右侧说明）」，下面接内容。
///
/// 用卡片内标题而不是外置分组标题：外置标题会引入额外一段上下留白，
/// 在一页只有三四个区块时显得很空。
class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.glyph,
    required this.title,
    required this.child,
    this.trailing,
  });

  final Glyph glyph;
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              GlyphIcon(glyph, size: 20, color: scheme.onSurfaceVariant),
              const SizedBox(width: 12),
              Text(title, style: AppTextStyle.body.of(context)),
              const Spacer(),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

/// 单个玻璃档位：上方预览块，下方档名。
class _GlassOption extends StatelessWidget {
  const _GlassOption({
    required this.mode,
    required this.selected,
    required this.enabled,
    required this.onTap,
  });

  final LiquidGlassSetting mode;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = selected ? scheme.primary : scheme.onSurfaceVariant;

    return GestureDetector(
      onTap: enabled ? onTap : null,
      behavior: HitTestBehavior.opaque,
      child: Opacity(
        opacity: enabled ? 1 : 0.45,
        child: Column(
          children: [
            // 预览块固定高度，选中态用"描边+底色"表达，不改尺寸——
            // 之前用 border 加在容器上，选中项会比邻项宽 3px（边框占位），
            // 三档宽度不一致，看着很别扭。
            Container(
              height: 56,
              decoration: BoxDecoration(
                color: selected
                    ? scheme.primary.withValues(alpha: 0.10)
                    : SurfaceLevel.block.colorOf(scheme),
                borderRadius: BorderRadius.circular(AppCorner.md),
                // 描边画在内侧，不占外部尺寸
                border: Border.all(
                  color: selected ? scheme.primary : const Color(0x00000000),
                  width: 1.5,
                ),
              ),
              padding: const EdgeInsets.all(6),
              child: _GlassPreview(mode: mode, accent: accent),
            ),
            const SizedBox(height: 6),
            Text(
              mode.label,
              style: AppTextStyle.caption1.of(context).copyWith(
                    color: accent,
                    fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 预览：色块背景上叠一枚半透明胶囊，档位越高越透。
class _GlassPreview extends StatelessWidget {
  const _GlassPreview({required this.mode, required this.accent});

  final LiquidGlassSetting mode;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final capsuleAlpha = switch (mode) {
      LiquidGlassSetting.none => 1.0,
      LiquidGlassSetting.standard => 0.62,
      LiquidGlassSetting.ultra => 0.38,
    };
    final showShine = mode != LiquidGlassSetting.none;

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppCorner.xs),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // 背景色块，模拟内容透过玻璃
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    scheme.primary.withValues(alpha: 0.34),
                    scheme.tertiary.withValues(alpha: 0.26),
                    scheme.primary.withValues(alpha: 0.14),
                  ],
                ),
              ),
            ),
          ),
          // 玻璃胶囊
          FractionallySizedBox(
            widthFactor: 0.86,
            heightFactor: 0.5,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surface.withValues(alpha: capsuleAlpha),
                borderRadius: BorderRadius.circular(AppCorner.full),
                border: showShine
                    ? Border.all(
                        color: scheme.onSurface.withValues(alpha: 0.24),
                        width: 0.8,
                      )
                    : null,
                gradient: showShine
                    ? LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          scheme.surface
                              .withValues(alpha: (capsuleAlpha + 0.16).clamp(0, 1)),
                          scheme.surface
                              .withValues(alpha: (capsuleAlpha - 0.10).clamp(0, 1)),
                        ],
                      )
                    : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
