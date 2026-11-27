/// 更新包的下载与安装。
///
/// 下载走 `dart:io` 的 HttpClient，保存到应用缓存目录，再交给原生层安装。
///
/// 注意缓存目录而非外部存储：从 Android 10 起写公共目录需要
/// MANAGE_EXTERNAL_STORAGE 这类重权限，而缓存目录配合 FileProvider
/// 就足够让系统安装器读到文件，不需要任何存储权限。
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'update_service.dart';

/// 原生安装通道。
const _channel = MethodChannel('top.sfunction.tier/update');

/// 下载进度。
class DownloadProgress {
  const DownloadProgress({
    required this.received,
    required this.total,
    this.done = false,
  });

  final int received;

  /// 服务端未给 Content-Length 时为 0。
  final int total;
  final bool done;

  /// 0..1；总长未知时返回 null，界面用不确定进度条。
  double? get fraction =>
      total > 0 ? (received / total).clamp(0.0, 1.0) : null;

  String get receivedLabel => _fmt(received);
  String get totalLabel => total > 0 ? _fmt(total) : '未知';

  static String _fmt(int bytes) {
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    return '${(kb / 1024).toStringAsFixed(1)} MB';
  }
}

sealed class InstallOutcome {
  const InstallOutcome();
}

class InstallStarted extends InstallOutcome {
  const InstallStarted();
}

/// 用户拒绝了「安装未知应用」权限，或系统没接受这次安装。
class InstallDenied extends InstallOutcome {
  const InstallDenied(this.reason);
  final String reason;
}

class InstallError extends InstallOutcome {
  const InstallError(this.reason);
  final String reason;
}

/// 下载 → 安装的完整流程。
class UpdateInstaller {
  /// 取消标记：用户在下载中放弃时置 true。
  var _cancelled = false;

  void cancel() => _cancelled = true;

  /// 下载 [asset] 并交给系统安装器。
  ///
  /// [onProgress] 会在每个数据块到达时调用，用于更新进度。
  Future<InstallOutcome> downloadAndInstall(
    ReleaseAsset asset, {
    void Function(DownloadProgress)? onProgress,
    void Function(String filePath)? onSaved,
  }) async {
    _cancelled = false;

    final dir = await getTemporaryDirectory();
    final updates = Directory('${dir.path}/updates');
    if (!await updates.exists()) {
      await updates.create(recursive: true);
    }

    // 文件名沿用远端名字，安装器与用户都能看出是什么包
    final file = File('${updates.path}/${asset.name}');
    if (await file.exists()) {
      await file.delete();
    }

    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 15);

    try {
      final req = await client.getUrl(Uri.parse(asset.downloadUrl));
      final res = await req.close().timeout(const Duration(seconds: 30));

      if (res.statusCode != 200) {
        return InstallError('下载失败：服务器返回 ${res.statusCode}');
      }

      final total = res.contentLength;
      var received = 0;
      final sink = file.openWrite();

      await for (final chunk in res) {
        if (_cancelled) {
          await sink.close();
          if (await file.exists()) await file.delete();
          return const InstallError('已取消');
        }
        sink.add(chunk);
        received += chunk.length;
        onProgress?.call(DownloadProgress(received: received, total: total));
      }
      await sink.close();

      onProgress?.call(
        DownloadProgress(received: received, total: received, done: true),
      );
      onSaved?.call(file.path);

      return await _install(file.path);
    } on TimeoutException {
      return const InstallError('下载超时，请检查网络');
    } on SocketException {
      return const InstallError('无法连接网络');
    } catch (e) {
      return InstallError('下载失败：$e');
    } finally {
      client.close(force: true);
    }
  }

  Future<InstallOutcome> _install(String path) async {
    try {
      final ok = await _channel.invokeMethod<bool>('install', {'path': path});
      return (ok ?? false)
          ? const InstallStarted()
          : const InstallDenied('未能启动安装，请检查是否允许安装未知应用');
    } on PlatformException catch (e) {
      return InstallError(e.message ?? '安装失败');
    } on MissingPluginException {
      return const InstallError('当前平台不支持应用内安装');
    }
  }
}
