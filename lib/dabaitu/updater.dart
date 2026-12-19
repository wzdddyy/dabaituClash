import 'dart:async';
import 'dart:convert';
import 'dart:ffi' show Abi;
import 'dart:io';

import 'package:crypto/crypto.dart' as crypto;
import 'package:dabaitu_clash/dabaitu/api.dart';
import 'package:dabaitu_clash/dabaitu/version.dart';
import 'package:dabaitu_clash/plugins/app.dart';
import 'package:dabaitu_clash/providers/providers.dart';
import 'package:dabaitu_clash/state.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

const daBaiTuUpdateRepo = 'wzdddyy/dabaituClash';
const daBaiTuUpdateManifest = 'DaBaiTu-update.json';

/// GitHub 加速前缀（按顺序尝试），最后回退直连 GitHub。
const daBaiTuUpdateMirrors = <String>[
  'https://gh-proxy.com/',
];

const _checkInterval = Duration(hours: 2);

enum UpdateStatus {
  idle,
  checking,
  available,
  downloading,
  ready,
  installing,
  error,
}

class AppUpdateInfo {
  const AppUpdateInfo({
    required this.version,
    required this.tag,
    required this.buildTime,
    required this.fileName,
    required this.sha256,
    required this.size,
  });

  final String version;
  final String tag;
  final String buildTime;
  final String fileName;
  final String sha256;
  final int size;

  String get displayVersion {
    if (tag.trim().isNotEmpty) return tag.trim();
    final base = version.split('+').first;
    return base.isEmpty ? version : 'v$base';
  }
}

class DaBaiTuUpdater extends ChangeNotifier {
  DaBaiTuUpdater._();

