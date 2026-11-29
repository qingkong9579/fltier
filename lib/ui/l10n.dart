/// 界面文案表。
///
/// 早先所有界面字符串都硬编码在 `Text('中文')` 里，设置中的语言开关
/// 只存值、不影响界面。这里把文案集中到一张表，按 locale 取对应的值。
///
/// 设计取舍：
/// * 用**普通类 + 字段**而不是 ARB/codegen。项目只有两种语言、字符串
///   三百余处，引入 codegen 会增加构建步骤，收益不足以抵消。
/// * 键名用语义（`settingsTitle`）而不是原文（`设置`），
///   这样改中文措辞不会牵动代码。
/// * 每个键都是一个 `String get`，缺失值在 Dart 分析期就会暴露，
///   不会出现"切到英文后空白"这种运行期问题。
library;

import 'package:flutter/widgets.dart';

/// 从 context 取当前文案。
///
/// 用法：`context.l10n.settingsTitle`
extension L10nContext on BuildContext {
  AppStrings get l10n => AppStrings.of(this);
}

class AppStrings {
  const AppStrings._({required this.isZh});

  final bool isZh;

  static const _zhDelegate = _AppStringsDelegate(true);
  static const _enDelegate = _AppStringsDelegate(false);

  static const localizationsDelegates = [_zhDelegate, _enDelegate];

  /// 允许的语言。跟随系统时由 Flutter 在其中匹配。
  static const supportedLocales = [Locale('zh'), Locale('en')];

  static AppStrings of(BuildContext context) =>
      Localizations.of<AppStrings>(context, AppStrings) ??
      const AppStrings._(isZh: true);

  String _t(String zh, String en) => isZh ? zh : en;

  // ---- 通用 ----
  String get cancel => _t('取消', 'Cancel');
  String get save => _t('保存', 'Save');
  String get done => _t('完成', 'Done');
  String get delete => _t('删除', 'Delete');
  String get edit => _t('编辑', 'Edit');
  String get add => _t('添加', 'Add');
  String get confirm => _t('确定', 'OK');
  String get close => _t('关闭', 'Close');
  String get none => _t('无', 'None');
  String get defaultLabel => _t('默认', 'Default');
  String get notSet => _t('未设置', 'Not set');
  String get notEnabled => _t('未启用', 'Disabled');
  String get enabled => _t('启用', 'Enabled');
  String get disabled => _t('已关闭', 'Off');
  String get on => _t('开', 'On');
  String get off => _t('关', 'Off');
  String get retry => _t('重试', 'Retry');

  // ---- 底部导航 ----
  String get tabDashboard => _t('仪表盘', 'Dashboard');
  String get tabPeers => _t('对端', 'Peers');
  String get tabNetworks => _t('网络', 'Networks');
  String get tabSettings => _t('设置', 'Settings');

  // ---- 仪表盘 ----
  String get dashboardTitle => _t('仪表盘', 'Dashboard');
  String get dashboardEditing => _t('编辑仪表盘', 'Edit dashboard');
  String get cardStatus => _t('状态', 'Status');
  String get cardSpeed => _t('网络速度', 'Network speed');
  String get cardNode => _t('本机节点', 'This node');
  String get cardVpn => _t('VPN', 'VPN');
  String get statusRunning => _t('运行中', 'Running');
  String get statusStopped => _t('已停止', 'Stopped');
  String get notConnected => _t('未连接', 'Not connected');
  String get uptime => _t('运行时长', 'Uptime');
  String get networkLabel => _t('网络', 'Network');
  String get peersLabel => _t('对端', 'Peers');
  String get upload => _t('上传', 'Upload');
  String get download => _t('下载', 'Download');
  String get totalPrefix => _t('总计', 'Total');
  String get busy => _t('处理中…', 'Working…');
  String get connected => _t('已连接', 'Connected');
  String get notEnabledLabel => _t('未启用', 'Not enabled');
  String get dragHint => _t('长按卡片拖动排序，点右上角移除', 'Long-press to drag, tap the badge to remove');
  String get hiddenSection => _t('已隐藏', 'Hidden');
  String get hostnameLabel => _t('主机名', 'Hostname');
  String get publicAddress => _t('公网地址', 'Public address');
  String get peerId => _t('Peer ID', 'Peer ID');
  String get coreVersion => _t('核心版本', 'Core version');
  String get listenAddresses => _t('监听地址', 'Listen addresses');
  String get directSuffix => _t(' 直连', ' direct');
  String get relaySuffix => _t(' 中继', ' relay');

