import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../l10n.dart';

import '../icons/app_glyphs.dart';
import '../../model/network_config.dart';

/// Magic DNS 编辑页。
///
/// 结构照本工程的编辑页约定：顶栏「取消 / 标题 / 保存」同行，
/// 正文是分组卡 + 可展开的记录编辑。
///
/// 为什么单独一页而不是塞进主编辑页：DNS 区（zone + 记录）是二维结构，
/// 内联进一维表单后层级会乱。而且核心在**解析阶段**就完整校验 DNS，
/// 写错会让整份配置被拒绝，所以值得给独立界面把错误摊开显示。
///
/// TXT 记录的 RDATA 需要一层引号（生成器会自动补），这里在提示里说明，
/// 避免用户自己加引号后变成双层。
class MagicDnsPage extends StatefulWidget {
  const MagicDnsPage({
    super.key,
    required this.enableMagicDns,
    required this.dnsDomain,
    required this.zones,
  });

  final bool enableMagicDns;
  final String dnsDomain;
  final List<DnsZone> zones;

  @override
  State<MagicDnsPage> createState() => _MagicDnsPageState();
}

/// 编辑结果。
class DnsEditResult {
  const DnsEditResult({
    required this.enableMagicDns,
    required this.dnsDomain,
    required this.zones,
  });

  final bool enableMagicDns;
  final String dnsDomain;
  final List<DnsZone> zones;
}

class _MagicDnsPageState extends State<MagicDnsPage> {
  late bool _enabled = widget.enableMagicDns;
  late final _domainController =
      TextEditingController(text: widget.dnsDomain);
  late List<DnsZone> _zones = [...widget.zones];
  final _barListenable = ChangeNotifier();
  final _loading = ValueNotifier(false);

  @override
  void dispose() {
    _domainController.dispose();
    _barListenable.dispose();
    _loading.dispose();
    super.dispose();
  }

  void _save() {
    Navigator.of(context).pop(
      DnsEditResult(
        enableMagicDns: _enabled,
        dnsDomain: _domainController.text.trim(),
        zones: _zones,
      ),
    );
  }

