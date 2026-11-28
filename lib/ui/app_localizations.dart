import 'package:flutter/widgets.dart';
import 'package:prism_ui/prism_ui.dart';

/// prism 组件的内置文案。
///
/// prism 只声明抽象类 `UiLocalizations`，由应用提供具体实现并注册到
/// `localizationsDelegates`。**不注册会让所有浮层静默失败**：
/// `PopupAnchor` 在构造路由时调用 `UiLocalizations.of(context).close`，
/// 断言失败后异常被手势回调吞掉，表现是"按钮点了没反应"——没有崩溃、
/// 没有日志，极难定位。实测如此。
///
/// 现在按 locale 返回中文或英文：早先这里的 `load` 忽略传入的 locale、
/// 永远给中文，于是设置里的语言开关存了值却看不出任何变化。
class AppUiLocalizations implements UiLocalizations {
  const AppUiLocalizations(this.isZh);

  final bool isZh;

  static const delegate = _AppUiLocalizationsDelegate();

  @override
  String get back => isZh ? '返回' : 'Back';
  @override
  String get cancel => isZh ? '取消' : 'Cancel';
  @override
  String get clearSearch => isZh ? '清除搜索' : 'Clear search';
  @override
  String get close => isZh ? '关闭' : 'Close';
  @override
  String get copy => isZh ? '复制' : 'Copy';
  @override
  String get cut => isZh ? '剪切' : 'Cut';
  @override
  String get dialog => isZh ? '对话框' : 'Dialog';
  @override
  String get hidePassword => isZh ? '隐藏密码' : 'Hide password';
  @override
  String get more => isZh ? '更多' : 'More';
  @override
  String get noSearchResults => isZh ? '没有结果' : 'No results';
  @override
  String get paste => isZh ? '粘贴' : 'Paste';
  @override
  String get reset => isZh ? '重置' : 'Reset';
  @override
  String get select => isZh ? '选择' : 'Select';
  @override
  String get search => isZh ? '搜索' : 'Search';
  @override
  String get selectAll => isZh ? '全选' : 'Select all';
  @override
  String get showLess => isZh ? '收起' : 'Show less';
  @override
  String get showMore => isZh ? '展开' : 'Show more';
  @override
  String get showPassword => isZh ? '显示密码' : 'Show password';
  @override
  String get sort => isZh ? '排序' : 'Sort';
  @override
  String get submit => isZh ? '确定' : 'OK';
}

class _AppUiLocalizationsDelegate
    extends LocalizationsDelegate<UiLocalizations> {
  const _AppUiLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) => true;

  @override
  Future<UiLocalizations> load(Locale locale) async =>
      AppUiLocalizations(locale.languageCode != 'en');

  @override
  bool shouldReload(_AppUiLocalizationsDelegate old) => false;
}