  // ---- 对端 ----
  String get peersTitle => _t('对端', 'Peers');
  String get peersEmpty => _t('还没有对端', 'No peers yet');
  String get direct => _t('直连', 'Direct');
  String get relay => _t('中继', 'Relay');
  String get latency => _t('延迟', 'Latency');
  String get lossRate => _t('丢包', 'Loss');
  String get tunnelProto => _t('隧道', 'Tunnel');
  String get localAddr => _t('本地地址', 'Local address');
  String get remoteAddr => _t('远端地址', 'Remote address');
  String get routeLabel => _t('路由', 'Route');
  String get copied => _t('已复制', 'Copied');

  // ---- 网络列表 ----
  String get networksTitle => _t('网络', 'Networks');
  String get newNetwork => _t('新建网络', 'New network');
  String get virtualIp => _t('虚拟 IP', 'Virtual IP');
  String get autoAssign => _t('自动分配', 'Auto');
  String get startNetwork => _t('启动', 'Start');
  String get stopNetwork => _t('停止', 'Stop');
  String get copyConfig => _t('复制配置', 'Duplicate');
  String get sortNetworks => _t('排序', 'Sort');
  String get networkSortHint => _t('拖动调整顺序', 'Drag to reorder');

  // ---- 编辑器 ----
  String get editorNewTitle => _t('新建网络', 'New network');
  String get editorEditTitle => _t('编辑网络', 'Edit network');
  String get sectionAddress => _t('地址', 'Address');
  String get sectionConnection => _t('连接', 'Connection');
  String get sectionAdvanced => _t('高级', 'Advanced');
  String get autoIp => _t('自动分配 IP', 'Automatic IP');
  String get autoIpHint => _t('由网络内的 DHCP 分配', 'Assigned by DHCP in the network');
  String get mtu => _t('MTU', 'MTU');
  String get mtuDefault => _t('默认', 'Default');
  String get peerUrls => _t('节点地址', 'Peer addresses');
  String get listenerUrls => _t('监听地址', 'Listen addresses');
  String get socks5Port => _t('SOCKS5 端口', 'SOCKS5 port');
  String get portForward => _t('端口转发', 'Port forwarding');
  String get proxyCidrs => _t('代理网段', 'Proxy CIDRs');
  String get hostname => _t('主机名', 'Hostname');
  String get udpFec => _t('UDP 前向纠错', 'UDP forward error correction');
  String get udpFecHint => _t('弱网加速 · 实验性', 'Weak-network acceleration · experimental');
  String get magicDns => _t('Magic DNS', 'Magic DNS');
  String get vpnPortal => _t('VPN Portal', 'VPN Portal');
  String get accessControl => _t('访问控制', 'Access control');
  String get compression => _t('压缩算法', 'Compression');
  String get countSuffix => _t(' 个', '');
  String get recordSuffix => _t(' 条记录', ' records');
  String get chainSuffix => _t(' 条链', ' chains');
  String get ruleSuffix => _t(' 条', '');

  // ---- Magic DNS ----
  String get magicDnsTitle => _t('Magic DNS', 'Magic DNS');
  String get enableMagicDns => _t('启用 Magic DNS', 'Enable Magic DNS');
  String get domainSuffix => _t('域名后缀', 'Domain suffix');
  String get zones => _t('区域', 'Zones');
  String get zoneName => _t('区域名', 'Zone name');
  String get records => _t('记录', 'Records');
  String get recordName => _t('记录名', 'Record name');
  String get recordType => _t('类型', 'Type');
  String get recordValue => _t('值', 'Value');
  String get addZone => _t('添加区域', 'Add zone');
  String get addRecord => _t('添加记录', 'Add record');

  // ---- 端口转发 ----
  String get portForwardTitle => _t('端口转发', 'Port forwarding');
  String get bindIp => _t('监听地址', 'Bind address');
  String get bindPort => _t('监听端口', 'Bind port');
  String get dstIp => _t('目标地址', 'Destination');
  String get dstPort => _t('目标端口', 'Destination port');
  String get protocol => _t('协议', 'Protocol');
  String get addRule => _t('添加规则', 'Add rule');
  String get incompleteRule => _t('规则不完整，保存时会被跳过', 'Incomplete rule, skipped on save');

