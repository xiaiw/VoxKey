import 'dart:convert';
import 'dart:io';

/// 当前正式发布版本。改版本时同步修改 pubspec.yaml 的 version。
const String kAppVersion = '1.0.0';

/// 更新检查所用的 GitHub 仓库，格式为 `owner/repo`。
///
/// 用户建仓后把这里改成自己的仓库即可，例如：
/// const String kUpdateRepo = 'yourname/voxkey';
/// 留空时「检查更新」会提示尚未配置仓库地址，不会报错、不会崩溃。
const String kUpdateRepo = 'xiaiw/VoxKey';

enum UpdateStatus {
  /// 未配置仓库地址
  noRepo,

  /// 已是最新版本
  upToDate,

  /// 有新版本
  hasUpdate,

  /// 网络/接口错误
  failed,
}

class UpdateInfo {
  const UpdateInfo({
    required this.status,
    this.latestVersion = '',
    this.releaseUrl = '',
    this.error = '',
  });

  final UpdateStatus status;
  final String latestVersion;
  final String releaseUrl;
  final String error;
}

class UpdateService {
  /// 查询 GitHub Releases 最新发布版
  static Future<UpdateInfo> checkLatest() async {
    final repo = kUpdateRepo.trim();
    if (repo.isEmpty) {
      return const UpdateInfo(status: UpdateStatus.noRepo);
    }

    final uri = Uri.parse('https://api.github.com/repos/$repo/releases/latest');
    HttpClient? client;
    try {
      client = HttpClient()
        ..connectionTimeout = const Duration(seconds: 10)
        ..userAgent = 'VoxKey/$kAppVersion';
      final request = await client.getUrl(uri);
      request.headers.set('Accept', 'application/vnd.github+json');
      request.headers.set('X-GitHub-Api-Version', '2022-11-28');
      final response = await request.close().timeout(
            const Duration(seconds: 15),
          );
      final body = await response.transform(utf8.decoder).join();
      if (response.statusCode != 200) {
        return UpdateInfo(
          status: UpdateStatus.failed,
          error: 'HTTP ${response.statusCode}',
        );
      }
      final map = jsonDecode(body);
      if (map is! Map) {
        return const UpdateInfo(
          status: UpdateStatus.failed,
          error: 'invalid response',
        );
      }
      final tag = (map['tag_name'] ?? '').toString();
      final url = (map['html_url'] ?? '').toString();
      final latest = _normalize(tag);
      if (latest.isEmpty) {
        return const UpdateInfo(
          status: UpdateStatus.failed,
          error: 'no tag',
        );
      }
      final hasNew = _compare(latest, kAppVersion) > 0;
      return UpdateInfo(
        status: hasNew ? UpdateStatus.hasUpdate : UpdateStatus.upToDate,
        latestVersion: latest,
        releaseUrl: url,
      );
    } catch (e) {
      return UpdateInfo(status: UpdateStatus.failed, error: '$e');
    } finally {
      client?.close(force: true);
    }
  }

  static String _normalize(String tag) {
    var s = tag.trim();
    while (s.startsWith('v') || s.startsWith('V')) {
      s = s.substring(1);
    }
    return s.trim();
  }

  /// 返回 > 0 表示 a 比 b 新
  static int _compare(String a, String b) {
    final x = a.split(RegExp(r'[.\-+]'));
    final y = b.split(RegExp(r'[.\-+]'));
    final len = x.length > y.length ? x.length : y.length;
    for (var i = 0; i < len; i++) {
      final xi = i < x.length ? (int.tryParse(x[i]) ?? 0) : 0;
      final yi = i < y.length ? (int.tryParse(y[i]) ?? 0) : 0;
      if (xi != yi) {
        return xi > yi ? 1 : -1;
      }
    }
    return 0;
  }
}
