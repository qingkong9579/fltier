import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import '../../core/config_store.dart';
import '../../core/toml_generator.dart';
import '../../model/acl.dart';
import '../../model/network_config.dart';
import '../icons/app_glyphs.dart';
import 'acl_page.dart';
import 'magic_dns_page.dart';
import 'port_forward_page.dart';
import 'vpn_portal_page.dart';

/// 网络配置编辑页。
///
/// 结构照 FlClash 的 `CustomProfileView`：**不是一个塞满输入框的长表单**，
/// 而是一列「区块行」——每行右侧显示当前值 + 箭头，点进去才改。
///
/// 这样做的原因：EasyTier 的 flag 有三十多个，全摊开会让人不知道从哪下手；
/// 分区块后首屏只露最常改的几项，高级项收进子页。
///
/// 顶栏照 FlClash：取消在左（`leading`）、标题居中、保存在右（`actions`），
/// 三者同一行，两侧都是胶囊材质。
class NetworkEditorPage extends StatefulWidget {
  const NetworkEditorPage({super.key, this.existing});

  final NetworkConfig? existing;

  @override
  State<NetworkEditorPage> createState() => _NetworkEditorPageState();
}

class _NetworkEditorPageState extends State<NetworkEditorPage> {
  late NetworkConfig _draft =
      widget.existing ?? NetworkConfig(instanceId: ConfigStore.newId());
  final _barListenable = ChangeNotifier();
  final _loading = ValueNotifier(false);

  @override
  void dispose() {
    _barListenable.dispose();
    _loading.dispose();
    super.dispose();
  }

  void _patch(NetworkConfig next) => setState(() => _draft = next);

  void _save() {
    final problem = validateConfig(_draft);
    if (problem != null) {
      // 就地提示，不弹对话框：用户还在表单里，打断感太强
      setState(() => _error = problem);
      return;
    }
    Navigator.of(context).pop(_draft);
  }