  // ---- ACL ----
  String get aclTitle => _t('访问控制', 'Access control');
  String get chains => _t('规则链', 'Chains');
  String get chainsHint => _t('未命中任何规则时执行默认动作', 'Default action applies when no rule matches');
  String get addChain => _t('添加规则链', 'Add chain');
  String get chainName => _t('链名称', 'Chain name');
  String get direction => _t('方向', 'Direction');
  String get defaultAction => _t('默认动作', 'Default action');
  String get action => _t('动作', 'Action');
  String get allow => _t('允许', 'Allow');
  String get deny => _t('拒绝', 'Deny');
  String get noop => _t('不处理', 'No-op');
  String get ruleName => _t('规则名称', 'Rule name');
  String get ports => _t('端口', 'Ports');
  String get portsHint => _t('80,443 或 8000-8100（留空表示不限）', '80,443 or 8000-8100 (empty for any)');
  String get namelessRule => _t('未命名规则', 'Unnamed rule');
  String get aclEmpty => _t('未配置访问控制，所有流量放行', 'No access control configured; all traffic allowed');

  // ---- VPN Portal ----
  String get vpnPortalTitle => _t('VPN Portal', 'VPN Portal');
  String get vpnPortalService => _t('服务', 'Service');
  String get enableVpnPortal => _t('启用 VPN Portal', 'Enable VPN Portal');
  String get vpnPortalHint => _t('让 WireGuard 客户端接入本网络', 'Let WireGuard clients join this network');
  String get listenPort => _t('监听端口', 'Listen port');
  String get clients => _t('客户端', 'Clients');
  String get clientsHint => _t('虚拟 IP 需带前缀长，如 10.14.14.2/24', 'Virtual IP needs a prefix, e.g. 10.14.14.2/24');
  String get addClient => _t('添加客户端', 'Add client');
  String get clientsEmpty => _t('未添加客户端也能启动，对方需自行配置', 'Works without clients; peers configure themselves');
  String get virtualIpLabel => _t('虚拟 IP', 'Virtual IP');
  String get ipNeedsPrefix => _t('需要带前缀长，例如 10.14.14.2/24', 'Needs a prefix, e.g. 10.14.14.2/24');

  // ---- 设置 ----
  String get settingsTitle => _t('设置', 'Settings');
  String get sectionConnectionSettings => _t('连接', 'Connection');
  String get configServer => _t('配置服务器', 'Config server');
  String get configServerHint => _t('远程下发网络配置', 'Fetch network configs remotely');
  String get autoConnect => _t('开机自动连接', 'Auto connect');
  String get autoConnectHint => _t('启动应用后自动恢复上次的网络', 'Restore the last network on launch');
  String get sectionAppearance => _t('外观', 'Appearance');
  String get themeMode => _t('主题模式', 'Theme mode');
  String get followSystem => _t('跟随系统', 'System');
  String get light => _t('浅色', 'Light');
  String get dark => _t('深色', 'Dark');
  String get language => _t('语言', 'Language');
  String get chinese => _t('中文', 'Chinese');
  String get english => _t('English', 'English');
  String get liquidGlass => _t('液态玻璃', 'Liquid glass');
  String get pureBlack => _t('纯黑模式', 'Pure black');
  String get pureBlackHint => _t('深色主题使用纯黑底，适合 OLED 屏', 'Black background in dark mode, suited to OLED');
  String get sectionCore => _t('核心', 'Core');
  String get sectionAbout => _t('关于', 'About');
  String get versionCredits => _t('版本与致谢', 'Version and credits');
  String get versionCreditsHint => _t('核心 2.7.1 · GPL-3.0', 'Core 2.7.1 · GPL-3.0');

  // ---- 主题 ----
  String get themeTitle => _t('液态玻璃', 'Liquid glass');
  String get glassUnavailable => _t('不可用', 'Unavailable');
  String get glassUnsupportedHint => _t(
        '当前渲染环境不支持液态玻璃：该效果需要 GPU 着色器，软件渲染下会失败。真机上可正常使用。',
        'Liquid glass is unavailable here: it needs GPU shaders and fails under software rendering. It works on a real device.',
      );
  String get glassNone => _t('关闭', 'Off');
  String get glassStandard => _t('标准', 'Standard');
  String get glassUltra => _t('极致', 'Ultra');

