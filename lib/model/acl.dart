/// ACL 规则模型。
///
/// 结构由真实核心的报错逐层探测得出（不是猜的）：
/// `acl` 是单个 struct 且只接受 `acl_v1`；`acl_v1` 含 `chains` 与 `group`；
/// chain 的 `chain_type` 取 `UnspecifiedChain` / `Inbound` / `Outbound` / `Forward`；
/// rule 的 `protocol` 取 `Unspecified` / `TCP` / `UDP` / `ICMP` / `ICMPv6` / `Any`。
///
/// **枚举一律写字符串名**：写数字会被核心拒绝（实测 `protocol = 6` 报
/// "invalid value: integer 6, expected one of [...]"）。
library;

enum AclChainType {
  inbound('Inbound', '入站'),
  outbound('Outbound', '出站'),
  forward('Forward', '转发');

  const AclChainType(this.value, this.label);
  final String value;
  final String label;

  static AclChainType fromValue(String v) =>
      values.firstWhere((e) => e.value == v, orElse: () => inbound);
}

enum AclProtocol {
  any('Any', '全部'),
  tcp('TCP', 'TCP'),
  udp('UDP', 'UDP'),
  icmp('ICMP', 'ICMP'),
  icmpv6('ICMPv6', 'ICMPv6');

  const AclProtocol(this.value, this.label);
  final String value;
  final String label;

  static AclProtocol fromValue(String v) =>
      values.firstWhere((e) => e.value == v, orElse: () => any);
}

enum AclAction {
  allow('Allow', '允许'),
  drop('Drop', '拒绝'),
  noop('Noop', '不处理');

  const AclAction(this.value, this.label);
  final String value;
  final String label;

  static AclAction fromValue(String v) =>
      values.firstWhere((e) => e.value == v, orElse: () => drop);
}

/// 单条规则。
class AclRule {
  const AclRule({
    this.name = '',
    this.action = AclAction.allow,
    this.protocol = AclProtocol.any,
    this.ports = const [],
    this.sourcePorts = const [],
    this.sourceIps = const [],
    this.destinationIps = const [],
    this.enabled = true,
    this.priority = 1000,
    this.stateful = false,
  });

  final String name;
  final AclAction action;
  final AclProtocol protocol;

  /// 端口用字符串表示，支持 `80` 与 `8000-8100` 两种写法。
  final List<String> ports;
  final List<String> sourcePorts;
  final List<String> sourceIps;
  final List<String> destinationIps;
  final bool enabled;

  /// 数值越小越先匹配。
  final int priority;
  final bool stateful;

  AclRule copyWith({
    String? name,
    AclAction? action,
    AclProtocol? protocol,
    List<String>? ports,
    List<String>? sourcePorts,
    List<String>? sourceIps,
    List<String>? destinationIps,
    bool? enabled,
    int? priority,
    bool? stateful,
  }) =>
      AclRule(
        name: name ?? this.name,
        action: action ?? this.action,
        protocol: protocol ?? this.protocol,
        ports: ports ?? this.ports,
        sourcePorts: sourcePorts ?? this.sourcePorts,
        sourceIps: sourceIps ?? this.sourceIps,
        destinationIps: destinationIps ?? this.destinationIps,
        enabled: enabled ?? this.enabled,
        priority: priority ?? this.priority,
        stateful: stateful ?? this.stateful,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'action': action.value,
        'protocol': protocol.value,
        'ports': ports,
        'sourcePorts': sourcePorts,
        'sourceIps': sourceIps,
        'destinationIps': destinationIps,
        'enabled': enabled,
        'priority': priority,
        'stateful': stateful,
      };

  factory AclRule.fromJson(Map<String, dynamic> j) => AclRule(
        name: j['name'] as String? ?? '',
        action: AclAction.fromValue(j['action'] as String? ?? 'Allow'),
        protocol: AclProtocol.fromValue(j['protocol'] as String? ?? 'Any'),
        ports: _strList(j['ports']),
        sourcePorts: _strList(j['sourcePorts']),
        sourceIps: _strList(j['sourceIps']),
        destinationIps: _strList(j['destinationIps']),
        enabled: j['enabled'] as bool? ?? true,
        priority: j['priority'] as int? ?? 1000,
        stateful: j['stateful'] as bool? ?? false,
      );
}

/// 一条链（入站/出站/转发）里的规则集合。
class AclChain {
  const AclChain({
    this.name = '',
    this.type = AclChainType.inbound,
    this.enabled = true,
    this.defaultAction = AclAction.drop,
    this.rules = const [],
  });

  final String name;
  final AclChainType type;
  final bool enabled;

  /// 没有规则命中时的动作。默认 Drop：白名单模型比黑名单安全。
  final AclAction defaultAction;
  final List<AclRule> rules;

  AclChain copyWith({
    String? name,
    AclChainType? type,
    bool? enabled,
    AclAction? defaultAction,
    List<AclRule>? rules,
  }) =>
      AclChain(
        name: name ?? this.name,
        type: type ?? this.type,
        enabled: enabled ?? this.enabled,
        defaultAction: defaultAction ?? this.defaultAction,
        rules: rules ?? this.rules,
      );

  Map<String, dynamic> toJson() => {
        'name': name,
        'type': type.value,
        'enabled': enabled,
        'defaultAction': defaultAction.value,
        'rules': rules.map((r) => r.toJson()).toList(),
      };

  factory AclChain.fromJson(Map<String, dynamic> j) => AclChain(
        name: j['name'] as String? ?? '',
        type: AclChainType.fromValue(j['type'] as String? ?? 'Inbound'),
        enabled: j['enabled'] as bool? ?? true,
        defaultAction: AclAction.fromValue(j['defaultAction'] as String? ?? 'Drop'),
        rules: ((j['rules'] as List?) ?? const [])
            .map((e) => AclRule.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
      );
}

List<String> _strList(Object? v) =>
    ((v as List?) ?? const []).map((e) => e.toString()).toList();
