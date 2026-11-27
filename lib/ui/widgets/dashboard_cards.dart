import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../core/core_controller.dart';
import '../../model/node_info.dart';
import '../icons/app_glyphs.dart';
import '../status_colors.dart';

/// 仪表盘卡片种类。
///
/// 顺序即显示顺序，用户可在编辑模式里重排；可见性也可单独开关。
/// 加新卡片只需在这里加一项并在 `_cardOf` 里给内容。
enum DashboardCardKind { status, speed, node, vpn }

extension on DashboardCardKind {
  String get label => switch (this) {
        DashboardCardKind.status => '状态',
        DashboardCardKind.speed => '网络速度',
        DashboardCardKind.node => '本机节点',
        DashboardCardKind.vpn => 'VPN',
      };

  Glyph get glyph => switch (this) {
        DashboardCardKind.status => AppGlyphs.status,
        DashboardCardKind.speed => AppGlyphs.speed,
        DashboardCardKind.node => AppGlyphs.nodeGroup,
        DashboardCardKind.vpn => AppGlyphs.vpn,
      };
}

/// 仪表盘。
///
/// 照 FlClash 的 dashboard：常态显示卡片，右上角铅笔进入**编辑模式**；
/// 编辑态下标题变成「编辑仪表盘」，卡片可拖动重排、可移除，
/// 顶部用对勾退出（与 FlClash 的 confirmationAction 一致）。
class DashboardView extends StatefulWidget {
  const DashboardView({
    super.key,
    required this.core,
    this.onToggle,
    this.editing = false,
    this.onEditingChanged,
    this.order = const [
      DashboardCardKind.status,
      DashboardCardKind.speed,
      DashboardCardKind.node,
      DashboardCardKind.vpn,
    ],
    this.hidden = const {},
    this.onLayoutChanged,
  });

  final CoreController core;
  final VoidCallback? onToggle;

  /// 由父级持有，这样顶栏的铅笔/对勾能驱动它。
  final bool editing;
  final ValueChanged<bool>? onEditingChanged;

  final List<DashboardCardKind> order;
  final Set<DashboardCardKind> hidden;

  final void Function(List<DashboardCardKind> order, Set<DashboardCardKind> hidden)?
      onLayoutChanged;

  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView> {
  late List<DashboardCardKind> _order = [...widget.order];
  late Set<DashboardCardKind> _hidden = {...widget.hidden};

  void _commit() => widget.onLayoutChanged?.call(_order, _hidden);

  @override
  void didUpdateWidget(DashboardView old) {
    super.didUpdateWidget(old);
    // 父级换了一份顺序时同步，避免编辑态出现陈旧列表
    if (old.order != widget.order) _order = [...widget.order];
    if (old.hidden != widget.hidden) _hidden = {...widget.hidden};
  }

  @override
  Widget build(BuildContext context) {
    final visible = _order.where((k) => !_hidden.contains(k)).toList();
    return ListView(
      padding: EdgeInsets.fromLTRB(16, context.contentTopPadding, 16, 120),
      children: [
        if (widget.editing) ...[
          _EditableList(
            order: _order,
            hidden: _hidden,
            core: widget.core,
            onReorder: (oldIndex, newIndex) {
              setState(() {
                final moved = _order.removeAt(oldIndex);
                final target = newIndex > oldIndex ? newIndex - 1 : newIndex;
                _order.insert(target, moved);
              });
              _commit();
            },
            onToggleHidden: (kind, show) {
              setState(() {
                if (show) {
                  _hidden.remove(kind);
                } else {
                  _hidden.add(kind);
                }
              });
              _commit();
            },
          ),
        ] else
          for (final kind in visible) ...[
            switch (kind) {
              DashboardCardKind.status =>
                _StatusCard(core: widget.core, onToggle: widget.onToggle),
              DashboardCardKind.speed => _NetworkSpeedCard(core: widget.core),
              DashboardCardKind.node => _NodeCard(core: widget.core),
              DashboardCardKind.vpn =>
                _QuickSwitchCard(core: widget.core, onToggle: widget.onToggle),
            },
            const SizedBox(height: 12),
          ],
      ],
    );
  }
}

/// 编辑态列表：可拖动重排 + 可见性开关。
class _EditableList extends StatelessWidget {
  const _EditableList({
    required this.order,
    required this.hidden,
    required this.core,
    required this.onReorder,
    required this.onToggleHidden,
  });