  static final DaBaiTuUpdater instance = DaBaiTuUpdater._();

  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(minutes: 30),
      sendTimeout: const Duration(seconds: 15),
    ),
  );

  Timer? _timer;
  bool _started = false;
  bool _checking = false;
  bool _installing = false;
  CancelToken? _cancelToken;

  UpdateStatus status = UpdateStatus.idle;
  AppUpdateInfo? latest;
  File? downloadedFile;
  String? message;
  int received = 0;
  int total = 0;
  double progress = 0;
  int promptNonce = 0;
  String _activeRepo = daBaiTuUpdateRepo;

  bool get downloading => status == UpdateStatus.downloading;
  bool get installing => status == UpdateStatus.installing;
  bool get ready => status == UpdateStatus.ready;

  String get currentVersionText {
    try {
      return daBaiTuVersionLabel();
    } catch (_) {
      return '';
    }
  }

  String get progressText {
    if (total > 0) {
      return '${(progress * 100).clamp(0, 100).toStringAsFixed(0)}% · '
          '${_formatBytes(received)} / ${_formatBytes(total)}';
    }
    if (received > 0) return _formatBytes(received);
    return '正在下载...';
  }

  void start() {
    if (_started) return;
    _started = true;
    Future<void>.delayed(const Duration(seconds: 5), _autoCheck);
    _timer = Timer.periodic(_checkInterval, (_) => _autoCheck());
  }

  void showPrompt() {
    promptNonce++;
    notifyListeners();
  }

  Future<void> manualCheck() async {
    if (_checking) return;
    if (downloading ||
        installing ||
        ready ||
        (latest != null && status == UpdateStatus.available)) {
      showPrompt();
      return;
    }
    await check(manual: true);
    showPrompt();
  }

  Future<void> _autoCheck() async {
    if (_checking ||
        downloading ||
        installing ||
        ready ||
        status == UpdateStatus.available) {
      return;
    }
    final found = await check(manual: false);
    if (found) showPrompt();
  }

  Future<bool> check({bool manual = false}) async {
    if (_checking) return false;
    _checking = true;
    if (manual) {
      status = UpdateStatus.checking;
      message = null;
      notifyListeners();
    }
    try {
      final platformKey = _platformKey();
      if (platformKey == null) {
        if (manual) {
          status = UpdateStatus.error;
          message = Platform.isIOS
              ? 'iOS 版本请通过 App Store 更新'
              : '当前平台暂不支持自动更新';
          notifyListeners();
        }
        return false;
      }
      _activeRepo = await _fetchUpdateRepo();
      final manifest = await _fetchManifest();
      if (manifest == null) {
        if (manual) {
          status = UpdateStatus.error;
          message = '检查更新失败，请检查网络后重试';
          notifyListeners();
        }
        return false;
      }
      final remoteVersion = '${manifest['version'] ?? ''}';
      final assets = manifest['assets'];
      final rawAsset = assets is Map ? assets[platformKey] : null;
      if (remoteVersion.isEmpty || rawAsset is! Map) {
        if (manual) {
          status = UpdateStatus.error;
          message = '当前平台暂无可用更新包';
          notifyListeners();
        }
        return false;
      }
      final fileName = '${rawAsset['file'] ?? ''}'.trim();
      if (fileName.isEmpty) {
        if (manual) {
          status = UpdateStatus.error;
          message = '更新包信息不完整';
          notifyListeners();
        }
        return false;
      }
      if (!_isNewerVersion(remoteVersion)) {
        if (manual) {
          status = UpdateStatus.idle;
          message = '当前已是最新版本';
          notifyListeners();
        }
        return false;
      }
      latest = AppUpdateInfo(
        version: remoteVersion,
        tag: '${manifest['tag'] ?? ''}'.trim(),
        buildTime: '${manifest['build_time'] ?? ''}'.trim(),
        fileName: fileName,
        sha256: '${rawAsset['sha256'] ?? ''}'.trim().toLowerCase(),
        size: (rawAsset['size'] as num?)?.toInt() ?? 0,
      );
      status = UpdateStatus.available;
      message = null;
      progress = 0;
      received = 0;
      total = latest!.size;
      downloadedFile = null;
      notifyListeners();
      unawaited(download());
      return true;
    } catch (_) {
      if (manual) {
        status = UpdateStatus.error;
        message = '检查更新失败，请检查网络后重试';
        notifyListeners();
      }
      return false;
    } finally {
      _checking = false;
    }
  }

  bool _isNewerVersion(String remoteVersion) {
    final localVersion = globalState.packageInfo.version.trim();
    final localBuild = globalState.packageInfo.buildNumber.trim();
    final remoteBase = remoteVersion.split('+').first.trim();
    final localBase = localVersion.split('+').first.trim();
    final cmp = _compareVersion(remoteBase, localBase);
    if (cmp != 0) return cmp > 0;
    final remoteBuild = remoteVersion.contains('+')
        ? remoteVersion.split('+').last.trim()
        : '';
    if (remoteBuild.isEmpty) return false;
    final remoteNum = int.tryParse(remoteBuild);
    final localNum = int.tryParse(localBuild);
    if (remoteNum != null && localNum != null) return remoteNum > localNum;
    return remoteBuild.compareTo(localBuild) > 0;
  }

  int _compareVersion(String a, String b) {
    List<int> parse(String value) {
      final core = value.split('-').first;
      final parts = core.split('.');
      return [
        for (var i = 0; i < 3; i++)
          i < parts.length ? (int.tryParse(parts[i]) ?? 0) : 0,
      ];
    }

    final av = parse(a);
    final bv = parse(b);
    for (var i = 0; i < 3; i++) {
      if (av[i] != bv[i]) return av[i] > bv[i] ? 1 : -1;
    }
    return 0;
  }

  String? _platformKey() {
    final abi = Abi.current();
    if (Platform.isAndroid) {
      if (abi == Abi.androidArm64) return 'android-arm64';
      if (abi == Abi.androidArm) return 'android-armv7';
      if (abi == Abi.androidX64) return 'android-amd64';
    } else if (Platform.isWindows) {
      if (abi == Abi.windowsX64) return 'windows-amd64';
      if (abi == Abi.windowsArm64) return 'windows-arm64';
    } else if (Platform.isMacOS) {
      if (abi == Abi.macosArm64) return 'macos-arm64';
      if (abi == Abi.macosX64) return 'macos-amd64';
    } else if (Platform.isLinux) {
      if (abi == Abi.linuxX64) return 'linux-amd64';
      if (abi == Abi.linuxArm64) return 'linux-arm64';
    }
    return null;
  }

  String? _parseRepoSlug(dynamic raw) {
    final text = '${raw ?? ''}'.trim();
    final match = RegExp(
      r'^https?://github\.com/([A-Za-z0-9_.-]+)/([A-Za-z0-9_.-]+?)(?:\.git)?/?$',
    ).firstMatch(text);
    if (match == null) return null;
    return '${match.group(1)}/${match.group(2)}';
  }

  /// 从后端获取当前配置的更新仓库地址，失败时回退默认仓库。
  Future<String> _fetchUpdateRepo() async {
    try {
      final response = await _dio.get<String>(
        '$dabaituApiBase/api/v1/app/update-config',
        options: Options(
          responseType: ResponseType.plain,
          followRedirects: true,
          headers: {'Accept': 'application/json', 'Cache-Control': 'no-cache'},
        ),
      );
      final data = response.data;
      if (data != null && data.trim().isNotEmpty) {
        final decoded = jsonDecode(data);
        if (decoded is Map) {
          final slug = _parseRepoSlug(decoded['repo_url']);
          if (slug != null) return slug;
        }
      }
    } catch (_) {
      // 后端不可用或接口不存在时使用默认仓库
    }
    return daBaiTuUpdateRepo;
  }

  List<String> _candidateUrls(String fileName) {
    final direct =
        'https://github.com/$_activeRepo/releases/latest/download/$fileName';
    return [
      for (final mirror in daBaiTuUpdateMirrors) '$mirror$direct',
      direct,
    ];
  }

  Future<Map<String, dynamic>?> _fetchManifest() async {
    for (final url in _candidateUrls(daBaiTuUpdateManifest)) {
      try {
        final response = await _dio.get<String>(
          url,
          options: Options(
            responseType: ResponseType.plain,
            followRedirects: true,
            headers: {'Cache-Control': 'no-cache'},
          ),
        );
        final data = response.data;
        if (data == null || data.trim().isEmpty) continue;
        final decoded = jsonDecode(data);
        if (decoded is Map) return decoded.cast<String, dynamic>();
      } catch (_) {
        // 尝试下一个加速地址或直连
      }
    }
    return null;
  }

  Future<void> download() async {
    final existing = downloadedFile;
    if (existing != null && await existing.exists()) {
      status = UpdateStatus.ready;
      notifyListeners();
      return;
    }
    final info = latest;
    if (info == null) return;
    if (status == UpdateStatus.downloading) return;
    status = UpdateStatus.downloading;
    message = null;
    progress = 0;
    received = 0;
    total = info.size;
    notifyListeners();
    _cancelToken?.cancel();
    final cancelToken = CancelToken();
    _cancelToken = cancelToken;
    final baseDir = Platform.isAndroid
        ? await getTemporaryDirectory()
        : await getApplicationSupportDirectory();
    final dir = Directory(p.join(baseDir.path, 'dabaitu_updates'));
    if (!await dir.exists()) await dir.create(recursive: true);
    final target = File(p.join(dir.path, info.fileName));
    final part = File('${target.path}.part');
    Object? lastError;
    final throttle = Stopwatch()..start();
    for (final url in _candidateUrls(info.fileName)) {
      try {
        if (await part.exists()) await part.delete();
        await _dio.download(
          url,
          part.path,
          cancelToken: cancelToken,
          deleteOnError: true,
          onReceiveProgress: (recv, sum) {
            received = recv < 0 ? 0 : recv;
            total = sum > 0 ? sum : info.size;
            progress = total > 0 ? (received / total).clamp(0, 1) : 0;
            if (throttle.elapsedMilliseconds >= 120) {
              throttle.reset();
              notifyListeners();
            }
          },
          options: Options(followRedirects: true),
        );
        if (info.sha256.isNotEmpty) {
          final digest = await crypto.sha256.bind(part.openRead()).first;
          if (digest.toString().toLowerCase() != info.sha256) {
            await part.delete();
            lastError = StateError('校验失败');
            continue;
          }
        }
        if (await target.exists()) await target.delete();
        await part.rename(target.path);
        downloadedFile = target;
        received = total;
        progress = 1;
        status = UpdateStatus.ready;
        message = null;
        notifyListeners();
        return;
      } catch (error) {
        lastError = error;
        if (cancelToken.isCancelled) break;
      }
    }
    status = UpdateStatus.error;
    message = '更新下载失败，请稍后重试';
    notifyListeners();
    debugPrint('update download failed: $lastError');
  }

  Future<void> install() async {
    if (_installing) return;
    final file = downloadedFile;
    if (file == null || !await file.exists()) {
      status = UpdateStatus.error;
      message = '未找到更新文件，请重新下载';
      notifyListeners();
      return;
    }
    _installing = true;
    status = UpdateStatus.installing;
    message = null;
    notifyListeners();
    try {
      if (Platform.isAndroid) {
        final result = await app?.installPackage(file.path);
        // 3 = aborted（用户取消安装），0 = 成功（通常会直接结束进程）
        if (result != null && result != 0 && result != 3) {
          status = UpdateStatus.error;
          message = '无法安装更新，可以前往发布页手动下载。';
        } else {
          status = UpdateStatus.ready;
        }
      } else if (Platform.isWindows) {
        await Process.start(
          file.path,
          ['/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART', '/updatefrom=$pid'],
          mode: ProcessStartMode.detached,
        );
        await _exitApp();
        return;
      } else if (Platform.isLinux) {
        final appImage = Platform.environment['APPIMAGE'];
        if (appImage != null && appImage.isNotEmpty) {
          final script = '''
while kill -0 $pid 2>/dev/null; do sleep 0.5; done
new=${_shQuote('$appImage.new')}
dst=${_shQuote(appImage)}
src=${_shQuote(file.path)}
if cp "\$src" "\$new" 2>/dev/null; then
  chmod +x "\$new" && mv -f "\$new" "\$dst" || dst="\$src"
else
  chmod +x "\$src" && dst="\$src"
fi
nohup "\$dst" >/dev/null 2>&1 &
''';
          await Process.start(
            '/bin/sh',
            ['-c', script],
            mode: ProcessStartMode.detached,
          );
          await _exitApp();
          return;
        }
        await Process.start(
          'xdg-open',
          [file.path],
          mode: ProcessStartMode.detached,
        );
        status = UpdateStatus.ready;
        message = '已打开安装包，请按提示完成安装';
      } else if (Platform.isMacOS) {
        final bundle = _macAppBundlePath();
        if (bundle != null && Directory(bundle).existsSync()) {
          final script = '''
while kill -0 $pid 2>/dev/null; do sleep 0.5; done
mount=\$(mktemp -d)
if hdiutil attach -nobrowse -quiet -mountpoint "\$mount" ${_shQuote(file.path)}; then
  appPath=\$(find "\$mount" -maxdepth 2 -name '*.app' -print -quit)
  tmp=${_shQuote(p.join(p.dirname(bundle), '.DaBaiTu-update.app'))}
  if [ -n "\$appPath" ] && cp -R "\$appPath" "\$tmp" 2>/dev/null; then
    rm -rf ${_shQuote(bundle)} && mv "\$tmp" ${_shQuote(bundle)} && hdiutil detach "\$mount" -quiet && open ${_shQuote(bundle)} && exit 0
  fi
  hdiutil detach "\$mount" -quiet 2>/dev/null || true
fi
open ${_shQuote(file.path)}
''';
          await Process.start(
            '/bin/sh',
            ['-c', script],
            mode: ProcessStartMode.detached,
          );
          await _exitApp();
          return;
        }
        await Process.start(
          'open',
          [file.path],
          mode: ProcessStartMode.detached,
        );
        status = UpdateStatus.ready;
        message = '已打开安装包，请按提示完成更新';
      } else {
        status = UpdateStatus.error;
        message = '当前平台暂不支持自动安装，请前往发布页手动下载。';
      }
    } catch (_) {
      status = UpdateStatus.error;
      message = '无法安装更新，可以前往发布页手动下载。';
    } finally {
      _installing = false;
      notifyListeners();
    }
  }

  String? _macAppBundlePath() {
    if (!Platform.isMacOS) return null;
    final exe = Platform.resolvedExecutable;
    final index = exe.lastIndexOf('.app/');
    if (index < 0) return null;
    return exe.substring(0, index + 4);
  }

  String _shQuote(String value) => "'${value.replaceAll("'", "'\\''")}'";

  Future<void> _exitApp() async {
    try {
      await globalState.container.read(systemActionProvider.notifier).handleExit();
    } catch (_) {
      exit(0);
    }
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    const mb = 1024 * 1024;
    if (bytes >= mb) return '${(bytes / mb).toStringAsFixed(1)} MB';
    return '${(bytes / 1024).toStringAsFixed(0)} KB';
  }
}
