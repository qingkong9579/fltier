import 'dart:ui' show FontFeature;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:prism_ui/icons/icons.dart';
import 'package:prism_ui/prism_ui.dart';

import 'package:package_info_plus/package_info_plus.dart';

import '../../core/update_installer.dart';
import '../../core/update_service.dart';
import '../icons/app_glyphs.dart';

/// 关于页。
///
/// 结构照 FlClash 的 `views/about.dart`：顶部一块品牌区（图标 + 名称 +
/// 版本 + 检查更新按钮），下面按「信息 / 链接 / 致谢」分组。
///
/// 更新机制也照它：点按钮查询 GitHub releases，只有远端版本更高才提示；
/// 结果显示在页面内联区域，而不是弹一个只能点确定的消息框——用户需要
/// 看清版本号和更新内容再决定。
class AboutPage extends StatefulWidget {
  const AboutPage({super.key});

  @override
  State<AboutPage> createState() => _AboutPageState();
}

class _AboutPageState extends State<AboutPage> {
  final _barListenable = ChangeNotifier();
  final _loading = ValueNotifier(false);

  var _checking = false;
  UpdateResult? _result;

  /// 从 AndroidManifest 读到的版本号。
  ///
  /// 之前硬编码 '1.0.0'：改 pubspec 忘了同步这里，更新检测就会
  /// 永远认为已是最新。现在单一来源。
  var _version = '';
  String get version => _version.isEmpty ? '—' : _version;

