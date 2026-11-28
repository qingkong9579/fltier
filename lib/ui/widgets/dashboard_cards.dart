import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../l10n.dart';

import '../../core/core_controller.dart';
import '../../model/node_info.dart';
import '../icons/app_glyphs.dart';
import '../status_colors.dart';

/// 仪表盘卡片种类。顺序即显示顺序，可在编辑模式里重排。
enum DashboardCardKind { status, speed, node, vpn }

extension on DashboardCardKind {
  /// 卡片名。需要 context 取文案，所以是方法而不是 getter。
  String labelOf(BuildContext context) => switch (this) {
        DashboardCardKind.status => context.l10n.cardStatus,
        DashboardCardKind.speed => context.l10n.cardSpeed,
        DashboardCardKind.node => context.l10n.cardNode,
        DashboardCardKind.vpn => 'VPN',
      };

  Glyph get glyph => switch (this) {
        DashboardCardKind.status => AppGlyphs.status,
        DashboardCardKind.speed => AppGlyphs.speed,
        DashboardCardKind.node => AppGlyphs.nodeGroup,
        DashboardCardKind.vpn => AppGlyphs.vpn,
      };
}

/// 摇摆动画参数，取自 FlClash：每张卡相位错开、幅度相同，
/// 整体像一排被轻轻拨动的卡片。
const _swayLoop = Duration(milliseconds: 2600);
const _swayTurn = 0.0075;   // 弧度
const _swayBob = 1.6;       // dp
const _swayPhaseStep = 0.9;