  // ---- 关于 ----
  String get aboutTitle => _t('关于', 'About');
  String get appTagline => _t('EasyTier 的 Flutter 客户端', 'A Flutter client for EasyTier');
  String get checkUpdate => _t('检查更新', 'Check for updates');
  String get checking => _t('检查中…', 'Checking…');
  String get infoSection => _t('信息', 'Info');
  String get appVersion => _t('应用版本', 'App version');
  String get coreVersionLabel => _t('EasyTier 核心', 'EasyTier core');
  String get uiFramework => _t('界面框架', 'UI framework');
  String get license => _t('开源许可', 'License');
  String get linksSection => _t('链接', 'Links');
  String get sourceCode => _t('源代码', 'Source code');
  String get allReleases => _t('所有发布版本', 'All releases');
  String get feedback => _t('问题反馈', 'Report an issue');
  String get creditsSection => _t('致谢', 'Credits');
  String get copyLink => _t('复制链接', 'Copy link');
  String get roleCore => _t('组网内核', 'Mesh core');
  String get roleUiRef => _t('界面参照', 'UI reference');
  String get roleDesignSystem => _t('设计系统', 'Design system');
  String get gplNotice => _t('本程序以 GPL-3.0 分发，不提供任何担保', 'Distributed under GPL-3.0, without warranty');
  String get updateAvailable => _t('有新版本', 'Update available');
  String get upToDate => _t('已是最新版本', 'Up to date');
  String get updateFailed => _t('检查失败', 'Check failed');
  String get gotoDownload => _t('发布页', 'Release page');
  String get downloadAndInstall => _t('下载并安装', 'Download and install');
  String get downloading => _t('下载中…', 'Downloading…');
  String get connecting => _t('正在连接…', 'Connecting…');
  String get installHandedOff => _t('已交给系统安装器，请按提示完成安装', 'Handed to the system installer; follow its prompts');
  String get linkCopied => _t('链接已复制', 'Link copied');
  String get linkCopiedHint => _t('链接已复制，可粘贴到浏览器打开', 'Link copied; paste it into a browser');
  String get currentVersionPrefix => _t('当前 v', 'Current v');


  String get versionLabel => _t('版本', 'Version');
  String get localTunnel => _t('本地隧道', 'Local tunnel');
  String get remoteTunnel => _t('远端隧道', 'Remote tunnel');
  String get viaRelay => _t('经中继', 'via relay');
  String get sent => _t('发送', 'Sent');
  String get received => _t('接收', 'Received');
  String get noPeersYet => _t('暂无连接的对端', 'No peers connected');
  String get noPeersHint => _t('启动网络后，这里会列出所有可达节点', 'Start a network to list reachable nodes');
  String get virtualIpv4 => _t('虚拟 IPv4', 'Virtual IPv4');
  String get mtuDefaultHint => _t('默认 1380', 'Default 1380');
  String get emptyDash => _t('—', '—');

  String get forwardingRules => _t('转发规则', 'Forwarding rules');
  String get addForward => _t('添加转发', 'Add forwarding');
  String get noForwardRules => _t('还没有转发规则', 'No forwarding rules yet');
  String get addressIncomplete => _t('地址未填完整', 'Incomplete address');
  String get incompleteSkipped => _t('地址不完整，保存时这条会被跳过', 'Incomplete; skipped on save');
  String get themeTitleShort => _t('主题', 'Theme');
  String get glassUnsupportedLong => _t(
        '当前渲染环境不支持液态玻璃：该效果需要 GPU 着色器，软件渲染下会失败。真机上可正常使用。',
        'Liquid glass is unavailable: it needs GPU shaders and fails under software rendering. It works on a real device.',
      );
  String get maskedDots => '••••••';


