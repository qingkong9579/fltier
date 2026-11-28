import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../l10n.dart';

import '../icons/app_glyphs.dart';
import '../../model/network_config.dart';

/// VPN Portal（WireGuard 服务端）编辑页。
///
/// 上游用「具名客户端」模型，取代了旧的 `client_cidr` 全局网段：
/// 每个客户端有自己的名字和**带前缀长**的虚拟 IP（如 `10.14.14.2/24`）。
/// 写旧键或漏掉前缀长会让 `VpnPortalConfig` 解析失败——它带
/// `#[serde(deny_unknown_fields)]`，多一个键就整份拒绝。
///
/// 客户端列表为空也是合法的：门户照样启动，只是对方要自行配置。
class VpnPortalPage extends StatefulWidget {
  const VpnPortalPage({
    super.key,
    required this.enabled,
    required this.listenPort,
    required this.clients,
  });

  final bool enabled;
  final int listenPort;
  final List<VpnPortalClient> clients;

  @override
  State<VpnPortalPage> createState() => _VpnPortalPageState();
}

/// 编辑结果。
class VpnPortalResult {
  const VpnPortalResult({
    required this.enabled,
    required this.listenPort,
    required this.clients,
  });

  final bool enabled;
  final int listenPort;
  final List<VpnPortalClient> clients;
}

class _VpnPortalPageState extends State<VpnPortalPage> {
  late bool _enabled = widget.enabled;
  late int _port = widget.listenPort;
  late List<VpnPortalClient> _clients = [...widget.clients];
  final _barListenable = ChangeNotifier();
  final _loading = ValueNotifier(false);

  @override
  void dispose() {
    _barListenable.dispose();
    _loading.dispose();
    super.dispose();
  }

  void _addClient() {
    setState(() {
      _clients = [
        ..._clients,
        VpnPortalClient(name: 'client-${_clients.length + 1}'),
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
          title: const Text('VPN Portal'),
          titleSpacing: 0,
          actions: [
            TonalButton(
              size: TonalButtonSize.compact,
              label: context.l10n.save,
              onPressed: () => Navigator.of(context).pop(
                VpnPortalResult(
                  enabled: _enabled,
                  listenPort: _port,
                  clients: _clients,
                ),
              ),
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
          ListHeader(title: context.l10n.vpnPortalService, atTop: true),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Card(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  ListRow(
                    leading: GlyphIcon(
                      AppGlyphs.vpn,
                      size: 20,
                      color: scheme.onSurfaceVariant,
                    ),
                    title: Text(context.l10n.enableVpnPortal),
                    subtitle: Text(
                      context.l10n.vpnPortalHint,
                      style: AppTextStyle.footnote.of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                    trailing: Switch(
                      value: _enabled,
                      onChanged: (v) => setState(() => _enabled = v),
                    ),
                  ),
                  if (_enabled) ...[
                    const _Divider(),
                    ListRow(
                      title: Text(context.l10n.listenPort),
                      trailing: SizedBox(
                        width: 120,
                        child: _PortField(
                          value: _port,
                          onChanged: (v) => setState(() => _port = v),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (_enabled) ...[
            const ListSectionGap(),
            ListHeader(
              title: context.l10n.clients,
              caption: context.l10n.clientsHint,
              actions: [
                IconButtonData(
                  glyph: AppGlyphs.add,
                  onPressed: _addClient,
                  tooltip: context.l10n.addClient,
                ),
              ],
            ),
            if (_clients.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 32),
                child: Center(
                  child: Text(
                    context.l10n.clientsEmpty,
                    style: AppTextStyle.footnote.of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                ),
              )
            else
              for (var i = 0; i < _clients.length; i++)
                _ClientCard(
                  key: ValueKey('client-$i'),
                  index: i,
                  client: _clients[i],
                  onChanged: (c) => setState(() {
                    final next = [..._clients];
                    next[i] = c;
                    _clients = next;
                  }),
                  onRemove: () => setState(() {
                    _clients = [..._clients]..removeAt(i);
                  }),
                ),
          ],
        ],
      ),
    );
  }
}

class _ClientCard extends StatelessWidget {
  const _ClientCard({
    super.key,
    required this.index,
    required this.client,
    required this.onChanged,
    required this.onRemove,
  });

  final int index;
  final VpnPortalClient client;
  final ValueChanged<VpnPortalClient> onChanged;
  final VoidCallback onRemove;

  /// 虚拟 IP 必须带 `/前缀长`，否则上游 `Ipv4Inet` 解析失败。
  bool get _ipInvalid =>
      client.virtualIp.isNotEmpty && !client.virtualIp.contains('/');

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
                AppGlyphs.devices,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
              title: _TextField(
                value: client.name,
                hint: context.l10n.clientN(index + 1),
                onChanged: (v) => onChanged(client.copyWith(name: v)),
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
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    context.l10n.virtualIp,
                    style: AppTextStyle.footnote.of(context)
                        .copyWith(color: scheme.onSurfaceVariant),
                  ),
                  const SizedBox(height: 4),
                  _BoxedField(
                    value: client.virtualIp,
                    hint: '10.14.14.2/24',
                    onChanged: (v) =>
                        onChanged(client.copyWith(virtualIp: v.trim())),
                  ),
                  if (_ipInvalid) ...[
                    const SizedBox(height: 6),
                    Text(
                      context.l10n.ipNeedsPrefix,
                      style: AppTextStyle.caption2.of(context)
                          .copyWith(color: scheme.error),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 端口输入：只接受 1-65535。
class _PortField extends StatefulWidget {
  const _PortField({required this.value, required this.onChanged});

  final int value;
  final ValueChanged<int> onChanged;

  @override
  State<_PortField> createState() => _PortFieldState();
}

class _PortFieldState extends State<_PortField> {
  late final _c = TextEditingController(text: widget.value.toString());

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
        keyboardType: const TextInputType.numberWithOptions(decimal: false),
        textAlign: TextAlign.end,
        style: AppTextStyle.body.of(context),
        onChanged: (v) {
          final n = int.tryParse(v.trim());
          // 非法值不写回，保留上一次合法端口
          if (n != null && n > 0 && n <= 65535) widget.onChanged(n);
        },
      ),
    );
  }
}

class _TextField extends StatefulWidget {
  const _TextField({
    required this.value,
    required this.hint,
    required this.onChanged,
  });

  final String value;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  State<_TextField> createState() => _TextFieldState();
}

class _TextFieldState extends State<_TextField> {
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

class _BoxedField extends StatefulWidget {
  const _BoxedField({
    required this.value,
    required this.hint,
    required this.onChanged,
  });

  final String value;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  State<_BoxedField> createState() => _BoxedFieldState();
}

class _BoxedFieldState extends State<_BoxedField> {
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

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => Container(
        height: 0.5,
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08),
      );
}
