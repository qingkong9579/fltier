import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

import '../model/peer.dart';

/// 状态语义色。
///
/// prism 的 `ColorScheme` 只有 primary/error 这类角色色，没有「健康/警告」——
/// FlClash 是在自己的 `colorScheme` 扩展里补的。这里用同样思路：
/// 按明暗模式给一组固定值，避免界面上到处散落 `Color(0xFF...)`。
abstract final class StatusColors {
  static const _green = Color(0xFF34C759);
  static const _greenDark = Color(0xFF30D158);
  static const _orange = Color(0xFFFF9500);
  static const _orangeDark = Color(0xFFFF9F0A);
  static const _red = Color(0xFFFF3B30);
  static const _redDark = Color(0xFFFF453A);

  static bool _dark(BuildContext c) =>
      Theme.of(c).colorScheme.brightness == Brightness.dark;

  static Color success(BuildContext c) => _dark(c) ? _greenDark : _green;
  static Color warning(BuildContext c) => _dark(c) ? _orangeDark : _orange;
  static Color danger(BuildContext c) => _dark(c) ? _redDark : _red;

  /// 延迟分档配色：延迟越低越绿。
  static Color ofLatency(BuildContext c, LatencyTier tier) => switch (tier) {
        LatencyTier.fast => success(c),
        LatencyTier.medium => warning(c),
        LatencyTier.slow => danger(c),
        LatencyTier.unknown => Theme.of(c).colorScheme.onSurfaceVariant,
      };
}