  void _addZone() {
    setState(() {
      _zones = [
        ..._zones,
        DnsZone(
          origin: 'et.net.',
          records: const [DnsRecord()],
        ),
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
          title: Text(context.l10n.magicDns),
          titleSpacing: 0,
          actions: [
            TonalButton(
              size: TonalButtonSize.compact,
              label: context.l10n.save,
              onPressed: _save,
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
          ListHeader(title: context.l10n.toggle, atTop: true),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Card(
              padding: EdgeInsets.zero,
              child: ListRow(
                leading: GlyphIcon(
                  AppGlyphs.dns,
                  size: 20,
                  color: scheme.onSurfaceVariant,
                ),
                title: Text(context.l10n.enableMagicDns),
                subtitle: Text(
                  context.l10n.magicDnsHint,
                  style: AppTextStyle.footnote.of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
                trailing: Switch(
                  value: _enabled,
                  onChanged: (v) => setState(() => _enabled = v),
                ),
              ),
            ),
          ),
          if (_enabled) ...[
            const ListSectionGap(),
            ListHeader(title: context.l10n.domain),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Card(
                padding: EdgeInsets.zero,
                child: ListRow(
                  title: Text(context.l10n.domainSuffix),
                  trailing: SizedBox(
                    width: 200,
                    child: TextField(
                      controller: _domainController,
                      textAlign: TextAlign.end,
                      style: AppTextStyle.body.of(context),
                      decoration: InputDecoration(
                        hintText: context.l10n.defaultDomain,
                        hintStyle: AppTextStyle.body.of(context)
                            .copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            const ListSectionGap(),
            ListHeader(
              title: context.l10n.zones,
              caption: context.l10n.recordsHint,
              actions: [
                IconButtonData(
                  glyph: AppGlyphs.add,
                  onPressed: _addZone,
                  tooltip: context.l10n.addZone,
                ),
              ],
            ),
            if (_zones.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Center(
                  child: Text(
                    context.l10n.noZones,
                    style: AppTextStyle.body.of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              )
            else
              for (var zi = 0; zi < _zones.length; zi++)
                _ZoneCard(
                  key: ValueKey('zone-$zi'),
                  zone: _zones[zi],
                  onChanged: (z) => setState(() {
                    final next = [..._zones];
                    next[zi] = z;
                    _zones = next;
                  }),
                  onRemove: () => setState(() {
                    final next = [..._zones]..removeAt(zi);
                    _zones = next;
                  }),
                ),
          ],
        ],
      ),
    );
  }
}

/// 一个区域：原点 + 可选 TTL + 若干记录。
class _ZoneCard extends StatelessWidget {
  const _ZoneCard({
    super.key,
    required this.zone,
    required this.onChanged,
    required this.onRemove,
  });

  final DnsZone zone;
  final ValueChanged<DnsZone> onChanged;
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
              title: SizedBox(
                width: 180,
                child: _OriginField(
                  value: zone.origin,
                  onChanged: (v) => onChanged(zone.copyWith(origin: v)),
                ),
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
            for (var ri = 0; ri < zone.records.length; ri++)
              _RecordRow(
                key: ValueKey('rec-$ri-${zone.records[ri].name}'),
                record: zone.records[ri],
                onChanged: (r) {
                  final list = [...zone.records];
                  list[ri] = r;
                  onChanged(zone.copyWith(records: list));
                },
                onRemove: () {
                  final list = [...zone.records]..removeAt(ri);
                  onChanged(zone.copyWith(records: list));
                },
              ),
            const _Divider(),
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onChanged(zone.copyWith(
                records: [...zone.records, const DnsRecord()],
              )),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    GlyphIcon(
                      AppGlyphs.add,
                      size: 16,
                      color: scheme.primary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      context.l10n.addRecord,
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

/// 区原点输入。
///
/// 必须在 State 里持有控制器：如果在 build 里 new TextEditingController，
/// 每次重建都会换一个新控制器，光标位置和输入法状态全部丢失——
/// 表现为「打完一个字就跳出输入框」。
class _OriginField extends StatefulWidget {
  const _OriginField({required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<_OriginField> createState() => _OriginFieldState();
}

class _OriginFieldState extends State<_OriginField> {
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
        hintText: context.l10n.zoneOriginHint,
        hintStyle: AppTextStyle.body.of(context)
            .copyWith(color: scheme.onSurfaceVariant),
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

/// 单条记录：类型选择 + 名称 + 值。
class _RecordRow extends StatefulWidget {
  const _RecordRow({
    super.key,
    required this.record,
    required this.onChanged,
    required this.onRemove,
  });

  final DnsRecord record;
  final ValueChanged<DnsRecord> onChanged;
  final VoidCallback onRemove;

  @override
  State<_RecordRow> createState() => _RecordRowState();
}

class _RecordRowState extends State<_RecordRow> {
  late final _name = TextEditingController(text: widget.record.name);
  late final _value = TextEditingController(text: widget.record.value);

  @override
  void dispose() {
    _name.dispose();
    _value.dispose();
    super.dispose();
  }

  /// 各类型的值提示。TXT 特别说明：不要自己加引号，生成器会补。
  String get _valueHint => switch (widget.record.type) {
        DnsRecordType.a => '10.144.144.5',
        DnsRecordType.aaaa => 'fd00::1',
        DnsRecordType.cname => 'target.local.',
        DnsRecordType.mx => '10 mail.local.',
        DnsRecordType.srv => '10 5 5060 sip.local.',
        DnsRecordType.txt => context.l10n.textNoQuotes,
        _ => context.l10n.recordValueHint,
      };

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _name,
                  style: AppTextStyle.body.of(context),
                  onChanged: (v) => widget.onChanged(widget.record.copyWith(name: v)),
                  decoration: InputDecoration(
                    hintText: context.l10n.recordNameHint,
                    hintStyle: AppTextStyle.body.of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _TypePicker(
                current: widget.record.type,
                onPicked: (t) => widget.onChanged(widget.record.copyWith(type: t)),
              ),
              GestureDetector(
                onTap: widget.onRemove,
                child: Padding(
                  padding: const EdgeInsetsDirectional.only(start: 8),
                  child: GlyphIcon(
                    AppGlyphs.close,
                    size: 18,
                    color: scheme.error,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _value,
            style: AppTextStyle.body.of(context),
            onChanged: (v) => widget.onChanged(widget.record.copyWith(value: v)),
            decoration: InputDecoration(
              hintText: _valueHint,
              hintStyle: AppTextStyle.body.of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

/// 记录类型选择：点开弹出全部类型。
class _TypePicker extends StatelessWidget {
  const _TypePicker({required this.current, required this.onPicked});

  final DnsRecordType current;
  final ValueChanged<DnsRecordType> onPicked;

  @override
  Widget build(BuildContext context) {
    return PopupAnchor(
      placement: PopupPlacement.overAnchorEnd,
      targetBuilder: (open) => GestureDetector(
        onTap: open,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: SurfaceLevel.block.colorOf(Theme.of(context).colorScheme),
            borderRadius: BorderRadius.circular(AppCorner.full),
          ),
          child: Text(
            current.value,
            style: AppTextStyle.caption1.of(context).copyWith(
                  fontWeight: FontWeight.w600,
                ),
          ),
        ),
      ),
      popupBuilder: (_) => PopupMenu(
        items: [
          for (final t in DnsRecordType.values)
            PopupMenuItem(
              label: t.value,
              checked: t == current,
              onPressed: () => onPicked(t),
            ),
        ],
      ),
    );
  }
}