/// 仪表盘。
///
/// 编辑态照 FlClash 的 dashboard：**原地编辑真实卡片**，而不是换成一份
/// 简化的列表。卡片会轻微摇摆、右上角带移除按钮，长按可拖动换位。
/// 这样用户在编辑时看到的就是最终样子。
class DashboardView extends StatefulWidget {
  const DashboardView({
    super.key,
    required this.core,
    this.onToggle,
    this.editing = false,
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
  final bool editing;
  final List<DashboardCardKind> order;
  final Set<DashboardCardKind> hidden;
  final void Function(List<DashboardCardKind> order, Set<DashboardCardKind> hidden)?
      onLayoutChanged;

  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView>
    with SingleTickerProviderStateMixin {
  late List<DashboardCardKind> _order = [...widget.order];
  late Set<DashboardCardKind> _hidden = {...widget.hidden};
  late final _sway = AnimationController(vsync: this, duration: _swayLoop);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 关闭系统动画时不要空转
    if (context.disableAnimations) {
      _sway.stop();
    } else if (!_sway.isAnimating) {
      _sway.repeat();
    }
  }

  @override
  void didUpdateWidget(DashboardView old) {
    super.didUpdateWidget(old);
    if (old.order != widget.order) _order = [...widget.order];
    if (old.hidden != widget.hidden) _hidden = {...widget.hidden};
  }

  @override
  void dispose() {
    _sway.dispose();
    super.dispose();
  }

  void _commit() => widget.onLayoutChanged?.call(_order, _hidden);

  /// 卡片内容。编辑态里被 AbsorbPointer 包住，避免误触。
  Widget _cardOf(DashboardCardKind kind) {
    return switch (kind) {
        DashboardCardKind.status =>
          _StatusCard(core: widget.core, onToggle: widget.onToggle),
        DashboardCardKind.speed => _NetworkSpeedCard(core: widget.core),
        DashboardCardKind.node => _NodeCard(core: widget.core),
        DashboardCardKind.vpn =>
          _QuickSwitchCard(core: widget.core, onToggle: widget.onToggle),
    };
  }

  @override
  Widget build(BuildContext context) {
    final visible = _order.where((k) => !_hidden.contains(k)).toList();
    final hiddenList = _order.where(_hidden.contains).toList();

    // 编辑态直接用 PrismReorderableListView 作为唯一滚动容器。
    //
    // 之前把它塞进外层 ListView 的 SizedBox 里：两个可滚动组件的指针事件
    // 会互相争抢，内层 SliverReorderableList 拿不到长按，拖动完全无响应。
    // 让可重排列表自己滚，手势才归它。
    if (widget.editing) {
      // 照 FlClash 的结构：一个 CustomScrollView + SliverMainAxisGroup，
      // 里面并排放「可拖动卡片」与「可添加卡片」两个 sliver。
      //
      // 之前我把两者塞进同一个 ReorderableList、靠 index 区分：
      // 隐藏项会跟着一起被拖动，还得手工守卫索引。分成两个 sliver 后
      // 各自职责单一，可拖动的那部分永远是连续的可见卡片。
      return CustomScrollView(
        slivers: [
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              16,
              context.contentTopPadding + 26,
              16,
              120,
            ),
            sliver: SliverMainAxisGroup(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(
                      context.l10n.dragHint,
                      style: AppTextStyle.footnote.of(context).copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant),
                    ),
                  ),
                ),
                // 可见卡片：可拖动、可移除
                SliverReorderableList(
                  itemCount: visible.length,
                  itemBuilder: (ctx, i) {
                    final kind = visible[i];
                    return Padding(
                      key: ValueKey(kind),
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _EditableCard(
                        index: i,
                        sway: _sway,
                        seed: kind.index,
                        onRemove: () => setState(() {
                          _hidden.add(kind);
                          _commit();
                        }),
                        child: _cardOf(kind),
                      ),
                    );
                  },
                  proxyDecorator: (child, index, animation) => _LiftedCard(
                    animation: animation,
                    child: _cardOf(visible[index]),
                  ),
                  onReorderItem: (oldIndex, newIndex) {
                    setState(() {
                      final moved = _order.removeAt(oldIndex);
                      final target =
                          newIndex > oldIndex ? newIndex - 1 : newIndex;
                      _order.insert(target, moved);
                    });
                    _commit();
                  },
                ),
                // 已隐藏：独立的一段，不可拖动
                if (hiddenList.isNotEmpty)
                  SliverList.list(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(0, 10, 0, 8),
                        child: Text(
                          context.l10n.hiddenSection,
                          style: AppTextStyle.subheadline.of(context).copyWith(
                              color:
                                  Theme.of(context).colorScheme.onSurfaceVariant),
                        ),
                      ),
                      for (final kind in hiddenList)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: _HiddenRow(
                            kind: kind,
                            label: kind.labelOf(context),
                            glyph: kind.glyph,
                            onAdd: () => setState(() {
                              _hidden.remove(kind);
                              _commit();
                            }),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      );
    }

    // 非编辑态：普通列表
    return ListView(
      padding: EdgeInsets.fromLTRB(16, context.contentTopPadding, 16, 120),
      children: [
        // 「已隐藏」只在编辑态出现：常态下用户不该看到被自己收起来的卡片，
        // 那是编辑时的选择，不是日常信息。
        for (final kind in visible) ...[
          _cardOf(kind),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}

/// 编辑态里「已隐藏」的一张卡：不可拖动，点「添加」放回仪表盘。
class _HiddenRow extends StatelessWidget {
  const _HiddenRow({
    super.key,
    required this.kind,
    required this.label,
    required this.glyph,
    required this.onAdd,
  });

  final DashboardCardKind kind;
  final String label;
  final Glyph glyph;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Opacity(
        // 降低不透明度，与上方可编辑的卡片区分开
        opacity: 0.65,
        child: Card(
          padding: EdgeInsets.zero,
          child: ListRow(
            leading: GlyphIcon(glyph, size: 20, color: scheme.onSurfaceVariant),
            title: Text(label),
            trailing: TonalButton(
              size: TonalButtonSize.compact,
              label: context.l10n.add,
              onPressed: onAdd,
            ),
          ),
        ),
      ),
    );
  }
}

/// 编辑态的一张卡：摇摆 + 拖动起点 + 右上角移除按钮。
class _EditableCard extends StatelessWidget {
  const _EditableCard({
    required this.index,
    required this.sway,
    required this.seed,
    required this.onRemove,
    required this.child,
  });

  final int index;
  final Animation<double> sway;
  final int seed;
  final VoidCallback onRemove;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final content = Stack(
      clipBehavior: Clip.none,
      children: [
        // 拖动必须由项自己声明，否则列表只能看、不能拖
        ReorderDragStartListener(
          index: index,
          child: AbsorbPointer(child: child),
        ),
        PositionedDirectional(
          top: -6,
          end: -6,
          child: GestureDetector(
            onTap: onRemove,
            child: Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: scheme.errorContainer,
                shape: BoxShape.circle,
              ),
              child: GlyphIcon(
                AppGlyphs.removeCircle,
                size: 16,
                color: scheme.onErrorContainer,
              ),
            ),
          ),
        ),
      ],
    );

    return RepaintBoundary(child: _Sway(sway: sway, seed: seed, child: content));
  }
}

/// 轻微摇摆。相位按 seed 错开，各卡不同步。
class _Sway extends AnimatedWidget {
  const _Sway({required Animation<double> sway, required this.seed, required this.child})
      : super(listenable: sway);

