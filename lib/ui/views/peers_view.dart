import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../l10n.dart';

import '../icons/app_glyphs.dart';
import '../../model/peer.dart';
import '../status_colors.dart';

/// 对端列表。
///
/// 结构与交互照原版 `StatusScreen.PeerCard`：
/// - 按「直连 / 中继」分组
/// - 每行：状态点 + 主机名/IP + 右侧协议与延迟胶囊
/// - **点击行展开详情**：版本、peer_id、隧道本地/远端地址、代理网段
/// - **长按复制 IP**（原版是长按 IPC，这里用同一手势）
///
/// 展开放在卡片内而不是跳详情页：原版就是这样，且对端信息量不大，
/// 跳页会让"对比几个节点的延迟"变得费劲。
class PeersView extends StatelessWidget {
  const PeersView({
    super.key,
    this.peers = const [],
    this.onTestAll,
    this.onCopy,
  });

  final List<PeerRoutePair> peers;
  final VoidCallback? onTestAll;

  /// 长按/点击复制时的回调；为空则只用系统剪贴板。
  final ValueChanged<String>? onCopy;

  @override
  Widget build(BuildContext context) {
    final direct = peers.where((p) => !p.route.isRelay).toList();
    final relay = peers.where((p) => p.route.isRelay).toList();

    if (peers.isEmpty) {
      return _EmptyState(onTestAll: onTestAll);
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(0, context.contentTopPadding, 0, 120),
      children: [
        if (direct.isNotEmpty) ...[
          ListHeader(
            title: context.l10n.direct,
            caption: context.l10n.nodesCount(direct.length),
          ),
          _PeerGroup(peers: direct, onCopy: onCopy),
        ],
        if (relay.isNotEmpty) ...[
          const ListSectionGap(),
          ListHeader(
            title: context.l10n.relay,
            caption: context.l10n.nodesCount(relay.length),
          ),
          _PeerGroup(peers: relay, onCopy: onCopy),
        ],
      ],
    );
  }
}

class _PeerGroup extends StatelessWidget {
  const _PeerGroup({required this.peers, this.onCopy});

  final List<PeerRoutePair> peers;
  final ValueChanged<String>? onCopy;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Card(
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (var i = 0; i < peers.length; i++)
              _PeerRow(
                peer: peers[i],
                last: i == peers.length - 1,
                onCopy: onCopy,
              ),
          ],
        ),
      ),
    );
  }
}

/// 单个对端：可展开。
class _PeerRow extends StatefulWidget {
  const _PeerRow({required this.peer, required this.last, this.onCopy});

  final PeerRoutePair peer;
  final bool last;
  final ValueChanged<String>? onCopy;

  @override
  State<_PeerRow> createState() => _PeerRowState();
}

class _PeerRowState extends State<_PeerRow> {
  var _expanded = false;

  void _copyIp() {
    final ip = widget.peer.route.ipv4Addr;
    if (ip == null || ip.isEmpty) return;
    Clipboard.setData(ClipboardData(text: ip));
    widget.onCopy?.call(ip);
    Feedback.forLongPress(context);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final peer = widget.peer;
    final tier = latencyTierOf(peer.latencyMs);
    final tierColor = StatusColors.ofLatency(context, tier);

    return Column(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _expanded = !_expanded),
          onLongPress: _copyIp,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
            child: Column(
              children: [
                Row(
                  children: [
                    // 状态点：颜色就是延迟分档
                    Container(
                      width: 9,
                      height: 9,
                      margin: const EdgeInsetsDirectional.only(end: 10),
                      decoration: BoxDecoration(
                        color: tierColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            peer.displayName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.headline.of(context),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _subtitleOf(context, peer),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppTextStyle.footnote.of(context).copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          peer.tunnelProto.toUpperCase(),
                          style: AppTextStyle.footnote.of(context).copyWith(
                                color: scheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          peer.latencyMs == null
                              ? '- ms'
                              : '${peer.latencyMs} ms',
                          style: AppTextStyle.footnote.of(context).copyWith(
                                color: peer.latencyMs == null
                                    ? scheme.onSurfaceVariant
                                    : tierColor,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _StatsRow(peer: peer),
                // 展开区：原版的详情字段
                if (_expanded) ...[
                  const SizedBox(height: 12),
                  Container(
                    height: 0.5,
                    color: scheme.onSurface.withValues(alpha: 0.1),
                  ),
                  const SizedBox(height: 10),
                  _InfoRow(label: context.l10n.versionLabel, value: peer.version.isEmpty ? '-' : peer.version),
                  _InfoRow(
                    label: 'Peer ID',
                    value: peer.peer?.peerId.toString() ?? '-',
                  ),
                  if (peer.localAddr.isNotEmpty)
                    _InfoRow(label: context.l10n.localTunnel, value: peer.localAddr),
                  if (peer.remoteAddr.isNotEmpty)
                    _InfoRow(label: context.l10n.remoteTunnel, value: peer.remoteAddr),
                  for (final c in peer.route.proxyCidrs)
                    _InfoRow(label: context.l10n.proxyCidrs, value: c),
                ],
              ],
            ),
          ),
        ),
        if (!widget.last)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 35),
            child: Container(
              height: 0.5,
              color: scheme.onSurface.withValues(alpha: 0.08),
            ),
          ),
      ],
    );
  }

