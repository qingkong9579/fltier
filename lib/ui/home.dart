import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import 'l10n.dart';

import '../core/core_controller.dart';
import '../core/settings_store.dart';
import '../model/network_config.dart';
import 'icons/app_glyphs.dart';
import 'prism_page.dart';
import 'views/network_editor_page.dart';
import 'views/networks_view.dart';
import 'views/peers_view.dart';
import 'views/settings_view.dart';
import 'views/about_page.dart';
import 'views/theme_settings_page.dart';
import 'views/sort_networks_sheet.dart';
import 'widgets/dashboard_cards.dart';

/// 应用骨架：四个 Tab + 悬浮 dock，与 FlClash 的 `PageLabel` 对应。
enum PageTab { dashboard, peers, networks, settings }

class HomePage extends StatefulWidget {
  const HomePage({super.key, this.settings});

  /// 应用级设置；可能为 null（尚未从磁盘载入）。
  final SettingsStore? settings;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  var _index = 0;
  final _core = CoreController();
  var _ready = false;
  String? _selectedNetworkId;

  /// 仪表盘编辑模式。铅笔进入，对勾退出（照 FlClash）。
  var _editingDashboard = false;
  var _cardOrder = DashboardCardKind.values.toList();
  var _hiddenCards = <DashboardCardKind>{};

  /// 从持久化值还原布局。
  ///
  /// 存的是名字：未知名字丢弃、缺失的补到末尾。
  /// 这样将来增删卡片种类时，旧布局不会读成乱序或丢卡片。
  void _restoreLayout() {
    final s = widget.settings;
    if (s == null) return;
    final saved = s.cardOrder;
    if (saved.isNotEmpty) {
      final restored = <DashboardCardKind>[];
      for (final name in saved) {
        final kind = DashboardCardKind.values
            .where((k) => k.name == name)
            .firstOrNull;
        if (kind != null && !restored.contains(kind)) restored.add(kind);
      }
      // 补上新增的卡片，保证不会因旧值而消失
      for (final k in DashboardCardKind.values) {
        if (!restored.contains(k)) restored.add(k);
      }
      _cardOrder = restored;
    }
    final hidden = s.hiddenCards;
    _hiddenCards = {
      for (final name in hidden)
        if (DashboardCardKind.values.where((k) => k.name == name).firstOrNull
            case final k?)
          k,
    };
  }

  /// 底部标签。文案随语言变化，所以是方法而不是 const 列表——
  /// const 里不能取 context。
  List<({String label, Glyph glyph})> _tabsOf(BuildContext context) => [
        (label: context.l10n.tabDashboard, glyph: AppGlyphs.dashboard),
        (label: context.l10n.tabPeers, glyph: AppGlyphs.proxies),
        (label: context.l10n.tabNetworks, glyph: AppGlyphs.profiles),
        (label: context.l10n.settingsTitle, glyph: AppGlyphs.tools),
      ];

