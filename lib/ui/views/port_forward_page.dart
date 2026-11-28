import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../l10n.dart';

import '../icons/app_glyphs.dart';
import '../../model/network_config.dart';

/// 端口转发编辑页。
///
/// 每条转发是「协议 + 本地 ip:port → 目标 ip:port」。
/// 只有 bindIp 与 dstIp 都填了才会写入 TOML——半条记录会让核心拒绝整份配置，
/// 所以生成器会跳过不完整的行；这里在界面上也把该行标出来，避免用户以为生效了。
class PortForwardPage extends StatefulWidget {
  const PortForwardPage({super.key, required this.forwards});

  final List<PortForward> forwards;

  @override
  State<PortForwardPage> createState() => _PortForwardPageState();
}

class _PortForwardPageState extends State<PortForwardPage> {
  late List<PortForward> _items = [...widget.forwards];
  final _barListenable = ChangeNotifier();
  final _loading = ValueNotifier(false);

  @override
  void dispose() {
    _barListenable.dispose();
    _loading.dispose();
    super.dispose();
  }

  void _add() {
    setState(() {
      _items = [
        ..._items,
        const PortForward(bindIp: '0.0.0.0', bindPort: 8080),
      ];
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return PrismScaffold(
      bar: ScaffoldBar(
        isCompact: false,
        listenable: _barListenable,
        loading: _loading,
        builder: (context) => AppBar(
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
          title: Text(context.l10n.portForward),
          titleSpacing: 0,
          actions: [
            TonalButton(
              size: TonalButtonSize.compact,
              label: context.l10n.save,
              onPressed: () => Navigator.of(context).pop(_items),
            ),
            const SizedBox(width: 12),
          ],
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          0,
          context.contentTopPadding,
          0,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          ListHeader(
            title: context.l10n.forwardingRules,
            caption: context.l10n.ipNeedsFullAddress,
            atTop: true,
            actions: [
              IconButtonData(
                glyph: AppGlyphs.add,
                onPressed: _add,
                tooltip: context.l10n.addForward,
              ),
            ],
          ),
          if (_items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: Text(
                  context.l10n.noForwardRules,
                  style: AppTextStyle.body.of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            )
          else
            for (var i = 0; i < _items.length; i++)
              _ForwardCard(
                key: ValueKey('pf-$i'),
                forward: _items[i],
                onChanged: (f) => setState(() {
                  final next = [..._items];
                  next[i] = f;
                  _items = next;
                }),
                onRemove: () => setState(() {
                  _items = [..._items]..removeAt(i);
                }),
              ),
        ],
      ),
    );
  }
}

class _ForwardCard extends StatelessWidget {
  const _ForwardCard({
    super.key,
    required this.forward,
    required this.onChanged,
    required this.onRemove,
  });

  final PortForward forward;
  final ValueChanged<PortForward> onChanged;
  final VoidCallback onRemove;

  /// 地址不全的行会被生成器跳过，界面要明说，否则用户以为已生效。
  bool get _incomplete =>
      forward.bindIp.trim().isEmpty || forward.dstIp.trim().isEmpty;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Card(
        padding: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ListRow(
              leading: GlyphIcon(
                AppGlyphs.swap,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
              title: Text(_incomplete ? context.l10n.addressIncomplete : '${forward.bindIp}:${forward.bindPort} → ${forward.dstIp}:${forward.dstPort}'),
              trailing: GestureDetector(
                onTap: onRemove,
                child: GlyphIcon(
                  AppGlyphs.removeCircle,
                  size: 20,
                  color: scheme.error,
                ),
              ),
            ),
            const _Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 协议：两个胶囊按钮切换
                  Row(
                    children: [
                      _ProtoChip(
                        label: 'TCP',
                        selected: forward.proto == 'tcp',
                        onTap: () => onChanged(forward.copyWith(proto: 'tcp')),
                      ),
                      const SizedBox(width: 8),
                      _ProtoChip(
                        label: 'UDP',
                        selected: forward.proto == 'udp',
                        onTap: () => onChanged(forward.copyWith(proto: 'udp')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _addrRow(
                    context,
                    label: context.l10n.localAddr,
                    ip: forward.bindIp,
                    port: forward.bindPort,
                    onIp: (v) => onChanged(forward.copyWith(bindIp: v)),
                    onPort: (v) => onChanged(forward.copyWith(bindPort: v)),
                  ),
                  const SizedBox(height: 8),
                  _addrRow(
                    context,
                    label: context.l10n.dstIp,
                    ip: forward.dstIp,
                    port: forward.dstPort,
                    onIp: (v) => onChanged(forward.copyWith(dstIp: v)),
                    onPort: (v) => onChanged(forward.copyWith(dstPort: v)),
                  ),
                  const SizedBox(height: 8),
                  if (_incomplete)
                    Text(
                      context.l10n.incompleteSkipped,
                      style: AppTextStyle.caption2.of(context)
                          .copyWith(color: scheme.error),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _addrRow(
    BuildContext context, {
    required String label,
    required String ip,
    required int port,
    required ValueChanged<String> onIp,
    required ValueChanged<int> onPort,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        SizedBox(
          width: 72,
          child: Text(
            label,
            style: AppTextStyle.footnote.of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
        Expanded(
          flex: 3,
          child: _InlineField(
            value: ip,
            hint: '0.0.0.0',
            onChanged: onIp,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          flex: 2,
          child: _InlineField(
            value: port.toString(),
            hint: context.l10n.ports,
            numeric: true,
            onChanged: (v) {
              final n = int.tryParse(v.trim());
              if (n != null && n > 0 && n <= 65535) onPort(n);
            },
          ),
        ),
      ],
    );
  }
}

/// 受控输入框：控制器必须留在 State 里，否则每次重建丢光标。
class _InlineField extends StatefulWidget {
  const _InlineField({
    required this.value,
    required this.hint,
    required this.onChanged,
    this.numeric = false,
  });

  final String value;
  final String hint;
  final ValueChanged<String> onChanged;
  final bool numeric;

  @override
  State<_InlineField> createState() => _InlineFieldState();
}

class _InlineFieldState extends State<_InlineField> {
  late final _c = TextEditingController(text: widget.value);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(
        color: SurfaceLevel.block.colorOf(scheme),
        borderRadius: BorderRadius.circular(AppCorner.sm),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: TextField(
        controller: _c,
        keyboardType: widget.numeric
            ? const TextInputType.numberWithOptions(decimal: false)
            : TextInputType.text,
        style: AppTextStyle.footnote.of(context),
        onChanged: widget.onChanged,
        decoration: InputDecoration(
          hintText: widget.hint,
          hintStyle: AppTextStyle.footnote.of(context)
              .copyWith(color: scheme.onSurfaceVariant),
        ),
      ),
    );
  }
}

class _ProtoChip extends StatelessWidget {
  const _ProtoChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? scheme.primary
              : SurfaceLevel.block.colorOf(scheme),
          borderRadius: BorderRadius.circular(AppCorner.full),
        ),
        child: Text(
          label,
          style: AppTextStyle.caption1.of(context).copyWith(
                color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
                fontWeight: FontWeight.w600,
              ),
        ),
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => Container(
        height: 0.5,
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08),
      );
}