  final List<DashboardCardKind> order;
  final Set<DashboardCardKind> hidden;
  final CoreController core;
  final void Function(int, int) onReorder;
  final void Function(DashboardCardKind, bool) onToggleHidden;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            '拖动调整顺序，关掉开关可隐藏卡片',
            style: AppTextStyle.footnote.of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
        // CustomScrollView 在 ListView 里没有固有高度，必须显式约束，
        // 否则整块塌成 0 高、看起来"编辑态什么都没显示"。
        SizedBox(
          height: order.length * 76.0,
          child: PrismReorderableListView(
          itemCount: order.length,
          itemBuilder: (ctx, i) {
            final kind = order[i];
            final shown = !hidden.contains(kind);
            return Padding(
              key: ValueKey(kind),
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                padding: EdgeInsets.zero,
                child: ListRow(
                  leading: GlyphIcon(
                    kind.glyph,
                    size: 20,
                    color: scheme.onSurfaceVariant,
                  ),
                  title: Text(kind.label),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Switch(
                        value: shown,
                        onChanged: (v) => onToggleHidden(kind, v),
                      ),
                      const SizedBox(width: 8),
                      GlyphIcon(
                        AppGlyphs.dragHandle,
                        size: 18,
                        color: scheme.onSurfaceVariant,
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
          proxyDecorator: (child, index, animation) => commonProxyDecorator(
            _rowOf(context, order[index], hidden),
            index,
            animation,
          ),
          onReorderItem: onReorder,
          ),
        ),
      ],
    );
  }

  Widget _rowOf(
    BuildContext context,
    DashboardCardKind kind,
    Set<DashboardCardKind> hidden,
  ) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      padding: EdgeInsets.zero,
      child: ListRow(
        leading: GlyphIcon(kind.glyph, size: 20, color: scheme.onSurfaceVariant),
        title: Text(kind.label),
        trailing: GlyphIcon(
          hidden.contains(kind) ? AppGlyphs.eyeOff : AppGlyphs.eye,
          size: 18,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// 运行状态卡：虚拟 IP 为主体，底部运行时长 / 网络 / 对端数。
class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.core, this.onToggle});

  final CoreController core;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final node = core.node;
    // 虚拟 IP 优先用核心给的；未连接时退回配置里的
    final ip = node.virtualIpv4.isNotEmpty
        ? node.virtualIpv4
        : (core.runningConfig?.dhcp == false
            ? core.runningConfig!.virtualIpv4
            : '');
    final direct = core.peers.where((p) => !p.route.isRelay).length;
    final relay = core.peers.length - direct;

    return Card(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GlyphIcon(AppGlyphs.status, size: 20, color: scheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Text('状态', style: AppTextStyle.headline.of(context)),
              const SizedBox(width: 8),
              _StatusPill(running: core.isRunning),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _NetworkBadge(
                text: _initialsOf(
                  core.runningConfig?.displayName ??
                      (core.configs.isEmpty ? 'ET' : core.configs.first.displayName),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 大标题改成虚拟 IP：连上之后这才是用户最需要的信息
                    Text(
                      ip.isEmpty ? '未连接' : ip,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTextStyle.title1.of(context).copyWith(
                            color: core.isRunning
                                ? scheme.onSurface
                                : scheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        _Tag(
                          text: core.runningConfig?.networkName ??
                              (core.configs.isEmpty
                                  ? 'easytier'
                                  : core.configs.first.networkName),
                        ),
                        if (core.isRunning && !node.hostname.isEmpty) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: _Tag(text: node.displayHostname),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _PowerButton(running: core.isRunning, onTap: onToggle ?? () {}),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _MiniField(
                  label: '运行时长',
                  value: _fmtUptime(core.uptime),
                ),
              ),
              Expanded(
                child: _MiniField(
                  label: '网络',
                  value: core.runningConfig?.displayName ??
                      (core.configs.isEmpty
                          ? '未配置'
                          : core.configs.first.displayName),
                ),
              ),
              Expanded(
                child: _MiniField(
                  label: '对端',
                  value: core.peers.isEmpty
                      ? '—'
                      : '$direct 直连${relay > 0 ? ' · $relay 中继' : ''}',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 取显示名前两个字符做徽标。
  ///
  /// 用 runes 而不是 String 下标：中文与 emoji 是代理对，
  /// 直接 substring 会截断出一个乱码字符。
  static String _initialsOf(String s) {
    final t = s.trim();
    if (t.isEmpty) return 'ET';
    final runes = t.runes.toList();
    if (runes.length >= 2) {
      return String.fromCharCodes(runes.take(2));
    }
    return t.toUpperCase();
  }
}

/// 网速卡：两个内嵌块，各带折线与总计。
class _NetworkSpeedCard extends StatefulWidget {
  const _NetworkSpeedCard({required this.core});

  final CoreController core;

  @override
  State<_NetworkSpeedCard> createState() => _NetworkSpeedCardState();
}

class _NetworkSpeedCardState extends State<_NetworkSpeedCard> {
  static const _capacity = 60;

  final _tx = <double>[];
  final _rx = <double>[];
  var _revision = 0;
  double _lastTx = 0;
  double _lastRx = 0;

  @override
  void initState() {
    super.initState();
    widget.core.addListener(_onTick);
  }

  @override
  void dispose() {
    widget.core.removeListener(_onTick);
    super.dispose();
  }

  void _onTick() {
    final t = widget.core.traffic;
    if (t.txRate == _lastTx && t.rxRate == _lastRx) return;
    _lastTx = t.txRate;
    _lastRx = t.rxRate;
    setState(() {
      _tx.add(t.txRate);
      _rx.add(t.rxRate);
      if (_tx.length > _capacity) _tx.removeAt(0);
      if (_rx.length > _capacity) _rx.removeAt(0);
      _revision++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final t = widget.core.traffic;
    return Card(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GlyphIcon(AppGlyphs.speed, size: 20, color: scheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Text('网络速度', style: AppTextStyle.headline.of(context)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _SpeedBlock(
                  glyph: AppGlyphs.arrowUp,
                  label: '上传',
                  value: _fmtRate(t.txRate),
                  unit: _unitOf(t.txRate),
                  total: '总计 ${_fmtBytes(t.totalTxBytes)}',
                  color: scheme.primary,
                  values: _tx,
                  hasData: _tx.isNotEmpty,
                  revision: _revision,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _SpeedBlock(
                  glyph: AppGlyphs.arrowDown,
                  label: '下载',
                  value: _fmtRate(t.rxRate),
                  unit: _unitOf(t.rxRate),
                  total: '总计 ${_fmtBytes(t.totalRxBytes)}',
                  color: scheme.tertiary,
                  values: _rx,
                  hasData: _rx.isNotEmpty,
                  revision: _revision,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// 本机节点卡：NAT 类型 + 监听地址 + 版本/peer id。
class _NodeCard extends StatelessWidget {
  const _NodeCard({required this.core});

  final CoreController core;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final node = core.node;
    final stun = node.stunInfo;

    return Card(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GlyphIcon(
                AppGlyphs.nodeGroup,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 8),
              Text('本机节点', style: AppTextStyle.headline.of(context)),
              const Spacer(),
              if (!stun.isEmpty) _NatBadge(stun: stun),
            ],
          ),
          const SizedBox(height: 14),
          if (!core.isRunning)
            Text(
              '未连接',
              style: AppTextStyle.body.of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            )
          else ...[
            _Kv(label: '主机名', value: node.displayHostname),
            if (node.publicIpv4.isNotEmpty)
              _Kv(label: '公网地址', value: node.publicIpv4),
            _Kv(
              label: 'Peer ID',
              value: node.peerId == 0 ? '—' : node.peerId.toString(),
            ),
            _Kv(
              label: '核心版本',
              value: node.version.isEmpty ? '—' : node.version,
            ),
            if (node.listeners.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                '监听地址',
                style: AppTextStyle.caption2.of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 3),
              for (final l in node.listeners)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: Text(
                    l,
                    style: AppTextStyle.footnote.of(context)
                        .copyWith(fontFamily: 'monospace'),
                  ),
                ),
            ],
          ],
        ],
      ),
    );
  }
}

/// NAT 类型徽标：容易直连给绿色，对称型给警示色。
class _NatBadge extends StatelessWidget {
  const _NatBadge({required this.stun});

  final StunInfo stun;

  @override
  Widget build(BuildContext context) {
    final easy = stun.isEasyToConnect;
    final color = easy ? StatusColors.success(context) : StatusColors.warning(context);
    final text = stun.udpNatType.isNotEmpty ? stun.udpNatType : stun.tcpNatType;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppCorner.full),
      ),
      child: Text(
        'NAT $text',
        style: AppTextStyle.caption2.of(context).copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

class _Kv extends StatelessWidget {
  const _Kv({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 76,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.footnote.of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.end,
              style: AppTextStyle.footnote.of(context),
            ),
          ),
        ],
      ),
    );
  }
}

class _SpeedBlock extends StatelessWidget {
  const _SpeedBlock({
    required this.glyph,
    required this.label,
    required this.value,
    required this.unit,
    required this.total,
    required this.color,
    this.values = const [],
    this.revision = 0,
    this.hasData = false,
  });

  final Glyph glyph;
  final String label;
  final String value;
  final String unit;
  final String total;
  final Color color;
  final List<double> values;
  final int revision;
  final bool hasData;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: SurfaceLevel.block.colorOf(scheme),
        borderRadius: BorderRadius.circular(AppCorner.lg),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GlyphIcon(glyph, size: 16, color: scheme.onSurfaceVariant),
              const SizedBox(width: 6),
              Text(
                label,
                style: AppTextStyle.subheadline.of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: AppTextStyle.title1.of(context).copyWith(
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
              ),
              const SizedBox(width: 3),
              Text(
                unit,
                style: AppTextStyle.caption1.of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            total,
            style: AppTextStyle.caption2.of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 44,
            child: hasData
                ? LineChart(
                    values: values,
                    revision: revision,
                    capacity: 60,
                    minScale: 1024,
                    color: color,
                    baselineRatio: 0.85,
                  )
                : DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppCorner.xs),
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          color.withValues(alpha: 0.10),
                          color.withValues(alpha: 0.02),
                        ],
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _QuickSwitchCard extends StatelessWidget {
  const _QuickSwitchCard({required this.core, this.onToggle});

  final CoreController core;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      padding: EdgeInsets.zero,
      child: ListRow(
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: scheme.primary,
            borderRadius: BorderRadius.circular(AppCorner.sm),
          ),
          child: GlyphIcon(AppGlyphs.vpn, size: 20, color: scheme.onPrimary),
        ),
        title: Text('VPN', style: AppTextStyle.headline.of(context)),
        subtitle: Text(
          core.busy
              ? '处理中…'
              : (core.isRunning ? '已连接' : '未启用'),
          style: AppTextStyle.footnote.of(context)
              .copyWith(color: scheme.onSurfaceVariant),
        ),
        trailing: Switch(
          value: core.isRunning,
          onChanged: core.busy ? null : (_) => onToggle?.call(),
        ),
      ),
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.running});

  final bool running;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = running ? StatusColors.success(context) : scheme.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppCorner.full),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            running ? '运行中' : '已停止',
            style: AppTextStyle.caption1.of(context).copyWith(
                  color: color,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}

class _NetworkBadge extends StatelessWidget {
  const _NetworkBadge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        color: SurfaceLevel.block.colorOf(scheme),
        borderRadius: BorderRadius.circular(AppCorner.md),
      ),
      alignment: Alignment.center,
      child: Text(
        text,
        style: AppTextStyle.subheadline.of(context).copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: SurfaceLevel.block.colorOf(scheme),
        borderRadius: BorderRadius.circular(AppCorner.xs),
      ),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppTextStyle.caption1.of(context)
            .copyWith(color: scheme.onSurfaceVariant),
      ),
    );
  }
}

class _PowerButton extends StatelessWidget {
  const _PowerButton({required this.running, required this.onTap});