  @override
  void initState() {
    // 磁贴会把应用拉到前台再执行动作（遥控器模式）。应用已经在运行
    // 时 initState 不会再跑，只能靠生命周期回调补一次消费。
    WidgetsBinding.instance.addObserver(this);
    super.initState();
    _core.addListener(_onCoreChanged);
    _core.init().then((_) {
      debugPrint('INIT_DONE');
      if (mounted) setState(() => _ready = true);
    }).catchError((Object e, StackTrace st) {
      debugPrint('INIT_FAILED: $e');
      debugPrint('$st');
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      _core.applyPendingTileAction();
    }
  }

  @override
  void didUpdateWidget(HomePage old) {
    super.didUpdateWidget(old);
    // settings 是从磁盘异步载入的：HomePage 第一次构建时它还是 null，
    // 而 initState 只跑一次。不在这里补读，持久化的布局永远不会被应用
    // ——实测「关掉状态卡、重启后又出现」就是这个原因。
    if (old.settings == null && widget.settings != null) {
      setState(_restoreLayout);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _core.removeListener(_onCoreChanged);
    _core.dispose();
    super.dispose();
  }

  void _onCoreChanged() => setState(() {});

  void _showNotice(String msg) => _core.setError(msg);

  void _showConfigServerNotice(BuildContext context) =>
      _showNotice(context.l10n.configServerMissing);

  /// 打开主题设置页（FlClash 把主题单独成页，这里同样处理）。
  void _openThemePage() {
    Navigator.of(context).push<void>(
      CardPageRoute(
        builder: (_) => ThemeSettingsPage(settings: widget.settings),
      ),
    );
  }

  /// 打开关于页（含检查更新）。
  void _openAboutPage() {
    Navigator.of(context).push<void>(
      CardPageRoute(
        builder: (_) => const AboutPage(),
      ),
    );
  }

  Future<void> _toggle(NetworkConfig config) async {
    if (_core.isRunning) {
      await _core.stop();
    } else {
      await _core.start(config);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tab = _tabsOf(context)[_index];
    if (!_ready) {
      return const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: SizedBox.shrink()),
      );
    }

    return PrismPage(
      title: _index == 0 && _editingDashboard ? context.l10n.dashboardEditing : tab.label,
      actions: _actionsFor(context),
      body: switch (_index) {
        0 => DashboardView(
            core: _core,
            editing: _editingDashboard,
            order: _cardOrder,
            hidden: _hiddenCards,
            onLayoutChanged: (order, hidden) {
              setState(() {
                _cardOrder = order;
                _hiddenCards = hidden;
              });
              // 落库：重启后保持用户排好的顺序
              widget.settings?.setDashboardLayout(
                order.map((k) => k.name).toList(),
                hidden.map((k) => k.name).toList(),
              );
            },
            onToggle: () {
              final target = _core.runningConfig ?? _core.configs.firstOrNull;
              if (target != null) _toggle(target);
            },
          ),
        1 => PeersView(peers: _core.peers),
        2 => NetworksView(
            networks: _core.configs,
            selectedId: _selectedNetworkId,
            runningId: _core.runningConfig?.instanceId,
            onSelect: (c) => setState(() => _selectedNetworkId = c.instanceId),
            onToggle: _toggle,
            onEdit: (c) => _editNetwork(context, c),
            onDelete: (c) => _core.deleteConfig(c),
            onCopy: (c) => _core.duplicateConfig(c),
            onCreate: () => _createNetwork(context),
          ),
        _ => SettingsView(
            settings: widget.settings,
            onOpenConfigServer: () => _showConfigServerNotice(context),
            onOpenTheme: _openThemePage,
            onOpenAbout: _openAboutPage,
          ),
      },
      foot: NavigationDock(
        destinations: [
          for (final t in _tabsOf(context))
            NavigationDockDestination(glyph: t.glyph, label: t.label),
        ],
        selectedIndex: _index,
        onSelected: (i) => setState(() => _index = i),
      ),
    );
  }

  /// 顶栏右侧动作，材质完全照 FlClash 的 `Scaffold`：
  ///
  /// - 每个按钮是 `AppBarActionButton`，它内部用 `BarItemGlyph` 并对齐
  ///   栏内图标尺寸；普通 `IconButton` 的布局与它不同
  /// - 超过一个按钮时套 `TonalButtonGroup`，于是多个按钮共享同一个
  ///   全圆角胶囊底（`AppShape.full` + `raisedSurfaceLevel` 背景），
  ///   这正是 FlClash 顶栏那种"一组按钮一块底"的材质
  /// - 弹菜单不手写 `PopupAnchor`：给 `IconButtonData.menuItems` 即可，
  ///   `AppBarActionButton` 会自己包
  List<Widget> _actionsFor(BuildContext context) {
    final datas = switch (_index) {
      // 仪表盘：编辑态给对勾，否则给铅笔
      0 => <IconButtonData>[
          if (_editingDashboard)
            IconButtonData(
              glyph: AppGlyphs.check,
              onPressed: () => setState(() => _editingDashboard = false),
              tooltip: context.l10n.done,
            )
          else
            IconButtonData(
              glyph: AppGlyphs.edit,
              onPressed: () => setState(() => _editingDashboard = true),
              tooltip: context.l10n.dashboardEditing,
            ),
        ],
      2 => _networkActions(context),
      _ => <IconButtonData>[
          IconButtonData(
            glyph: _index == 0 ? AppGlyphs.edit : AppGlyphs.add,
            onPressed: null,
            tooltip: _index == 0 ? context.l10n.editLayout : context.l10n.add,
          ),
        ],
    };
    if (datas.isEmpty) return const [];
    // 只有一个按钮时不套组，否则会出现一圈没有邻居的胶囊底
    if (datas.length == 1) {
      return [AppBarActionButton(data: datas.first)];
    }
    return [
      TonalButtonGroup(
        children: [
          for (final d in datas) AppBarActionButton(data: d),
        ],
      ),
      const SizedBox(width: appBarActionSpace),
    ];
  }

  /// 网络页：排序 + 新建。顺序与 FlClash 的 iconActions/actions 一致。
  List<IconButtonData> _networkActions(BuildContext context) => [
        if (_core.configs.isNotEmpty)
          IconButtonData(
            glyph: AppGlyphs.sort,
            onPressed: _openSortSheet,
            tooltip: context.l10n.sortNetworks,
          ),
        IconButtonData(
          glyph: AppGlyphs.addCircle,
          onPressed: null,
          tooltip: context.l10n.newNetwork,
          // 非空即表示"点这个按钮弹菜单"，走按钮同款的锚定浮层
          menuItems: () => [
            PopupMenuItem(
              glyph: AppGlyphs.edit,
              label: context.l10n.createManually,
              onPressed: () => _createNetwork(context),
            ),
            PopupMenuItem(
              glyph: AppGlyphs.importFile,
              label: context.l10n.importFromFile,
              onPressed: () => _importFromFile(context),
            ),
            PopupMenuItem(
              glyph: AppGlyphs.link,
              label: context.l10n.importFromLink,
              onPressed: () => _importFromLink(context),
            ),
          ],
        ),
      ];

  /// 排序：用 prism 的 sheet 承载可拖拽列表。
  void _openSortSheet() {
    showSheet<void>(
      context: context,
      builder: (_) => SortNetworksSheet(
        configs: _core.configs,
        onReorder: _core.applyOrder,
      ),
    );
  }

  void _importFromFile(BuildContext context) {
    // 导入需要平台文件选择器；先给出明确提示而不是静默失败
    _core.setError(context.l10n.importFileMissing);
  }

  void _importFromLink(BuildContext context) {
    _core.setError(context.l10n.importLinkMissing);
  }

  Future<void> _createNetwork(BuildContext context) async {
    await _openEditor(context, null);
  }

  Future<void> _editNetwork(BuildContext context, NetworkConfig config) async {
    await _openEditor(context, config);
  }

  /// 打开配置编辑器。
  ///
  /// 用 prism 的 Dialog 承载表单；保存时先做一次 TOML 本地校验
  /// （`_validate`），再写库——核心解析失败会整份拒绝，代价比表单校验大。
  Future<void> _openEditor(
    BuildContext context,
    NetworkConfig? existing,
  ) async {
    // 用 prism 的 CardPageRoute：它带侧滑返回与卡片推入转场，
    // 和 app 其余页面一致；MaterialPageRoute 的转场风格不匹配。
    final result = await Navigator.of(context).push<NetworkConfig>(
      CardPageRoute(builder: (_) => NetworkEditorPage(existing: existing)),
    );
    if (result == null) return;
    if (existing == null) {
      await _core.addConfig(result);
    } else {
      await _core.updateConfig(result);
    }
  }
}

extension<T> on List<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
