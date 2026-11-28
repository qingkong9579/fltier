import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../l10n.dart';

import '../icons/app_glyphs.dart';
import '../../model/acl.dart';

/// ACL 编辑页。
///
/// 结构：链（入站/出站/转发）→ 规则。每条规则可选动作、协议、端口、源/目标地址。
///
/// 原版的 ACL 只是一个贴 TOML 的文本框；这里改成结构化编辑，因为
/// 核心对 `protocol` / `action` / `chain_type` 都只认**枚举名字符串**，
/// 手写 TOML 极易写成数字而被整份拒绝。选单直接给出合法值。
class AclPage extends StatefulWidget {
  const AclPage({super.key, required this.chains});

  final List<AclChain> chains;

  @override
  State<AclPage> createState() => _AclPageState();
}

class _AclPageState extends State<AclPage> {
  late List<AclChain> _chains = [...widget.chains];
  final _barListenable = ChangeNotifier();
  final _loading = ValueNotifier(false);

  @override
  void dispose() {
    _barListenable.dispose();
    _loading.dispose();
    super.dispose();
  }

  void _addChain() {
    setState(() {
      _chains = [
        ..._chains,
        AclChain(name: 'chain-${_chains.length + 1}'),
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
          title: Text(context.l10n.accessControl),
          titleSpacing: 0,
          actions: [
            TonalButton(
              size: TonalButtonSize.compact,
              label: context.l10n.save,
              onPressed: () => Navigator.of(context).pop(_chains),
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
            title: context.l10n.chains,
            caption: context.l10n.chainsHint,
            atTop: true,
            actions: [
              IconButtonData(
                glyph: AppGlyphs.add,
                onPressed: _addChain,
                tooltip: context.l10n.addChain,
              ),
            ],
          ),
          if (_chains.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: Text(
                  context.l10n.aclEmpty,
                  style: AppTextStyle.body.of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            )
          else
            for (var i = 0; i < _chains.length; i++)
              _ChainCard(
                key: ValueKey('chain-$i'),
                chain: _chains[i],
                onChanged: (c) => setState(() {
                  final next = [..._chains];
                  next[i] = c;
                  _chains = next;
                }),
                onRemove: () => setState(() {
                  _chains = [..._chains]..removeAt(i);
                }),
              ),
        ],
      ),
    );
  }
}

class _ChainCard extends StatelessWidget {
  const _ChainCard({
    super.key,
    required this.chain,
    required this.onChanged,
    required this.onRemove,
  });

  final AclChain chain;
  final ValueChanged<AclChain> onChanged;
  final VoidCallback onRemove;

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
                AppGlyphs.layers,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
              title: _NameField(
                value: chain.name,
                hint: context.l10n.chainName,
                onChanged: (v) => onChanged(chain.copyWith(name: v)),
              ),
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
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _EnumRow<AclChainType>(
                    label: context.l10n.direction,
                    current: chain.type,
                    options: AclChainType.values,
                    labelOf: (v) => v.label,
                    onPicked: (v) => onChanged(chain.copyWith(type: v)),
                  ),
                  const SizedBox(height: 8),
                  _EnumRow<AclAction>(
                    label: context.l10n.defaultAction,
                    current: chain.defaultAction,
                    options: AclAction.values,
                    labelOf: (v) => v.label,
                    onPicked: (v) => onChanged(chain.copyWith(defaultAction: v)),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Text(
                        context.l10n.enabled,
                        style: AppTextStyle.body.of(context),
                      ),
                      const Spacer(),
                      Switch(
                        value: chain.enabled,
                        onChanged: (v) => onChanged(chain.copyWith(enabled: v)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const _Divider(),
            for (var i = 0; i < chain.rules.length; i++)
              _RuleTile(
                key: ValueKey('rule-$i'),
                rule: chain.rules[i],
                onChanged: (r) {
                  final list = [...chain.rules];
                  list[i] = r;
                  onChanged(chain.copyWith(rules: list));
                },
                onRemove: () {
                  final list = [...chain.rules]..removeAt(i);
                  onChanged(chain.copyWith(rules: list));
                },
              ),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(chain.copyWith(
                rules: [
                  ...chain.rules,
                  AclRule(name: 'rule-${chain.rules.length + 1}'),
                ],
              )),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    GlyphIcon(AppGlyphs.add, size: 16, color: scheme.primary),
                    const SizedBox(width: 6),
                    Text(
                      context.l10n.addRule,
                      style: AppTextStyle.footnote.of(context)
                          .copyWith(color: scheme.primary),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 单条规则：名称、动作、协议、端口。
class _RuleTile extends StatefulWidget {
  const _RuleTile({
    super.key,
    required this.rule,
    required this.onChanged,
    required this.onRemove,
  });

  final AclRule rule;
  final ValueChanged<AclRule> onChanged;
  final VoidCallback onRemove;

  @override
  State<_RuleTile> createState() => _RuleTileState();
}

class _RuleTileState extends State<_RuleTile> {
  var _expanded = false;
  late final _ports = TextEditingController(text: widget.rule.ports.join(','));

  @override
  void dispose() {
    _ports.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final r = widget.rule;
    return Column(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _expanded = !_expanded),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsetsDirectional.only(end: 10),
                  decoration: BoxDecoration(
                    color: r.action == AclAction.allow
                        ? scheme.primary
                        : scheme.error,
                    shape: BoxShape.circle,
                  ),
                ),
                Expanded(
                  child: Text(
                    r.name.isEmpty ? context.l10n.namelessRule : r.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppTextStyle.body.of(context),
                  ),
                ),
                Text(
                  '${r.action.label} · ${r.protocol.label}',
                  style: AppTextStyle.footnote.of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(width: 6),
                GlyphIcon(
                  _expanded ? AppGlyphs.chevronUp : AppGlyphs.chevronDown,
                  size: 14,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
        if (_expanded)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _NameField(
                  value: r.name,
                  hint: context.l10n.ruleName,
                  onChanged: (v) => widget.onChanged(r.copyWith(name: v)),
                ),
                const SizedBox(height: 10),
                _EnumRow<AclAction>(
                  label: context.l10n.action,
                  current: r.action,
                  options: AclAction.values,
                  labelOf: (v) => v.label,
                  onPicked: (v) => widget.onChanged(r.copyWith(action: v)),
                ),
                const SizedBox(height: 8),
                _EnumRow<AclProtocol>(
                  label: context.l10n.protocol,
                  current: r.protocol,
                  options: AclProtocol.values,
                  labelOf: (v) => v.label,
                  onPicked: (v) => widget.onChanged(r.copyWith(protocol: v)),
                ),
                const SizedBox(height: 10),
                Text(
                  context.l10n.ports,
                  style: AppTextStyle.footnote.of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 4),
                _boxedField(
                  context,
                  controller: _ports,
                  hint: context.l10n.portsHint2,
                  onChanged: (v) => widget.onChanged(
                    r.copyWith(
                      ports: v
                          .split(',')
                          .map((e) => e.trim())
                          .where((e) => e.isNotEmpty)
                          .toList(),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text(context.l10n.enabled, style: AppTextStyle.body.of(context)),
                    const Spacer(),
                    Switch(
                      value: r.enabled,
                      onChanged: (v) =>
                          widget.onChanged(r.copyWith(enabled: v)),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: widget.onRemove,
                      child: GlyphIcon(
                        AppGlyphs.delete,
                        size: 18,
                        color: scheme.error,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        const _Divider(),
      ],
    );
  }
}

Widget _boxedField(
  BuildContext context, {
  required TextEditingController controller,
  required String hint,
  required ValueChanged<String> onChanged,
  bool numeric = false,
}) {
  final scheme = Theme.of(context).colorScheme;
  return Container(
    decoration: BoxDecoration(
      color: SurfaceLevel.block.colorOf(scheme),
      borderRadius: BorderRadius.circular(AppCorner.sm),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 10),
    child: TextField(
      controller: controller,
      keyboardType: numeric
          ? const TextInputType.numberWithOptions(decimal: false)
          : TextInputType.text,
      style: AppTextStyle.footnote.of(context),
      onChanged: onChanged,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: AppTextStyle.footnote.of(context)
            .copyWith(color: scheme.onSurfaceVariant),
      ),
    ),
  );
}

/// 受控的名称输入。
class _NameField extends StatefulWidget {
  const _NameField({
    required this.value,
    required this.hint,
    required this.onChanged,
  });

  final String value;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  State<_NameField> createState() => _NameFieldState();
}

class _NameFieldState extends State<_NameField> {
  late final _c = TextEditingController(text: widget.value);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TextField(
      controller: _c,
      style: AppTextStyle.body.of(context),
      onChanged: widget.onChanged,
      decoration: InputDecoration(
        hintText: widget.hint,
        hintStyle: AppTextStyle.body.of(context)
            .copyWith(color: scheme.onSurfaceVariant),
      ),
    );
  }
}

/// 一行「标签 + 当前值」，点开选单换值。
class _EnumRow<T> extends StatelessWidget {
  const _EnumRow({
    required this.label,
    required this.current,
    required this.options,
    required this.labelOf,
    required this.onPicked,
  });

  final String label;
  final T current;
  final List<T> options;
  final String Function(T) labelOf;
  final ValueChanged<T> onPicked;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Text(
          label,
          style: AppTextStyle.footnote.of(context)
              .copyWith(color: scheme.onSurfaceVariant),
        ),
        const Spacer(),
        PopupAnchor(
          placement: PopupPlacement.overAnchorEnd,
          targetBuilder: (open) => GestureDetector(
            onTap: open,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: SurfaceLevel.block.colorOf(scheme),
                borderRadius: BorderRadius.circular(AppCorner.full),
              ),
              child: Text(
                labelOf(current),
                style: AppTextStyle.caption1.of(context)
                    .copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ),
          popupBuilder: (_) => PopupMenu(
            items: [
              for (final o in options)
                PopupMenuItem(
                  label: labelOf(o),
                  checked: o == current,
                  onPressed: () => onPicked(o),
                ),
            ],
          ),
        ),
      ],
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