  final bool running;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: scheme.primary,
          shape: BoxShape.circle,
        ),
        child: GlyphIcon(
          running ? AppGlyphs.block : AppGlyphs.bolt,
          size: 26,
          color: scheme.onPrimary,
        ),
      ),
    );
  }
}

class _MiniField extends StatelessWidget {
  const _MiniField({required this.label, required this.value});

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
          style: AppTextStyle.caption2.of(context)
              .copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.callout.of(context)
              .copyWith(fontWeight: FontWeight.w600),
        ),
      ],
    );
  }
}

String _fmtUptime(Duration? d) {
  if (d == null) return '--:--:--';
  final h = d.inHours.toString().padLeft(2, '0');
  final m = (d.inMinutes % 60).toString().padLeft(2, '0');
  final s = (d.inSeconds % 60).toString().padLeft(2, '0');
  return '$h:$m:$s';
}

String _fmtRate(double bps) {
  if (bps >= 1024 * 1024) return (bps / 1024 / 1024).toStringAsFixed(1);
  if (bps >= 1024) return (bps / 1024).toStringAsFixed(1);
  return bps.toStringAsFixed(0);
}

String _unitOf(double bps) {
  if (bps >= 1024 * 1024) return 'MB/s';
  if (bps >= 1024) return 'KB/s';
  return 'B/s';
}

String _fmtBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
  final mb = kb / 1024;
  if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
  return '${(mb / 1024).toStringAsFixed(2)} GB';
}
