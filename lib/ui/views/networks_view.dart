import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../icons/app_glyphs.dart';
import '../../model/network_config.dart';
import '../status_colors.dart';

/// 网络配置列表。
///
/// 结构与 FlClash 的 `ProfilesView` 对齐：
/// - **选中态**：当前网络用 `Card(isSelected:)` 加 `SelectionBadge` 标记，
///   不是靠开关表达——开关是"在跑"的状态，选中是"在编辑哪一个"，两回事
/// - **长按菜单**：`ContextMenuRegion(menuItems:)`。传构建好的列表而不是
///   `menuBuilder` 回调，这是 FlClash 的写法；用 menuBuilder 时菜单条目
///   虽然会被构造，但浮层不出现（在这台模拟器上实测如此）
/// - **加号菜单**：由外部 `PopupAnchor` 承载（见 `home.dart` 的栏动作）
///
/// 与 FlClash 的差异：EasyTier 一个网络就是一条独立隧道，所以卡片上带
/// 虚拟 IP 与对端数，Clash 的订阅没有这两个概念。
class NetworksView extends StatelessWidget {
  const NetworksView({
    super.key,
    this.networks = const [],
    this.selectedId,
    this.runningId,
    this.onSelect,
    this.onToggle,
    this.onEdit,
    this.onDelete,
    this.onCopy,
    this.onCreate,
  });

  final List<NetworkConfig> networks;

  /// 当前选中（识读中）的网络。
  final String? selectedId;

  /// 正在运行的网络实例 ID；为空表示都没跑。
  final String? runningId;

  final ValueChanged<NetworkConfig>? onSelect;
  final ValueChanged<NetworkConfig>? onToggle;
  final ValueChanged<NetworkConfig>? onEdit;
  final ValueChanged<NetworkConfig>? onDelete;
  final ValueChanged<NetworkConfig>? onCopy;
  final VoidCallback? onCreate;

  @override
  Widget build(BuildContext context) {
    if (networks.isEmpty) {
      return _EmptyState(onCreate: onCreate);
    }
    return ListView(
      padding: EdgeInsets.fromLTRB(0, context.contentTopPadding, 0, 140),
      children: [
        for (final n in networks)
          _NetworkCard(
            config: n,
            selected: n.instanceId == selectedId,
            running: n.instanceId == runningId,
            onSelect: () => onSelect?.call(n),
            onToggle: () => onToggle?.call(n),
            onEdit: () => onEdit?.call(n),
            onDelete: () => onDelete?.call(n),
            onCopy: () => onCopy?.call(n),
          ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          child: _AddButton(onTap: onCreate),
        ),
      ],
    );
  }
}

class _NetworkCard extends StatelessWidget {
  const _NetworkCard({
    required this.config,
    required this.selected,
    required this.running,
    required this.onSelect,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
    required this.onCopy,
  });

  final NetworkConfig config;
  final bool selected;
  final bool running;
  final VoidCallback onSelect;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onCopy;

  /// 长按菜单。结构与 FlClash 的配置菜单一致：常用操作在前，
  /// 破坏性操作单独分组放最后，避免误触。
  List<PopupMenuItem> _menuItems() => [
        PopupMenuItem(
          glyph: AppGlyphs.edit,
          label: '编辑',
          onPressed: onEdit,
        ),
        PopupMenuItem(
          glyph: running ? AppGlyphs.block : AppGlyphs.bolt,
          label: running ? '停止' : '启动',
          onPressed: onToggle,
        ),
        PopupMenuItem(
          glyph: AppGlyphs.copy,
          label: '复制配置',
          onPressed: onCopy,
        ),
        PopupMenuItem(
          section: const PopupMenuSection(),
          glyph: AppGlyphs.delete,
          label: '删除',
          danger: true,
          onPressed: onDelete,
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final statusColor = running
        ? StatusColors.success(context)
        : scheme.onSurfaceVariant;

    return Padding(
      padding: const EdgeInsets.only(left: 16, right: 16, bottom: 10),
      child: ContextMenuRegion(
        menuItems: _menuItems(),
        child: Card(
          radius: AppCorner.xl,
          isSelected: selected,
          onPressed: onSelect,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(AppCorner.md),
                    ),
                    child: GlyphIcon(
                      AppGlyphs.profiles,
                      size: 20,
                      color: statusColor,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                config.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: AppTextStyle.headline.of(context),
                              ),
                            ),
                            if (selected) ...[
                              const SizedBox(width: 8),
                              SelectionBadge(size: 20),
                            ],
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          running ? '运行中' : '已停止',
                          style: AppTextStyle.footnote.of(context).copyWith(
                                color: statusColor,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: running,
                    onChanged: (_) => onToggle(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                height: 0.5,
                color: scheme.onSurface.withValues(alpha: 0.08),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _Field(
                    label: '虚拟 IP',
                    value: config.dhcp ? '自动分配' : config.virtualIpv4,
                  ),
                  const SizedBox(width: 24),
                  _Field(
                    label: '网络',
                    value: config.networkName,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: AppTextStyle.caption2.of(context).copyWith(
                color: scheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: AppTextStyle.subheadline.of(context).copyWith(
                fontWeight: FontWeight.w600,
              ),
        ),
      ],
    );
  }
}

class _AddButton extends StatelessWidget {
  const _AddButton({this.onTap});

  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 54,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppCorner.lg),
          border: Border.all(
            color: scheme.onSurface.withValues(alpha: 0.12),
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            GlyphIcon(AppGlyphs.add, size: 18, color: scheme.onSurfaceVariant),
            const SizedBox(width: 8),
            Text(
              '新建网络',
              style: AppTextStyle.body.of(context).copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({this.onCreate});

  final VoidCallback? onCreate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: EdgeInsets.fromLTRB(16, context.contentTopPadding, 16, 120),
      children: [
        const SizedBox(height: 90),
        Center(
          child: Column(
            children: [
              GlyphIcon(
                AppGlyphs.profiles,
                size: 56,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
              ),
              const SizedBox(height: 14),
              Text(
                '还没有网络配置',
                style: AppTextStyle.body.of(context).copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 18),
              GestureDetector(
                onTap: onCreate,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
                  decoration: BoxDecoration(
                    color: scheme.primary,
                    borderRadius: BorderRadius.circular(AppCorner.lg),
                  ),
                  child: Text(
                    '创建网络',
                    style: AppTextStyle.body.of(context).copyWith(
                          color: scheme.onPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
