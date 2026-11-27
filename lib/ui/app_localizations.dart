import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

/// prism 组件的内置文案的中文实现。
///
/// prism 只声明抽象类 `UiLocalizations`，由应用提供具体实现并注册到
/// `localizationsDelegates`。**不注册会让所有浮层静默失败**：
/// `PopupAnchor` 在构造路由时调用 `UiLocalizations.of(context).close`，
/// 断言失败后异常被手势回调吞掉，表现是"按钮点了没反应"——没有崩溃、
/// 没有日志，极难定位。实测如此。
class AppUiLocalizations implements UiLocalizations {
  const AppUiLocalizations();

  static const delegate = _AppUiLocalizationsDelegate();

  @override
  String get back => '返回';
  @override
  String get cancel => '取消';
  @override
  String get clearSearch => '清除搜索';
  @override
  String get close => '关闭';
  @override
  String get copy => '复制';
  @override
  String get cut => '剪切';
  @override
  String get dialog => '对话框';
  @override
  String get hidePassword => '隐藏密码';
  @override
  String get more => '更多';
  @override
  String get noSearchResults => '没有结果';
  @override
  String get paste => '粘贴';
  @override
  String get reset => '重置';
  @override
  String get select => '选择';
  @override
  String get search => '搜索';
  @override
  String get selectAll => '全选';
  @override
  String get showLess => '收起';
  @override
  String get showMore => '展开';
  @override
  String get showPassword => '显示密码';
  @override
  String get sort => '排序';
  @override
  String get submit => '确定';
}

class _AppUiLocalizationsDelegate
    extends LocalizationsDelegate<UiLocalizations> {
  const _AppUiLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<UiLocalizations> load(Locale locale) async =>
      const AppUiLocalizations();

  @override
  bool shouldReload(_AppUiLocalizationsDelegate old) => false;
}