  /// 下载/安装状态
  final _installer = UpdateInstaller();
  var _downloading = false;
  DownloadProgress? _progress;
  String? _installMsg;

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() => _version = info.version);
  }

  @override
  void dispose() {
    _barListenable.dispose();
    _loading.dispose();
    super.dispose();
  }

  Future<void> _download(ReleaseAsset asset) async {
    if (_downloading) return;
    setState(() {
      _downloading = true;
      _progress = null;
      _installMsg = null;
    });

    final outcome = await _installer.downloadAndInstall(
      asset,
      onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      },
    );

    if (!mounted) return;
    setState(() {
      _downloading = false;
      _installMsg = switch (outcome) {
        InstallStarted() => '已交给系统安装器，请按提示完成安装',
        InstallDenied(:final reason) => reason,
        InstallError(:final reason) => reason,
      };
    });
  }

  Future<void> _checkUpdate() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _result = null;
    });
    final result = await checkForUpdate(_version);
    if (!mounted) return;
    setState(() {
      _checking = false;
      _result = result;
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
        builder: (context) => const AppBar(
          title: Text('关于'),
          centerTitle: true,
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          context.contentTopPadding,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          _Hero(
            version: version,
            checking: _checking,
            onCheck: _checkUpdate,
          ),
          if (_result != null) ...[
            const SizedBox(height: 12),
            _UpdateBanner(
              result: _result!,
              current: version,
              downloading: _downloading,
              progress: _progress,
              installMessage: _installMsg,
              onDownload: _download,
            ),
          ],
          const SizedBox(height: 20),

          _SectionLabel('信息'),
          _Group(
            children: [
              _InfoRow(label: '应用版本', value: version),
              _Divider(),
              _InfoRow(label: 'EasyTier 核心', value: '2.7.1'),
              _Divider(),
              _InfoRow(label: '界面框架', value: 'Flutter + prism_ui'),
              _Divider(),
              _InfoRow(label: '开源许可', value: 'GPL-3.0'),
            ],
          ),

          const SizedBox(height: 20),
          _SectionLabel('链接'),
          _Group(
            children: [
              _LinkRow(
                glyph: AppGlyphs.code,
                title: '源代码',
                subtitle: kRepoUrl,
                url: kRepoUrl,
              ),
              _Divider(),
              _LinkRow(
                glyph: AppGlyphs.cloudDownload,
                title: '所有发布版本',
                subtitle: '$kRepoUrl/releases',
                url: '$kRepoUrl/releases',
              ),
              _Divider(),
              _LinkRow(
                glyph: AppGlyphs.info,
                title: '问题反馈',
                subtitle: '$kRepoUrl/issues',
                url: '$kRepoUrl/issues',
              ),
            ],
          ),

          const SizedBox(height: 20),
          _SectionLabel('致谢'),
          _Group(
            children: [
              _CreditRow(
                name: 'EasyTier',
                role: '组网内核',
                url: 'https://github.com/EasyTier/EasyTier',
              ),
              _Divider(),
              _CreditRow(
                name: 'FlClash',
                role: '界面参照',
                url: 'https://github.com/chen08209/FlClash',
              ),
              _Divider(),
              _CreditRow(
                name: 'prism_ui',
                role: '设计系统',
                url: 'https://github.com/chen08209/prism_ui',
              ),
            ],
          ),

          const SizedBox(height: 24),
          Center(
            child: Text(
              '本程序以 GPL-3.0 分发，不提供任何担保',
              style: AppTextStyle.caption2.of(context).copyWith(
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.7),
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 顶部品牌区：图标 + 名称 + 版本 + 检查更新按钮。
class _Hero extends StatelessWidget {
  const _Hero({
    required this.version,
    required this.checking,
    required this.onCheck,
  });

  final String version;
  final bool checking;
  final VoidCallback onCheck;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      child: Column(
        children: [
          // 直接显示应用图标本身。
          //
          // 之前这里手绘了一个「渐变方块 + 节点符号」的替身，换图标后
          // 它不会跟着变，看起来像两张不同的品牌。现在读同一份资源，
          // 启动器与关于页永远一致。
          ClipRRect(
            borderRadius: BorderRadius.circular(AppCorner.lg),
            child: Image.asset(
              'assets/images/app_icon.png',
              width: 88,
              height: 88,
              fit: BoxFit.cover,
            ),
          ),
          const SizedBox(height: 14),
          Text('FlTier', style: AppTextStyle.title1.of(context)),
          const SizedBox(height: 4),
          Text(
            'EasyTier 的 Flutter 客户端',
            style: AppTextStyle.footnote.of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 2),
          Text(
            'v$version',
            style: AppTextStyle.caption1.of(context).copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
          ),
          const SizedBox(height: 16),
          TonalButton(
            size: TonalButtonSize.compact,
            glyph: AppGlyphs.refresh,
            label: checking ? '检查中…' : '检查更新',
            onPressed: checking ? null : onCheck,
          ),
        ],
      ),
    );
  }
}

/// 检查结果条。三种结果各自的颜色和文案都不同。
class _UpdateBanner extends StatelessWidget {
  const _UpdateBanner({
    required this.result,
    required this.current,
    required this.downloading,
    required this.progress,
    required this.installMessage,
    required this.onDownload,
  });

  final UpdateResult result;
  final String current;
  final bool downloading;
  final DownloadProgress? progress;
  final String? installMessage;
  final void Function(ReleaseAsset asset) onDownload;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    // 文案与配色在这里集中决定，避免三种分支各写一套样式
    final (Color color, Glyph glyph, String title, String detail) =
        switch (result) {
      UpdateAvailable(release: final r) => (
          scheme.primary,
          AppGlyphs.cloudDownload,
          '有新版本 ${r.tag}',
          r.apk == null
              ? '前往发布页查看'
              : '${r.apk!.name} · ${r.apk!.sizeLabel}',
        ),
      UpToDate(:final current) => (
          scheme.tertiary,
          AppGlyphs.checkCircle,
          '已是最新版本',
          '当前 v$current',
        ),
      UpdateFailed(reason: final why) => (
          scheme.error,
          AppGlyphs.warning,
          '检查失败',
          why,
        ),
    };

    final release = switch (result) {
      UpdateAvailable(release: final r) => r,
      _ => null,
    };

    return Card(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GlyphIcon(glyph, size: 20, color: color),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: AppTextStyle.body.of(context)
                      .copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 30),
            child: Text(
              detail,
              style: AppTextStyle.footnote.of(context)
                  .copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          if (release != null) ...[
            const SizedBox(height: 12),
            // 进度条只在下载中出现，避免占位
            if (downloading) ...[
              _DownloadBar(progress: progress),
              const SizedBox(height: 10),
            ],
            if (installMessage != null) ...[
              Text(
                installMessage!,
                style: AppTextStyle.caption1.of(context)
                    .copyWith(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 8),
            ],
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TonalButton(
                    size: TonalButtonSize.compact,
                    glyph: AppGlyphs.openExternal,
                    label: '发布页',
                    onPressed: () => _copyLink(context, release.htmlUrl),
                  ),
                  const SizedBox(width: 8),
                  TonalButton(
                    size: TonalButtonSize.compact,
                    glyph: AppGlyphs.cloudDownload,
                    label: downloading ? '下载中…' : '下载并安装',
                    onPressed: (downloading || release.apk == null)
                        ? null
                        : () => onDownload(release.apk!),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// 没有 url_launcher 依赖，复制链接后提示。
  /// 主路径已经是应用内下载，这条只作兜底。
  void _copyLink(BuildContext context, String url) {
    Clipboard.setData(ClipboardData(text: url));
    _toast(context, '链接已复制，可粘贴到浏览器打开');
  }
}

/// 下载进度条。
///
/// 总长未知时（服务端没给 Content-Length）退化为不确定进度，
/// 而不是显示一个永远停在 0% 的空条。
class _DownloadBar extends StatelessWidget {
  const _DownloadBar({required this.progress});

  final DownloadProgress? progress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final p = progress;
    final fraction = p?.fraction;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // prism 自带进度条；value 为 null 时它自己走不确定态，
        // 不必再分两个分支
        LinearProgressIndicator(
          value: fraction,
          backgroundColor: scheme.primary.withValues(alpha: 0.16),
          minHeight: 4,
        ),
        const SizedBox(height: 6),
        Text(
          p == null
              ? '正在连接…'
              : '${p.receivedLabel} / ${p.totalLabel}',
          style: AppTextStyle.caption2.of(context)
              .copyWith(color: scheme.onSurfaceVariant),
        ),
      ],
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
      child: Text(
        text,
        style: AppTextStyle.subheadline.of(context).copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Card(padding: EdgeInsets.zero, child: Column(children: children));
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) => Container(
        height: 0.5,
        margin: const EdgeInsetsDirectional.only(start: 16),
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.08),
      );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Row(
        children: [
          Text(label, style: AppTextStyle.body.of(context)),
          const Spacer(),
          Text(
            value,
            style: AppTextStyle.body.of(context)
                .copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _LinkRow extends StatelessWidget {
  const _LinkRow({
    required this.glyph,
    required this.title,
    required this.subtitle,
    required this.url,
  });

  final Glyph glyph;
  final String title;
  final String subtitle;
  final String url;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        Clipboard.setData(ClipboardData(text: url));
        _toast(context, '链接已复制');
      },
      child: ListRow(
        leading: GlyphIcon(glyph, size: 20, color: scheme.onSurfaceVariant),
        title: Text(title),
        subtitle: Text(
          subtitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTextStyle.footnote.of(context)
              .copyWith(color: scheme.onSurfaceVariant),
        ),
        trailing: GlyphIcon(
          AppGlyphs.openExternal,
          size: 18,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _CreditRow extends StatelessWidget {
  const _CreditRow({
    required this.name,
    required this.role,
    required this.url,
  });

  final String name;
  final String role;
  final String url;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListRow(
      title: Text(name),
      subtitle: Text(
        role,
        style: AppTextStyle.footnote.of(context)
            .copyWith(color: scheme.onSurfaceVariant),
      ),
      trailing: TonalButton(
        size: TonalButtonSize.compact,
        label: '复制链接',
        onPressed: () {
          Clipboard.setData(ClipboardData(text: url));
          _toast(context, '已复制 $name 的地址');
        },
      ),
    );
  }
}

/// 轻提示。
///
/// prism 没有公开的 banner 入口，而这类"已复制"反馈又必须有，
/// 否则用户点了没有任何反应。用 Overlay 放一块 2 秒后自动消失的浮层。
void _toast(BuildContext context, String message) {
  final overlay = Overlay.maybeOf(context);
  if (overlay == null) return;
  final scheme = Theme.of(context).colorScheme;

  late OverlayEntry entry;
  entry = OverlayEntry(
    builder: (ctx) => Positioned(
      bottom: 100 + MediaQuery.paddingOf(ctx).bottom,
      left: 40,
      right: 40,
      child: IgnorePointer(
        child: Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.inverseSurface,
              borderRadius: BorderRadius.circular(AppCorner.full),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: AppTextStyle.footnote.of(ctx)
                    .copyWith(color: scheme.onInverseSurface),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  overlay.insert(entry);
  Future.delayed(const Duration(seconds: 2), entry.remove);
}