  String _subtitleOf(BuildContext context, PeerRoutePair p) {
    final parts = <String>[];
    final ip = p.route.ipv4Addr;
    if (ip != null && ip.isNotEmpty) parts.add(ip);
    if (p.route.isRelay) parts.add(context.l10n.viaRelay);
    return parts.isEmpty ? context.l10n.emptyDash : parts.join(' · ');
  }
}

/// 收发达标 + 丢包 + 路由模式徽标，一行三列。
class _StatsRow extends StatelessWidget {
  const _StatsRow({required this.peer});

  final PeerRoutePair peer;

  @override
  Widget build(BuildContext context) {
    final stats = peer.stats;
    return Row(
      children: [
        Expanded(
          child: _Stat(
            label: context.l10n.sent,
            value: _fmtBytes(stats?.txBytes ?? 0),
          ),
        ),
        Expanded(
          child: _Stat(
            label: context.l10n.received,
            value: _fmtBytes(stats?.rxBytes ?? 0),
          ),
        ),
        Expanded(
          child: _Stat(
            label: context.l10n.lossRate,
            // 没有 stats 时显示 "-"：0% 和"无数据"是两回事
            value: stats == null
                ? '-'
                : '${(peer.lossRate * 100).toStringAsFixed(1)}%',
            color: stats != null && peer.lossRate > 0
                ? StatusColors.danger(context)
                : null,
          ),
        ),
        _RouteBadge(relay: peer.route.isRelay),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.color});

  final String label;
  final String value;
  final Color? color;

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
        const SizedBox(height: 1),
        Text(
          value,
          style: AppTextStyle.footnote.of(context).copyWith(color: color),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  /// 标签列宽。固定住而不是用 Spacer：
  /// 长值（隧道地址）会把可用宽度吃光，标签被挤到下一行，
  /// 于是「字段名和值不在同一行」——这正是要避免的。
  static const _labelWidth = 76.0;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        // 单行基线对齐：两者始终在同一行
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: _labelWidth,
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.footnote.of(context).copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              // 值也压成一行：地址过长时省略，而不是换行把行高撑开
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppTextStyle.footnote.of(context),
            ),
          ),
        ],
      ),
    );
  }
}

/// 直连 / 中继徽标。
class _RouteBadge extends StatelessWidget {
  const _RouteBadge({required this.relay});

  final bool relay;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = relay ? StatusColors.warning(context) : scheme.primary;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(AppCorner.full),
      ),
      child: Text(
        relay ? context.l10n.relay : context.l10n.direct,
        style: AppTextStyle.caption2.of(context).copyWith(
              color: color,
              fontWeight: FontWeight.w600,
            ),
      ),
    );
  }
}

String _fmtBytes(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
  final mb = kb / 1024;
  if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
  return '${(mb / 1024).toStringAsFixed(1)} GB';
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({this.onTestAll});

  final VoidCallback? onTestAll;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      padding: EdgeInsets.fromLTRB(16, context.contentTopPadding, 16, 120),
      children: [
        const SizedBox(height: 80),
        Center(
          child: Column(
            children: [
              GlyphIcon(
                AppGlyphs.connections,
                size: 56,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
              ),
              const SizedBox(height: 14),
              Text(
                context.l10n.noPeersYet,
                style: AppTextStyle.body.of(context).copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
              ),
              const SizedBox(height: 6),
              Text(
                context.l10n.noPeersHint,
                style: AppTextStyle.footnote.of(context).copyWith(
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                    ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
