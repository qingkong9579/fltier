import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

/// 页面壳：顶部渐隐浮动栏 + 内容 + 悬浮 dock。
///
/// 这是 FlClash 页面结构的收敛点，四个页面共用：
///
/// - **顶部渐隐**：`ScaffoldBar(isCompact: false)` 会走 `FloatingHeader`，
///   它用 8 级渐变把栏底色从顶部 90% 不透明淡到全透明，内容从栏下滚过时
///   自然消隐——不是一整块半透明顶栏。移动端 `isCompactBar()` 恒返回 true，
///   所以必须显式传 false 才能拿到这个效果。
/// - **按钮布局**：标题左对齐，动作按钮在右（`AppBar.actions`）。
/// - **内容让位**：正文用 `context.contentTopPadding` 起算，栏高度变化时跟随。
///
/// 底部 dock 由外部传入（`foot`），因为 dock 的选中项属于导航状态。
class PrismPage extends StatefulWidget {
  const PrismPage({
    super.key,
    required this.title,
    required this.body,
    this.actions = const [],
    this.foot,
  });

  final String title;
  final Widget body;
  final List<Widget> actions;
  final Widget? foot;

  @override
  State<PrismPage> createState() => _PrismPageState();
}

class _PrismPageState extends State<PrismPage> {
  /// 栏的重建信号。
  ///
  /// **必须放在 State 里**：`ScaffoldBar` 用 `ListenableBuilder` 订阅它，
  /// 如果在 `build()` 里每次 new 一个，订阅会每帧重建一次整个 AppBar，
  /// 而重建发生在手势序列中间，点击就会被吞掉——表现为"按钮完全没反应"。
  /// 这个 bug 在图标可见、代码无误的情况下极难定位。
  final _barListenable = ChangeNotifier();
  final _loading = ValueNotifier(false);

  @override
  void dispose() {
    _barListenable.dispose();
    _loading.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PrismScaffold(
      bar: ScaffoldBar(
        // 传 false 才有顶部渐隐；true 会退化成不透明实心栏。
        isCompact: false,
        listenable: _barListenable,
        loading: _loading,
        builder: (context) => AppBar(
          title: Text(widget.title),
          actions: [
            for (final a in widget.actions)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: a,
              ),
            const SizedBox(width: 4),
          ],
        ),
      ),
      body: widget.body,
      foot: widget.foot,
    );
  }
}
