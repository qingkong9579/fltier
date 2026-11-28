import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../l10n.dart';

import '../icons/app_glyphs.dart';
import '../../model/network_config.dart';

/// 配置排序面板。
///
/// 结构照 FlClash 的 `ReorderableProfilesSheet`，但把操作放到**底部**：
/// 顶部只有标题，底部是「取消 / 保存」两个文字按钮，用 `AlertActions`
/// 排布（与 iOS 表单一致：取消在左、确认在右且填充）。
///
/// FlClash 的原始实现把这个分支挂在 `SheetType.formSheet` 上
/// （`form.pop?.atFoot`），只有表单类 sheet 才把确认键移到底部。
/// 排序面板本质上就是一次表单提交——顺序改了要点保存才生效，
/// 所以这里按表单处理，而不是顶栏放一个对勾了事。
///
/// 中途退出不保存：这是排序，误触退出应该保持原样。
class SortNetworksSheet extends StatefulWidget {
  const SortNetworksSheet({
    super.key,
    required this.configs,
    required this.onReorder,
  });

  final List<NetworkConfig> configs;

  /// 确认时一次性提交最终顺序。
  final void Function(List<NetworkConfig> ordered) onReorder;

  @override
  State<SortNetworksSheet> createState() => _SortNetworksSheetState();
}

class _SortNetworksSheetState extends State<SortNetworksSheet> {
  late final List<NetworkConfig> _items = [...widget.configs];
  final _barListenable = ChangeNotifier();
  final _loading = ValueNotifier(false);

  @override
  void dispose() {
    _barListenable.dispose();
    _loading.dispose();
    super.dispose();
  }

  void _confirm() {
    widget.onReorder(_items);
    Navigator.of(context).pop();
  }

  Widget _buildItem(BuildContext context, int index) {
    final c = _items[index];
    final scheme = Theme.of(context).colorScheme;
    return Card(
      padding: EdgeInsets.zero,
      child: ListRow(
        leading: GlyphIcon(
          AppGlyphs.profiles,
          size: 20,
          color: scheme.onSurfaceVariant,
        ),
        title: Text(c.displayName),
        subtitle: Text(
          c.networkName,
          style: AppTextStyle.footnote.of(context).copyWith(
                color: scheme.onSurfaceVariant,
              ),
        ),
        trailing: GlyphIcon(
          AppGlyphs.dragHandle,
          size: 18,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PrismScaffold(
      bar: ScaffoldBar(
        isCompact: false,
        listenable: _barListenable,
        loading: _loading,
        builder: (context) => AppBar(
          // FlClash 的布局：取消在标题左侧（leading），保存在右侧，
          // 三者同一行。不是把按钮堆到下面占一整条。
          // 两侧都用 TonalButton：它内部是 FilledButton 套
          // AppShape.full + raisedSurfaceLevel，与顶栏按钮同一套材质。
          // 用裸 TextButton 会得到没有底面的纯文字，与右侧胶囊不匹配。
          // prism 的 AppBar 没有 leadingWidth；用 SizedBox 自己收窄。
          // 不收窄的话 leading 槽位会把 TonalButton 拉成超宽胶囊压住内容。
          leading: SizedBox(
            width: 88,
            child: Padding(
              padding: const EdgeInsetsDirectional.only(start: 12),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: TonalButton(
                  size: TonalButtonSize.compact,
                  label: context.l10n.cancel,
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ),
          centerTitle: true,
          title: Text(context.l10n.sortNetworks),
          // leading 里的文字按钮自带横向量，标题不再额外留白
          titleSpacing: 0,
          actions: [
            TonalButton(
              size: TonalButtonSize.compact,
              label: context.l10n.save,
              onPressed: _confirm,
            ),
            const SizedBox(width: 12),
          ],
        ),
      ),
      body: PrismReorderableListView(
        padding: EdgeInsets.fromLTRB(
          16,
          context.contentTopPadding,
          16,
          16,
        ),
        itemCount: _items.length,
        // 每个可重排项必须有 key：框架靠它跟踪拖动中的元素身份，
        // 缺了会断言 'All list items must have a key' 并整屏报错。
        itemBuilder: (ctx, i) => Padding(
          key: ValueKey(_items[i].instanceId),
          padding: const EdgeInsets.only(bottom: 8),
          child: _buildItem(ctx, i),
        ),
        proxyDecorator: (child, index, animation) =>
            commonProxyDecorator(_buildItem(context, index), index, animation),
        onReorderItem: (oldIndex, newIndex) {
          setState(() {
            final moved = _items.removeAt(oldIndex);
            // 向后移动时 newIndex 含自身，需要减一
            final target = newIndex > oldIndex ? newIndex - 1 : newIndex;
            _items.insert(target, moved);
          });
        },
      ),
    );
  }
}