  // ---- 高级设置补充 ----
  String get encryptionAlgo => _t('加密算法', 'Encryption');
  String get mtuLabel => _t('MTU', 'MTU');
  String get devName => _t('网卡名', 'Device name');
  String get devNameHint => _t('留空则自动选择', 'Picked automatically when empty');
  String get bindDevice => _t('绑定网卡', 'Bind device');
  String get bindDeviceHint => _t('关闭可在部分网络下避免收发失败', 'Disabling can help on some networks');
  String get multiThread => _t('多线程', 'Multithreaded');
  String get multiThreadHint => _t('关闭可降低 CPU 占用', 'Disable to lower CPU use');
  String get latencyFirst => _t('延迟优先', 'Latency first');
  String get latencyFirstHint => _t('优先选低延迟路径', 'Prefer the lowest-latency path');
  String get enableIpv6 => _t('IPv6', 'IPv6');
  String get enableIpv6Hint => _t('关闭则只用 IPv4', 'Off means IPv4 only');
  String get encryptionEnable => _t('加密', 'Encryption');
  String get encryptionHint => _t('关闭后流量不再加密', 'Traffic is sent unencrypted when off');
  String get privateMode => _t('私有模式', 'Private mode');
  String get privateModeHint => _t('拒绝未授权的节点接入', 'Refuse peers that are not authorised');
  String get exitNode => _t('作为出口节点', 'Act as exit node');
  String get exitNodeHint => _t('让其他节点经本机访问公网', 'Let other peers reach the internet through this node');
  String get relayAllRpc => _t('中继所有 RPC', 'Relay all RPC');
  String get relayAllRpcHint => _t('经本机转发节点间管理请求', 'Forward management calls between peers');
  String get udpBroadcastRelay => _t('UDP 广播中继', 'UDP broadcast relay');
  String get udpBroadcastRelayHint => _t('转发局域网广播报文', 'Relay LAN broadcast packets');
  String get holePunching => _t('打洞', 'Hole punching');
  String get disableTcpHolePunching => _t('禁用 TCP 打洞', 'Disable TCP hole punching');
  String get disableUdpHolePunching => _t('禁用 UDP 打洞', 'Disable UDP hole punching');
  String get disableSymHolePunching => _t('禁用对称 NAT 打洞', 'Disable symmetric-NAT hole punching');
  String get disableUpnp => _t('禁用 UPnP', 'Disable UPnP');
  String get disableUpnpHint => _t('不向路由器申请端口映射', 'Do not ask the router for a port mapping');
  String get p2pGroup => _t('P2P', 'P2P');
  String get disableP2p => _t('禁用 P2P', 'Disable P2P');
  String get p2pOnly => _t('仅 P2P', 'P2P only');
  String get p2pOnlyHint => _t('不经过中继', 'Never relay through another peer');
  String get lazyP2p => _t('惰性 P2P', 'Lazy P2P');
  String get needP2p => _t('必须 P2P', 'Require P2P');
  String get recvLimit => _t('接收限速', 'Receive limit');
  String get recvLimitHint => _t('单位 bps，留空不限', 'In bps; empty means unlimited');
  String get kcpQuic => _t('KCP / QUIC', 'KCP / QUIC');
  String get enableKcpProxy => _t('KCP 代理', 'KCP proxy');
  String get disableKcpInput => _t('拒绝 KCP 接入', 'Refuse KCP inbound');
  String get enableQuicProxy => _t('QUIC 代理', 'QUIC proxy');
  String get disableQuicInput => _t('拒绝 QUIC 接入', 'Refuse QUIC inbound');
  String get fecKcp => _t('KCP 启用 FEC', 'FEC for KCP');
  String get fecQuic => _t('QUIC 启用 FEC', 'FEC for QUIC');
  String get listenersLabel => _t('监听地址', 'Listeners');
  String get mappedListeners => _t('映射监听地址', 'Mapped listeners');
  String get mappedListenersHint => _t('公网地址与本地端口的映射', 'Public address mapped to a local port');

  // ---- 补漏 ----
  String staticRecords(int n) => _t('静态记录 $n 条', '$n static records');
  String clientN(int n) => _t('客户端 $n', 'Client $n');
  String get glassUnsupportedShort => _t(
        '当前渲染环境不支持液态玻璃：该效果需要 GPU 着色器，软件渲染下会失败。真机上可正常使用。',
        'Liquid glass is unavailable: it needs GPU shaders and fails under software rendering. It works on a real device.',
      );

  // ---- 带参数的组合文案 ----
  String totalOf(String v) => _t('总计 $v', 'Total $v');
  String peersDirect(int n) => _t('$n 直连', '$n direct');
  String peersRelay(int n) => _t(' · $n 中继', ' · $n relay');
  String countItems(int n) => _t('$n 个', '$n');
  String countRecords(int n) => _t('$n 条记录', '$n records');
  String countChains(int n) => _t('$n 条链', '$n chains');
  String countRules(int n) => _t('$n 条', '$n');
  String countClients(int n) => _t('$n 个客户端', '$n clients');
  String updateAvailTitle(String tag) => _t('有新版本 $tag', 'Version $tag available');
  String currentVersionIs(String v) => _t('当前 v$v', 'Current v$v');
  String copiedName(String name) => _t('已复制 $name 的地址', 'Copied the link to $name');
  String nodesCount(int n) => _t('$n 个节点', '$n nodes');

