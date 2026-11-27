/// 版本号与更新检查。
///
/// 参照 FlClash 的 `ReleaseVersion` 与 `request.checkForUpdate`：
/// 从 GitHub releases 读最新 tag，与本机版本比较，只在新版本更高时才提示。
///
/// 为什么不引第三方 http 库：只发一个 GET、读一段 JSON，`dart:io` 的
/// HttpClient 足够，少一个依赖就少一份体积和攻击面。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// GitHub 仓库（用于查询更新与打开链接）。
const kRepoOwner = 'qingkong9579';
const kRepoName = 'fltier';
const kReleasesUrl = 'https://api.github.com/repos/$kRepoOwner/$kRepoName/releases/latest';
const kRepoUrl = 'https://github.com/$kRepoOwner/$kRepoName';

/// 语义化版本，支持 `v1.2.3`、`1.2.3-beta.1`、`1.2.3+42`。
final class ReleaseVersion implements Comparable<ReleaseVersion> {
  const ReleaseVersion(
    this.major,
    this.minor,
    this.patch, {
    this.prerelease = const [],
    this.build = 0,
  });

  final int major;
  final int minor;
  final int patch;
  final List<String> prerelease;
  final int build;

  static final _pattern = RegExp(
    r'^v?(\d+)\.(\d+)\.(\d+)(?:-([0-9A-Za-z-]+(?:\.[0-9A-Za-z-]+)*))?(?:\+(\d+))?$',
  );

  static ReleaseVersion? tryParse(String tag) {
    final m = _pattern.firstMatch(tag.trim());
    if (m == null) return null;
    return ReleaseVersion(
      int.parse(m[1]!),
      int.parse(m[2]!),
      int.parse(m[3]!),
      prerelease: m[4]?.split('.') ?? const [],
      build: m[5] == null ? 0 : int.parse(m[5]!),
    );
  }

  bool get isPrerelease => prerelease.isNotEmpty;

  @override
  int compareTo(ReleaseVersion other) {
    if (major != other.major) return major - other.major;
    if (minor != other.minor) return minor - other.minor;
    if (patch != other.patch) return patch - other.patch;
    // 正式版高于同号预发布版
    if (prerelease.isEmpty && other.prerelease.isNotEmpty) return 1;
    if (prerelease.isNotEmpty && other.prerelease.isEmpty) return -1;
    if (build != other.build) return build - other.build;
    return 0;
  }

  bool operator >(ReleaseVersion other) => compareTo(other) > 0;

  @override
  String toString() => '$major.$minor.$patch'
      '${prerelease.isEmpty ? '' : '-${prerelease.join('.')}'}'
      '${build == 0 ? '' : '+$build'}';
}

/// 一次查到的发布信息。
class ReleaseInfo {
  const ReleaseInfo({
    required this.tag,
    required this.name,
    required this.notes,
    required this.htmlUrl,
    required this.assets,
    this.publishedAt,
  });

  final String tag;
  final String name;
  final String notes;
  final String htmlUrl;
  final List<ReleaseAsset> assets;
  final DateTime? publishedAt;

  /// 优先选 arm64 包；只有一个附件时就用它。
  ReleaseAsset? get apk {
    if (assets.isEmpty) return null;
    for (final a in assets) {
      if (a.name.contains('arm64')) return a;
    }
    return assets.first;
  }

  factory ReleaseInfo.fromJson(Map<String, dynamic> j) {
    final rawAssets = (j['assets'] as List?) ?? const [];
    return ReleaseInfo(
      tag: j['tag_name'] as String? ?? '',
      name: j['name'] as String? ?? '',
      notes: j['body'] as String? ?? '',
      htmlUrl: j['html_url'] as String? ?? kRepoUrl,
      publishedAt: DateTime.tryParse(j['published_at'] as String? ?? ''),
      assets: [
        for (final a in rawAssets)
          if (a is Map)
            ReleaseAsset(
              name: a['name'] as String? ?? '',
              size: (a['size'] as num?)?.toInt() ?? 0,
              downloadUrl: a['browser_download_url'] as String? ?? '',
            ),
      ],
    );
  }
}

class ReleaseAsset {
  const ReleaseAsset({
    required this.name,
    required this.size,
    required this.downloadUrl,
  });

  final String name;
  final int size;
  final String downloadUrl;

  String get sizeLabel {
    if (size < 1024) return '$size B';
    final kb = size / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    return '${(kb / 1024).toStringAsFixed(1)} MB';
  }
}

/// 检查结果。
sealed class UpdateResult {
  const UpdateResult();
}

/// 有新版本。
class UpdateAvailable extends UpdateResult {
  const UpdateAvailable({required this.release, required this.current});
  final ReleaseInfo release;
  final ReleaseVersion current;
}

/// 已是最新。
class UpToDate extends UpdateResult {
  const UpToDate(this.current);
  final ReleaseVersion current;
}

/// 检查失败。区分原因，界面才能给出有用的提示。
class UpdateFailed extends UpdateResult {
  const UpdateFailed(this.reason);
  final String reason;
}

/// 查询 GitHub 最新发布并与当前版本比较。
///
/// 失败不抛异常：网络问题、限流、解析失败都折成 [UpdateFailed]，
/// 让界面去说明，而不是让一个后台检查把应用搞崩。
Future<UpdateResult> checkForUpdate(String currentVersion) async {
  final current = ReleaseVersion.tryParse(currentVersion);
  if (current == null) {
    return UpdateFailed('无法解析当前版本号：$currentVersion');
  }

  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..userAgent = 'FlTier/$currentVersion';

  try {
    final req = await client.getUrl(Uri.parse(kReleasesUrl));
    // GitHub 对未认证请求按 IP 限流，带 Accept 拿到稳定的 v3 JSON
    req.headers.set('Accept', 'application/vnd.github+json');
    final res = await req.close().timeout(const Duration(seconds: 15));

    if (res.statusCode == 404) {
      return const UpdateFailed('仓库还没有发布任何版本');
    }
    if (res.statusCode == 403 || res.statusCode == 429) {
      return const UpdateFailed('请求过于频繁，请稍后再试');
    }
    if (res.statusCode != 200) {
      return UpdateFailed('服务器返回 ${res.statusCode}');
    }

    final body = await res.transform(utf8.decoder).join();
    final json = jsonDecode(body);
    if (json is! Map<String, dynamic>) {
      return const UpdateFailed('返回内容格式异常');
    }

    final release = ReleaseInfo.fromJson(json);
    final remote = ReleaseVersion.tryParse(release.tag);
    if (remote == null) {
      return UpdateFailed('无法解析远端版本号：${release.tag}');
    }

    return remote > current
        ? UpdateAvailable(release: release, current: current)
        : UpToDate(current);
  } on TimeoutException {
    return const UpdateFailed('请求超时，请检查网络');
  } on SocketException {
    return const UpdateFailed('无法连接网络');
  } catch (e) {
    return UpdateFailed('检查失败：$e');
  } finally {
    client.close(force: true);
  }
}