  String? _error;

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
                  label: '取消',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ),
          centerTitle: true,
          title: Text(widget.existing == null ? '新建网络' : '编辑网络'),
          titleSpacing: 0,
          actions: [
            TonalButton(
              size: TonalButtonSize.compact,
              label: '保存',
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
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                _error!,
                style: AppTextStyle.footnote.of(context)
                    .copyWith(color: scheme.error),
              ),
            ),
          _SectionHeader('基本信息'),
          _group([
            _textRow(
              context,
              glyph: AppGlyphs.textShort,
              title: '实例名称',
              value: _draft.instanceName,
              placeholder: '留空则用网络名',
              onChanged: (v) => _patch(_draft.copyWith(instanceName: v)),
            ),
            _divider(scheme),
            _textRow(
              context,
              glyph: AppGlyphs.nodeGroup,
              title: '网络名称',
              value: _draft.networkName,
              placeholder: '同一网络需一致',
              onChanged: (v) => _patch(_draft.copyWith(networkName: v)),
            ),
            _divider(scheme),
            _textRow(
              context,
              glyph: AppGlyphs.lock,
              title: '网络密钥',
              value: _draft.networkSecret,
              placeholder: '留空表示不加密',
              obscure: true,
              onChanged: (v) => _patch(_draft.copyWith(networkSecret: v)),
            ),
          ]),
          const ListSectionGap(),
          _SectionHeader('地址'),
          _group([
            _switchRow(
              context,
              glyph: AppGlyphs.wifi,
              title: '自动分配 IP',
              subtitle: '由网络内的 DHCP 分配',
              value: _draft.dhcp,
              onChanged: (v) => _patch(_draft.copyWith(dhcp: v)),
            ),
            if (!_draft.dhcp) ...[
              _divider(scheme),
              _textRow(
                context,
                glyph: AppGlyphs.target,
                title: '虚拟 IPv4',
                value: _draft.virtualIpv4,
                placeholder: '例如 10.144.144.1/24',
                onChanged: (v) => _patch(_draft.copyWith(virtualIpv4: v)),
              ),
            ],
            _divider(scheme),
            _textRow(
              context,
              glyph: AppGlyphs.speed,
              title: 'MTU',
              value: _draft.mtu?.toString() ?? '',
              placeholder: '默认 1380',
              numeric: true,
              onChanged: (v) {
                final n = int.tryParse(v.trim());
                _patch(_draft.copyWith(mtu: n));
              },
            ),
          ]),
          const ListSectionGap(),
          _SectionHeader('连接'),
          _group([
            _navRow(
              context,
              glyph: AppGlyphs.link,
              title: '节点地址',
              value: _draft.peerUrls.isEmpty
                  ? '未设置'
                  : '${_draft.peerUrls.length} 个',
              onTap: () => _openListEditor(
                title: '节点地址',
                hint: 'tcp://host:11010',
                values: _draft.peerUrls,
                onChanged: (v) => _patch(_draft.copyWith(peerUrls: v)),
              ),
            ),
            _divider(scheme),
            _navRow(
              context,
              glyph: AppGlyphs.nodeGroup,
              title: '监听地址',
              value: '${_draft.listenerUrls.length} 个',
              onTap: () => _openListEditor(
                title: '监听地址',
                hint: 'tcp://0.0.0.0:11010',
                values: _draft.listenerUrls,
                onChanged: (v) => _patch(_draft.copyWith(listenerUrls: v)),
              ),
            ),
            _divider(scheme),
            _textRow(
              context,
              glyph: AppGlyphs.shuffle,
              title: 'SOCKS5 端口',
              value: _draft.socks5Port?.toString() ?? '',
              placeholder: '未启用',
              numeric: true,
              onChanged: (v) {
                final n = int.tryParse(v.trim());
                // 0 / 非法值视为关闭
                _patch(_draft.copyWith(socks5Port: (n != null && n > 0) ? n : null));
              },
            ),
            _divider(scheme),
            _navRow(
              context,
              glyph: AppGlyphs.swap,
              title: '端口转发',
              value: _draft.portForwards.isEmpty
                  ? '未设置'
                  : '${_draft.portForwards.length} 条',
              onTap: _openPortForwardPage,
            ),
            _divider(scheme),
            _navRow(
              context,
              glyph: AppGlyphs.rulePresets,
              title: '代理网段',
              value: _draft.proxyCidrs.isEmpty
                  ? '未设置'
                  : '${_draft.proxyCidrs.length} 个',
              onTap: () => _openListEditor(
                title: '代理网段',
                hint: '192.168.1.0/24',
                values: _draft.proxyCidrs,
                onChanged: (v) => _patch(_draft.copyWith(proxyCidrs: v)),
              ),
            ),
          ]),
          const ListSectionGap(),
          _SectionHeader('高级'),
          _group([
            _switchRow(
              context,
              glyph: AppGlyphs.bolt,
              title: 'UDP 前向纠错',
              subtitle: '弱网加速 · 实验性',
              value: _draft.enableUdpFec,
              onChanged: (v) => _patch(_draft.copyWith(enableUdpFec: v)),
            ),
            _divider(scheme),
            _navRow(
              context,
              glyph: AppGlyphs.dns,
              title: 'Magic DNS',
              value: _draft.enableMagicDns
                  ? '${_draft.dnsZones.fold<int>(0, (n, z) => n + z.records.length)} 条记录'
                  : '已关闭',
              onTap: _openDnsPage,
            ),
            _divider(scheme),
            _navRow(
              context,
              glyph: AppGlyphs.vpn,
              title: 'VPN Portal',
              value: _draft.enableVpnPortal
                  ? '${_draft.vpnPortalClients.length} 个客户端'
                  : '已关闭',
              onTap: _openVpnPortalPage,
            ),
            _divider(scheme),
            _navRow(
              context,
              glyph: AppGlyphs.gavel,
              title: '访问控制',
              value: _draft.aclChains.isEmpty
                  ? '未启用'
                  : '${_draft.aclChains.length} 条链',
              onTap: _openAclPage,
            ),
            _divider(scheme),
            _navRow(
              context,
              glyph: AppGlyphs.sliders,
              title: '压缩算法',
              value: _draft.dataCompressAlgo.value,
              onTap: () => _openChoice<CompressionAlgo>(
                title: '压缩算法',
                options: CompressionAlgo.values,
                labelOf: (v) => v.value,
                current: _draft.dataCompressAlgo,
                onPicked: (v) => _patch(_draft.copyWith(dataCompressAlgo: v)),
              ),
            ),
          ]),
        ],
      ),
    );
  }

  // ---- 行组件 ----

  Widget _group(List<Widget> children) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Card(
          padding: EdgeInsets.zero,
          child: Column(children: children),
        ),
      );

  Widget _divider(ColorScheme scheme) => Padding(
        padding: const EdgeInsetsDirectional.only(start: 48),
        child: Container(
          height: 0.5,
          color: scheme.onSurface.withValues(alpha: 0.08),
        ),
      );

  /// 可编辑文本行：平时显示为普通行，点一下变成输入框。
  /// 这样一屏能放更多项，也不会因为全是输入框而显得杂乱。
  Widget _textRow(
    BuildContext context, {
    required Glyph glyph,
    required String title,
    required String value,
    required ValueChanged<String> onChanged,
    String? placeholder,
    bool obscure = false,
    bool numeric = false,
  }) {
    return _InlineTextField(
      glyph: glyph,
      title: title,
      value: value,
      placeholder: placeholder,
      obscure: obscure,
      numeric: numeric,
      onChanged: onChanged,
    );
  }

  Widget _switchRow(
    BuildContext context, {
    required Glyph glyph,
    required String title,
    String? subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return ListRow(
      leading: GlyphIcon(glyph, size: 20, color: scheme.onSurfaceVariant),
      title: Text(title),
      subtitle: subtitle == null
          ? null
          : Text(
              subtitle,
              style: AppTextStyle.footnote.of(context).copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
      trailing: Switch(value: value, onChanged: onChanged),
    );
  }

  Widget _navRow(
    BuildContext context, {
    required Glyph glyph,
    required String title,
    required String value,
    required VoidCallback onTap,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ListRow(
        leading: GlyphIcon(glyph, size: 20, color: scheme.onSurfaceVariant),
        title: Text(title),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              value,
              style: AppTextStyle.body.of(context).copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(width: 4),
            GlyphIcon(
              AppGlyphs.chevronForward,
              size: 16,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }

  // ---- 子页 ----

  Future<void> _openListEditor({
    required String title,
    required String hint,
    required List<String> values,
    required ValueChanged<List<String>> onChanged,
  }) async {
    final result = await showSheet<List<String>>(
      context: context,
      builder: (_) => ListEditorSheet(
        title: title,
        hint: hint,
        values: values,
      ),
    );
    if (result != null) onChanged(result);
  }

  Future<void> _openVpnPortalPage() async {
    final result = await Navigator.of(context).push<VpnPortalResult>(
      CardPageRoute(
        builder: (_) => VpnPortalPage(
          enabled: _draft.enableVpnPortal,
          listenPort: _draft.vpnPortalListenPort,
          clients: _draft.vpnPortalClients,
        ),
      ),
    );
    if (result == null) return;
    _patch(_draft.copyWith(
      enableVpnPortal: result.enabled,
      vpnPortalListenPort: result.listenPort,
      vpnPortalClients: result.clients,
    ));
  }

  Future<void> _openAclPage() async {
    final result = await Navigator.of(context).push<List<AclChain>>(
      CardPageRoute(builder: (_) => AclPage(chains: _draft.aclChains)),
    );
    if (result == null) return;
    _patch(_draft.copyWith(aclChains: result));
  }

  Future<void> _openPortForwardPage() async {
    final result = await Navigator.of(context).push<List<PortForward>>(
      CardPageRoute(
        builder: (_) => PortForwardPage(forwards: _draft.portForwards),
      ),
    );
    if (result == null) return;
    _patch(_draft.copyWith(portForwards: result));
  }

  Future<void> _openDnsPage() async {
    final result = await Navigator.of(context).push<DnsEditResult>(
      CardPageRoute(
        builder: (_) => MagicDnsPage(
          enableMagicDns: _draft.enableMagicDns,
          dnsDomain: _draft.dnsDomain,
          zones: _draft.dnsZones,
        ),
      ),
    );
    if (result == null) return;
    _patch(_draft.copyWith(
      enableMagicDns: result.enableMagicDns,
      dnsDomain: result.dnsDomain,
      dnsZones: result.zones,
    ));
  }

  Future<void> _openChoice<T>({
    required String title,
    required List<T> options,
    required String Function(T) labelOf,
    required T current,
    required ValueChanged<T> onPicked,
  }) async {
    final result = await showSheet<T>(
      context: context,
      builder: (_) => ChoiceSheet<T>(
        title: title,
        options: options,
        labelOf: labelOf,
        current: current,
      ),
    );
    if (result != null) onPicked(result);
  }
}

/// 就地编辑的文本行。
///
/// 未聚焦时显示为「图标 + 标题 …… 值 + 箭头」，聚焦后标题收成小字、
/// 值变成真正的输入框——与 iOS 设置里的行为一致。
class _InlineTextField extends StatefulWidget {
  const _InlineTextField({
    required this.glyph,
    required this.title,
    required this.value,
    required this.onChanged,
    this.placeholder,
    this.obscure = false,
    this.numeric = false,
  });

  final Glyph glyph;
  final String title;
  final String value;
  final ValueChanged<String> onChanged;
  final String? placeholder;
  final bool obscure;
  final bool numeric;

  @override
  State<_InlineTextField> createState() => _InlineTextFieldState();
}

class _InlineTextFieldState extends State<_InlineTextField> {
  late final _controller = TextEditingController(text: widget.value);
  final _focus = FocusNode();
  var _editing = false;

  @override
  void initState() {
    super.initState();
    _focus.addListener(() {
      if (!_focus.hasFocus && _editing) {
        setState(() => _editing = false);
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (_editing) {
      // 编辑态必须保留标题。
      //
      // 之前这里只留图标 + 输入框，标题整行消失：输入框从原来「值」的位置
      // 左移到了标题的位置，看起来像把左边文字盖住了。现在标题固定占位、
      // 输入框在右侧原「值」的位置展开，行的左右结构在两种状态下一致。
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(
          children: [
            GlyphIcon(widget.glyph, size: 20, color: scheme.onSurfaceVariant),
            const SizedBox(width: 12),
            // 标题与静态态同宽同位置，切换时不跳动
            Expanded(
              flex: 4,
              child: Text(
                widget.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppTextStyle.body.of(context),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 6,
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                obscureText: widget.obscure,
                textAlign: TextAlign.end,
                keyboardType: widget.numeric
                    ? const TextInputType.numberWithOptions(decimal: false)
                    : TextInputType.text,
                onChanged: widget.onChanged,
                style: AppTextStyle.body.of(context),
                // 必须显式指定各态边框为 NoInputBorder。
                //
                // prism 的 TextField 聚焦时用 decoration.focusedBorder，
                // 未指定就回退到主题默认边框——那就是聚焦后冒出来的蓝框，
                // 它套在卡片行中间，与行的背景割裂，看起来像输入位置偏了。
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 8),
                  border: const NoInputBorder(),
                  enabledBorder: const NoInputBorder(),
                  focusedBorder: const NoInputBorder(),
                  disabledBorder: const NoInputBorder(),
                  errorBorder: const NoInputBorder(),
                  focusedErrorBorder: const NoInputBorder(),
                  // 编辑态不显示占位文字。
                  //
                  // placeholder 是**状态**描述（"未启用"/"未设置"），只在静态态
                  // 有意义；放进输入框会像已填内容，用户还要先删掉才能输入。
                  // 空字段留空、光标就位，是更直接的编辑起点。
                  hintText: null,
                ),
              ),
            ),
          ],
        ),
      );
    }
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        setState(() => _editing = true);
        _focus.requestFocus();
      },
      child: ListRow(
        leading:
            GlyphIcon(widget.glyph, size: 20, color: scheme.onSurfaceVariant),
        title: Text(widget.title),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              widget.value.isEmpty
                  ? (widget.placeholder ?? '未设置')
                  : (widget.obscure ? '••••••' : widget.value),
              style: AppTextStyle.body.of(context).copyWith(
                    color: widget.value.isEmpty
                        ? scheme.onSurfaceVariant.withValues(alpha: 0.6)
                        : scheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(width: 4),
            GlyphIcon(
              AppGlyphs.chevronForward,
              size: 16,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

/// 字符串列表编辑子页：逐条增删。
class ListEditorSheet extends StatefulWidget {
  const ListEditorSheet({
    super.key,
    required this.title,
    required this.hint,
    required this.values,
  });

  final String title;
  final String hint;
  final List<String> values;

  @override
  State<ListEditorSheet> createState() => _ListEditorSheetState();
}

class _ListEditorSheetState extends State<ListEditorSheet> {
  late final List<String> _items = [...widget.values];
  final _controller = TextEditingController();
  final _barListenable = ChangeNotifier();
  final _loading = ValueNotifier(false);

  @override
  void dispose() {
    _controller.dispose();
    _barListenable.dispose();
    _loading.dispose();
    super.dispose();
  }

  void _add() {
    final v = _controller.text.trim();
    if (v.isEmpty) return;
    setState(() {
      _items.add(v);
      _controller.clear();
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
          title: Text(widget.title),
          actions: [
            TonalButton(
              size: TonalButtonSize.compact,
              label: '完成',
              onPressed: () => Navigator.of(context).pop(_items),
            ),
            const SizedBox(width: 12),
          ],
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, context.contentTopPadding, 16, 32),
        children: [
          Row(
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: SurfaceLevel.block.colorOf(scheme),
                    borderRadius: BorderRadius.circular(AppCorner.sm),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: TextField(
                    controller: _controller,
                    style: AppTextStyle.body.of(context),
                    onSubmitted: (_) => _add(),
                    // 同 NetworkEditor 的行内输入框：去掉所有态边框，
                    // 只留外层 Container 的圆角填充块作为视觉边界；
                    // 也要压掉默认左右内边距，否则文字比背景块内缩一倍。
                    decoration: InputDecoration(
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                      border: const NoInputBorder(),
                      enabledBorder: const NoInputBorder(),
                      focusedBorder: const NoInputBorder(),
                      disabledBorder: const NoInputBorder(),
                      errorBorder: const NoInputBorder(),
                      focusedErrorBorder: const NoInputBorder(),
                      hintText: widget.hint,
                      hintStyle: AppTextStyle.body.of(context)
                          .copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              TonalButton(
                size: TonalButtonSize.compact,
                glyph: AppGlyphs.add,
                label: '添加',
                onPressed: _add,
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32),
              child: Center(
                child: Text(
                  '还没有条目',
                  style: AppTextStyle.body.of(context)
                      .copyWith(color: scheme.onSurfaceVariant),
                ),
              ),
            )
          else
            Card(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (var i = 0; i < _items.length; i++) ...[
                    if (i > 0)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(start: 16),
                        child: Container(
                          height: 0.5,
                          color: scheme.onSurface.withValues(alpha: 0.08),
                        ),
                      ),
                    ListRow(
                      title: Text(_items[i]),
                      trailing: GestureDetector(
                        onTap: () => setState(() => _items.removeAt(i)),
                        child: GlyphIcon(
                          AppGlyphs.removeCircle,
                          size: 20,
                          color: scheme.error,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 单选子页。
class ChoiceSheet<T> extends StatelessWidget {
  const ChoiceSheet({
    super.key,
    required this.title,
    required this.options,
    required this.labelOf,
    required this.current,
  });

  final String title;
  final List<T> options;
  final String Function(T) labelOf;
  final T current;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: ListView(
        padding: EdgeInsets.fromLTRB(16, context.contentTopPadding, 16, 32),
        children: [
          ListHeader(title: title, atTop: true),
          Card(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final o in options)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => Navigator.of(context).pop(o),
                    child: ListRow(
                      title: Text(labelOf(o)),
                      trailing: o == current
                          ? GlyphIcon(
                              AppGlyphs.check,
                              size: 20,
                              color: scheme.primary,
                            )
                          : const SizedBox(width: 20),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => ListHeader(title: title, atTop: true);
}