  final int seed;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final turn = (listenable as Animation<double>).value * 2 * math.pi + seed * _swayPhaseStep;
    return Transform.translate(
      offset: Offset(0, math.cos(turn) * _swayBob),
      child: Transform.rotate(angle: math.sin(turn) * _swayTurn, child: child),
    );
  }
}

/// 拖动中的卡片：放大一点并加投影，制造"被提起"的观感。
class _LiftedCard extends StatelessWidget {
  const _LiftedCard({required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) {
        final t = Curves.easeOut.transform(animation.value);
        return Transform.scale(scale: 1 + 0.03 * t, child: child);
      },
      child: child,
    );
  }
}

/// 运行状态卡。
class _StatusCard extends StatelessWidget {
  const _StatusCard({required this.core, this.onToggle});

  final CoreController core;
  final VoidCallback? onToggle;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final node = core.node;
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
              Text(context.l10n.cardStatus, style: AppTextStyle.headline.of(context)),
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
                    Text(
                      ip.isEmpty ? context.l10n.notConnected : ip,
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
                          Flexible(child: _Tag(text: node.displayHostname)),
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
                child: _MiniField(label: context.l10n.uptime, value: _fmtUptime(core.uptime)),
              ),
              Expanded(
                child: _MiniField(
                  label: context.l10n.tabNetworks,
                  value: core.runningConfig?.displayName ??
                      (core.configs.isEmpty ? context.l10n.notConfigured : core.configs.first.displayName),
                ),
              ),
              Expanded(
                child: _MiniField(
                  label: context.l10n.tabPeers,
                  value: core.peers.isEmpty
                      ? '—'
                      : '${context.l10n.peersDirect(direct)}'
                          '${relay > 0 ? context.l10n.peersRelay(relay) : ''}',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// 取显示名前两个字符做徽标，用 runes 避免切坏中文。
  static String _initialsOf(String s) {
    final t = s.trim();
    if (t.isEmpty) return 'ET';
    final runes = t.runes.toList();
    if (runes.length >= 2) return String.fromCharCodes(runes.take(2));
    return t.toUpperCase();
  }
}

/// 网速卡。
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
              Text(context.l10n.cardSpeed, style: AppTextStyle.headline.of(context)),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _SpeedBlock(
                  glyph: AppGlyphs.arrowUp,
                  label: context.l10n.upload,
                  value: _fmtRate(t.txRate),
                  unit: _unitOf(t.txRate),
                  total: context.l10n.totalOf(_fmtBytes(t.totalTxBytes)),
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
                  label: context.l10n.download,
                  value: _fmtRate(t.rxRate),
                  unit: _unitOf(t.rxRate),
                  total: context.l10n.totalOf(_fmtBytes(t.totalRxBytes)),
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

/// 本机节点卡。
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
              GlyphIcon(AppGlyphs.nodeGroup, size: 20, color: scheme.onSurfaceVariant),
              const SizedBox(width: 8),
              Text(context.l10n.cardNode, style: AppTextStyle.headline.of(context)),
              const Spacer(),
              if (!stun.isEmpty) _NatBadge(stun: stun),
            ],
          ),
          const SizedBox(height: 14),
          if (!core.isRunning)
            Text(
              context.l10n.notConnected,
              style: AppTextStyle.body.of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            )
          else ...[
            _Kv(label: context.l10n.hostname, value: node.displayHostname),
            if (node.publicIpv4.isNotEmpty)
              _Kv(label: context.l10n.publicAddress, value: node.publicIpv4),
            _Kv(
              label: 'Peer ID',
              value: node.peerId == 0 ? context.l10n.emptyDash : node.peerId.toString(),
            ),
            _Kv(label: context.l10n.coreVersion, value: node.version.isEmpty ? context.l10n.emptyDash : node.version),
            if (node.listeners.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                context.l10n.listenAddresses,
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

class _NatBadge extends StatelessWidget {
  const _NatBadge({required this.stun});

  final StunInfo stun;

  @override
  Widget build(BuildContext context) {
    final easy = stun.isEasyToConnect;
    final color =
        easy ? StatusColors.success(context) : StatusColors.warning(context);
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
                style: AppTextStyle.title1
                    .of(context)
                    .copyWith(fontWeight: FontWeight.w700, color: color),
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
          core.busy ? context.l10n.busy : (core.isRunning ? context.l10n.connected : context.l10n.notEnabled),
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
            running ? context.l10n.statusRunning : context.l10n.statusStopped,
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
        decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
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
          style: AppTextStyle.callout.of(context).copyWith(fontWeight: FontWeight.w600),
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