  // ---- 第二轮补充 ----
  String get configServerMissing => _t('配置服务器未在本版本实现', 'Config server is not implemented in this build');
  String get editLayout => _t('编辑布局', 'Edit layout');
  String get createManually => _t('手动创建', 'Create manually');
  String get importFromFile => _t('从文件导入', 'Import from file');
  String get importFromLink => _t('从链接导入', 'Import from link');
  String get importFileMissing => _t('文件导入尚未接入文件选择器', 'File import needs a file picker, not wired yet');
  String get importLinkMissing => _t('链接导入尚未实现', 'Link import is not implemented yet');
  String get notConfigured => _t('未配置', 'Not configured');
  String get toggle => _t('开关', 'Toggle');
  String get magicDnsHint => _t('允许网络内按域名互相访问', 'Let the network resolve names');
  String get domain => _t('域', 'Domain');
  String get defaultDomain => _t('默认 et.net.', 'et.net.');
  String get recordsHint => _t('每条记录需填写名称与值', 'Each record needs a name and a value');
  String get noZones => _t('还没有区域', 'No zones yet');
  String get zoneOriginHint => _t('区原点，如 et.net.', 'Zone origin, e.g. et.net.');
  String get textNoQuotes => _t('文本（无需加引号）', 'Text (no quotes needed)');
  String get recordValueHint => _t('记录值', 'Record value');
  String get recordNameHint => _t('记录名称', 'Record name');
  String get noNetworks => _t('还没有网络配置', 'No network configs yet');
  String get createNetwork => _t('创建网络', 'Create a network');
  String get sectionBasic => _t('基本信息', 'Basic');
  String get instanceNameLabel => _t('实例名称', 'Instance name');
  String get instanceNameHint => _t('留空则用网络名', 'Defaults to the network name');
  String get networkName => _t('网络名称', 'Network name');
  String get networkNameHint => _t('同一网络需一致', 'Must match within a network');
  String get networkSecret => _t('网络密钥', 'Network secret');
  String get networkSecretHint => _t('留空表示不加密', 'Leave empty for no encryption');
  String get virtualIpAddress => _t('虚拟 IP 地址', 'Virtual IP address');
  String get virtualIpHint => _t('例如 10.144.144.1/24', 'e.g. 10.144.144.1/24');
  String get ipNeedsFullAddress => _t('仅在地址填写完整后生效', 'Applies once the address is complete');
  String badCidr(String v) => _t('代理网段格式不对：$v', 'Bad CIDR: $v');
  String badListener(String v) =>
      _t('监听地址格式不对：$v', 'Bad listener address: $v');
  String badPeerUrl(String v) =>
      _t('节点地址格式不对：$v', 'Bad peer address: $v');
  String get noEntries => _t('还没有条目', 'No entries yet');
  String get portsHint2 => _t('80,443 或 8000-8100（留空表示不限）', '80,443 or 8000-8100 (empty for any)');
  String get instanceId => _t('实例 ID', 'Instance ID');
  String get core => _t('核心', 'Core');
  String get config => _t('配置', 'Config');
  String get current => _t('当前', 'Current');
  String get secretRequired => _t('网络密钥不能为空', 'Network secret is required');
  String get nameRequired => _t('网络名称不能为空', 'Network name is required');
  String get uuidRequired => _t('实例 ID 必须是标准 UUID', 'Instance ID must be a valid UUID');
  String get import => _t('导入', 'Import');
  String get export => _t('导出', 'Export');
  String get share => _t('分享', 'Share');
  String get unknownError => _t('未知错误', 'Unknown error');
  String get copySucceeded => _t('复制成功', 'Copied');
  String get deleted => _t('已删除', 'Deleted');
  String get saved => _t('已保存', 'Saved');
  String get startFailed => _t('启动失败', 'Failed to start');
  String get stopFailed => _t('停止失败', 'Failed to stop');
  String get connecting2 => _t('连接中…', 'Connecting…');
  String get disconnect => _t('断开连接', 'Disconnect');
  String get connect => _t('连接', 'Connect');
  String get loadingPeers => _t('正在获取对端…', 'Loading peers…');
  String get noData => _t('暂无数据', 'No data');
}

class _AppStringsDelegate extends LocalizationsDelegate<AppStrings> {
  const _AppStringsDelegate(this.isZh);

  final bool isZh;

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<AppStrings> load(Locale locale) async =>
      AppStrings._(isZh: locale.languageCode != 'en');

  @override
  bool shouldReload(_AppStringsDelegate old) => false;
}
