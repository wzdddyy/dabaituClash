import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:crypto/crypto.dart';
import 'package:dabaitu_clash/common/common.dart';
import 'package:dabaitu_clash/common/local_vault.dart';
import 'package:dabaitu_clash/core/core.dart' show TrafficSample;
import 'package:dabaitu_clash/dabaitu/api.dart';
import 'package:dabaitu_clash/dabaitu/device.dart';
import 'package:dabaitu_clash/enum/enum.dart';
import 'package:dabaitu_clash/models/models.dart';
import 'package:dabaitu_clash/providers/providers.dart';
import 'package:dabaitu_clash/state.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show ProviderContainer;
import 'package:shared_preferences/shared_preferences.dart';

const daBaiTuProfileLabel = 'DaBaiTu';
const _tokenKey = 'dabai_tu_token';
const _userKey = 'dabai_tu_user';
const _pendingBytesKey = 'dabai_tu_pending_bytes';
const _profileConfigKeyKey = 'dabai_tu_profile_config_key';
const _serverConfigVersionKey = 'dabai_tu_server_config_version';

class DaBaiTuSession extends ChangeNotifier {
  DaBaiTuSession._();

  static final DaBaiTuSession instance = DaBaiTuSession._();

  final DaBaiTuApi api = DaBaiTuApi();

  bool initialized = false;
  bool busy = false;
  String? token;
  Map<String, dynamic>? user;
  Map<String, dynamic>? subscription;
  List<Map<String, dynamic>> plans = [];
  Map<String, dynamic>? referral;

  String? get referralCode => referral?['referral_code'] as String?;
  List<Map<String, dynamic>> announcements = [];
  List<Map<String, dynamic>> orders = [];
  List<Map<String, dynamic>> adminAlerts = [];
  List<Map<String, dynamic>> pendingAdminAlerts = [];
  List<Map<String, dynamic>> consultations = [];
  int consultationPage = 1;
  int consultationPageSize = 50;
  int consultationTotal = 0;
  String? notice;
  String? gateMessage;
  int? profileId;

  double speedUp = 0;
  double speedDown = 0;

  bool _started = false;
  bool _flushing = false;
  bool _stopping = false;
  bool _enforcingAuto = false;
  int _pendingBytes = 0;
  int _persistedBytes = 0;
  int? _lastTotalUp;
  int? _lastTotalDown;
  Timer? _timer;
  Timer? _refreshTimer;
  Timer? _persistTimer;
  Timer? _versionTimer;
  StreamSubscription<TrafficSample>? _trafficSub;
  DateTime _lastSpeedNotify = DateTime.fromMillisecondsSinceEpoch(0);

  ProviderContainer? get _container => _started ? globalState.container : null;

  Future<void> init() async {
    if (_started) return;
    _started = true;
    await initDaBaiTuDevice();
    await localVault.ensureInitialized();
    final prefs = await SharedPreferences.getInstance();
    final storedToken = prefs.getString(_tokenKey);
    if (storedToken != null && storedToken.isNotEmpty) {
      final decrypted = localVault.decrypt(storedToken);
      token = decrypted.isEmpty ? null : decrypted;
      if (!localVault.isEncrypted(storedToken) && token != null) {
        await prefs.setString(_tokenKey, localVault.encrypt(token!));
      }
    } else {
      token = storedToken;
    }
    final cachedUser = prefs.getString(_userKey);
    if (cachedUser != null) {
      try {
        final decoded = json.decode(cachedUser);
        if (decoded is Map) {
          user = decoded.cast<String, dynamic>();
        }
      } catch (_) {
        user = null;
      }
    }
    api.token = token;
    _pendingBytes = prefs.getInt(_pendingBytesKey) ?? 0;
    if (_pendingBytes < 0) _pendingBytes = 0;
    _persistedBytes = _pendingBytes;
    daBaiTuRunGuard = () => isUsable;
    final container = globalState.container;
    container.listen<CoreStatus>(
      coreStatusProvider,
      (_, next) => _onCoreStatus(next),
      fireImmediately: true,
    );
    _timer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (token != null) {
        unawaited(flushUsage());
      }
    });
    _persistTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_pendingBytes != _persistedBytes) {
        unawaited(_persistPending());
      }
    });
    _refreshTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (loggedIn) {
        // 订阅可用时不再重复拉取订阅信息/地址；只在订阅不可用（待分配、流量用尽、设备限制）或尚未获取时轮询，便于自动恢复
        final status = subscriptionStatus;
        final needsSubscriptionRefresh =
            subscription == null ||
            status == 'pending_pool' ||
            status == 'exhausted' ||
            status == 'device_limit';
        if (needsSubscriptionRefresh) {
          unawaited(refreshSubscription().catchError((_) {}));
        }
        unawaited(loadPlans());
        if (isAdmin) {
          unawaited(loadAdminAlerts());
        }
      }
    });
    _versionTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (loggedIn) {
        unawaited(_checkSubscriptionVersion());
      }
    });
    if (token != null && token!.isNotEmpty) {
      try {
        await _waitForCoreReady();
        await refreshAll();
      } on DaBaiTuApiException catch (error) {
        if (error.statusCode == 401) {
          await _clearSession(error.message);
        } else {
          notice = error.message;
        }
      } catch (error) {
        notice = _errorText(error);
      }
    }
    initialized = true;
    notifyListeners();
    if (_pendingBytes > 0) {
      unawaited(flushUsage());
    }
  }

  Future<void> _persistPending() async {
    if (_pendingBytes == _persistedBytes) return;
    final snapshot = _pendingBytes;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_pendingBytesKey, snapshot);
      _persistedBytes = snapshot;
    } catch (_) {
      // 持久化失败不影响内存中的待上报流量
    }
  }

  Future<void> _clearPending() async {
    _pendingBytes = 0;
    _persistedBytes = 0;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_pendingBytesKey);
    } catch (_) {
      // 忽略
    }
  }

  /// 登录态恢复时等待核心初始化完成，避免订阅配置校验/写入失败。
  Future<void> _waitForCoreReady() async {
    final container = _container;
    if (container == null) return;
    for (var i = 0; i < 100; i++) {
      try {
        if (container.read(initProvider) &&
            container.read(coreStatusProvider) == CoreStatus.connected) {
          return;
        }
      } catch (_) {
        // 核心尚未就绪
      }
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  void clearNotice() {
    if (notice == null) return;
    notice = null;
    notifyListeners();
  }

  void showNotice(String message) {
    notice = message;
    notifyListeners();
  }

  String _errorText(Object error) {
    if (error is DaBaiTuApiException) return error.message;
    return '操作失败，请稍后重试';
  }

  bool get loggedIn => token != null && token!.isNotEmpty;

  bool get isAdmin => user?['role'] == 'admin';

  String get email =>
      (user?['email'] as String?) ?? (user?['username'] as String?) ?? '';

  String get subscriptionStatus =>
      (subscription?['status'] as String?) ?? 'none';

  bool get isUsable => subscriptionStatus == 'active';

  String? get statusMessage {
    final status = subscriptionStatus;
    final message = subscription?['message'];
    if (message is String && message.isNotEmpty) return message;
    return switch (status) {
      'active' => null,
      'none' => '当前没有生效中的套餐',
      'exhausted' => '流量已用尽，请购买或续费套餐',
      'expired' => '套餐已到期，请续费或重新购买',
      'pending_pool' => '正在为你分配可用节点，请稍后重试',
      _ => '套餐状态异常，请稍后重试',
    };
  }

  int? get expiresAt => (subscription?['expires_at'] as num?)?.toInt();
  int? get resetAt => (subscription?['reset_at'] as num?)?.toInt();
  bool get monthlyReset => subscription?['monthly_reset'] == true;
  int get quotaBytes => (subscription?['quota_bytes'] as num?)?.toInt() ?? 0;
  int get usedBytes => (subscription?['used_bytes'] as num?)?.toInt() ?? 0;
  int? get remainingBytes =>
      (subscription?['remaining_bytes'] as num?)?.toInt();
  String? get planName {
    final plan = subscription?['plan'];
    if (plan is Map) return plan['name'] as String?;
    return null;
  }

  bool get locationEnabled => subscription?['location_enabled'] == true;

  int? get locationOrderId =>
      (subscription?['location_order_id'] as num?)?.toInt();

  int? get locationExpiresAt =>
      (subscription?['location_expires_at'] as num?)?.toInt();

  String? get locationRegion => subscription?['location_region'] as String?;

  List<Map<String, dynamic>> devices = [];
  int maxDevices = 0;

  int? get activeOrderId {
    final order = subscription?['order'];
    if (order is Map && order['id'] is num) {
      return (order['id'] as num).toInt();
    }
    return null;
  }

  Map<String, dynamic>? get activeOrder {
    final order = subscription?['order'];
    if (order is Map) return order.cast<String, dynamic>();
    return null;
  }

  Map<String, dynamic>? get pendingOrder =>
      orders.firstWhereOrNull((order) => order['status'] == 'pending');

  int _payPanelSeq = 0;
  int activePayPanelToken = 0;

  int beginPayPanel() {
    activePayPanelToken = ++_payPanelSeq;
    notifyListeners();
    return activePayPanelToken;
  }

  void endPayPanel(int? token) {
    if (token == null || activePayPanelToken != token) return;
    activePayPanelToken = 0;
    notifyListeners();
  }

  void closeActivePayPanel() {
    if (activePayPanelToken == 0) return;
    activePayPanelToken = 0;
    notifyListeners();
  }

  Future<void> _saveAuth(Map<String, dynamic> response) async {
    token = response['token'] as String?;
    api.token = token;
    final rawUser = response['user'];
    user = rawUser is Map ? rawUser.cast<String, dynamic>() : null;
    final prefs = await SharedPreferences.getInstance();
    if (token != null) {
      await prefs.setString(_tokenKey, localVault.encrypt(token!));
    }
    if (user != null) {
      await prefs.setString(_userKey, json.encode(user));
    }
  }

  Future<bool> login(String email, String password) async {
    if (busy) return false;
    busy = true;
    notice = null;
    notifyListeners();
    try {
      final response = await api.login(email: email.trim(), password: password);
      await _saveAuth(response);
      await _waitForCoreReady();
      await refreshAll();
      return true;
    } catch (error) {
      notice = _errorText(error);
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<bool> register({
    required String email,
    required String password,
    String? ref,
  }) async {
    if (busy) return false;
    busy = true;
    notice = null;
    notifyListeners();
    try {
      final response = await api.register(
        email: email.trim(),
        password: password,
        ref: ref,
      );
      await _saveAuth(response);
      await _waitForCoreReady();
      await refreshAll();
      return true;
    } catch (error) {
      notice = _errorText(error);
      return false;
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  Future<void> refreshAll() async {
    if (!loggedIn) return;
    await refreshSubscription();
    await Future.wait([
      loadPlans(),
      loadAnnouncements(),
      loadOrders(),
      loadReferral(),
      loadAdminAlerts(),
    ]);
  }

  String _adminAlertKey(Map<String, dynamic> item) =>
      '${item['id'] ?? ''}|${item['level'] ?? ''}';

  /// 咨询服务：普通用户加载自己的咨询，管理员分页加载待回复咨询（每页最多 50 条）。
  Future<void> loadConsultations({int? page}) async {
    if (!loggedIn) return;
    try {
      if (isAdmin) {
        final targetPage = (page ?? consultationPage).clamp(1, 99999);
        final data = await api.adminConsultations(
          page: targetPage,
          pageSize: 50,
          status: 'pending',
        );
        final raw = data['items'];
        consultations = raw is List
            ? [
                for (final item in raw)
                  if (item is Map) item.cast<String, dynamic>(),
              ]
            : [];
        consultationPage = (data['page'] as num?)?.toInt() ?? targetPage;
        consultationPageSize = (data['page_size'] as num?)?.toInt() ?? 50;
        consultationTotal =
            (data['total'] as num?)?.toInt() ?? consultations.length;
      } else {
        consultations = await api.consultations();
        consultationPage = 1;
        consultationTotal = consultations.length;
      }
      notifyListeners();
    } catch (_) {
      // 保留上次数据
    }
  }

  Future<void> submitConsultation({
    required String title,
    required String content,
  }) async {
    await api.createConsultation(title: title, content: content);
    await loadConsultations();
  }

  Future<void> deleteConsultation(int id) async {
    await api.deleteConsultation(id);
    await loadConsultations();
  }

  Future<void> replyConsultation(int id, String reply) async {
    await api.replyConsultation(id, reply);
    await loadConsultations();
    // 回复后该条从待回复列表移除；当前页为空则回到上一页
    if (isAdmin && consultations.isEmpty && consultationPage > 1) {
      await loadConsultations(page: consultationPage - 1);
    }
  }

  bool _loadingAdminAlerts = false;
  bool _ackingAdminAlerts = false;

  /// 管理员 App 重要提醒（订阅池异常、流量预警等）：在线轮询弹窗，离线期间产生的提醒登录后弹出。
  /// 已确认的提醒由服务端按管理员账号记录，手机端/PC 端同步，不会重复弹窗。
  Future<void> loadAdminAlerts() async {
    if (!loggedIn || !isAdmin) {
      if (adminAlerts.isNotEmpty || pendingAdminAlerts.isNotEmpty) {
        adminAlerts = [];
        pendingAdminAlerts = [];
        notifyListeners();
      }
      return;
    }
    if (_loadingAdminAlerts || _ackingAdminAlerts) return;
    _loadingAdminAlerts = true;
    try {
      final data = await api.adminAlerts();
      final raw = data['items'];
      final items = raw is List
          ? [
              for (final item in raw)
                if (item is Map &&
                    (item['level'] == 'danger' || item['level'] == 'warn'))
                  item.cast<String, dynamic>(),
            ]
          : <Map<String, dynamic>>[];
      final activeKeys = items.map(_adminAlertKey).toSet();
      // 服务端已不存在的提醒（已在其他端确认或已恢复）从待弹窗队列移除
      pendingAdminAlerts = pendingAdminAlerts
          .where((item) => activeKeys.contains(_adminAlertKey(item)))
          .toList();
      adminAlerts = items;
      if (items.isNotEmpty) {
        final queued = pendingAdminAlerts.map(_adminAlertKey).toSet();
        final added = items
            .where((item) => !queued.contains(_adminAlertKey(item)))
            .toList();
        if (added.isNotEmpty) {
          pendingAdminAlerts = [...pendingAdminAlerts, ...added];
        }
      }
      notifyListeners();
    } catch (_) {
      // 网络异常时保留现状，下次轮询再试
    } finally {
      _loadingAdminAlerts = false;
    }
  }

  Future<void> ackAdminAlerts(List<Map<String, dynamic>> shown) async {
    final keys = shown.map(_adminAlertKey).toList();
    final keySet = keys.toSet();
    pendingAdminAlerts = pendingAdminAlerts
        .where((item) => !keySet.contains(_adminAlertKey(item)))
        .toList();
    adminAlerts = adminAlerts
        .where((item) => !keySet.contains(_adminAlertKey(item)))
        .toList();
    _ackingAdminAlerts = true;
    notifyListeners();
    try {
      await api.ackAdminAlerts(keys);
    } catch (_) {
      // 上报失败时下次轮询服务端仍会返回该提醒，届时会重新提示
    } finally {
      _ackingAdminAlerts = false;
    }
  }

  Future<void> loadReferral() async {
    if (!loggedIn) return;
    try {
      referral = await api.referral();
      notifyListeners();
    } catch (_) {
      // 保留上次数据
    }
  }

  Future<void> loadPlans() async {
    try {
      plans = await api.plans();
      notifyListeners();
    } catch (_) {
      // 保留上次数据
    }
  }

  Future<void> loadAnnouncements() async {
    try {
      announcements = await api.announcements();
      notifyListeners();
    } catch (_) {
      // 保留上次数据
    }
  }

  Future<void> loadOrders() async {
    if (!loggedIn) return;
    try {
      orders = await api.orders();
      notifyListeners();
    } catch (_) {
      // 保留上次数据
    }
  }

  Future<void> refreshSubscription({bool forceProfileUpdate = false}) async {
    if (!loggedIn) return;
    try {
      final data = await api.subscription();
      final serverVersion = data['config_version'];
      if (serverVersion is String && serverVersion.isNotEmpty) {
        await _saveServerConfigVersion(serverVersion);
      }
      final previousKey = await _loadProfileConfigKey();
      final nextKey = _profileConfigKey(data);
      subscription = data;
      if (isUsable) {
        gateMessage = null;
        final synced = await _syncProfile(
          forceUpdate:
              forceProfileUpdate ||
              (previousKey != null && previousKey != nextKey),
        );
        if (synced) {
          await _saveProfileConfigKey(nextKey);
        }
      } else {
        final message = statusMessage;
        if (_isProxyRunning) {
          gateMessage = message;
          await stopProxy();
          notice = message;
        }
      }
      notifyListeners();
      if (!locationEnabled) {
        unawaited(_enforceAutoSelection());
      }
    } on DaBaiTuApiException catch (error) {
      if (error.statusCode == 401) {
        await _clearSession(error.message);
      } else {
        rethrow;
      }
    }
  }

  Future<String?> _loadProfileConfigKey() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_profileConfigKeyKey);
  }

  Future<void> _saveProfileConfigKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_profileConfigKeyKey, key);
  }

  Future<String?> _loadServerConfigVersion() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_serverConfigVersionKey);
  }

  Future<void> _saveServerConfigVersion(String version) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_serverConfigVersionKey, version);
  }

  bool _checkingSubscriptionVersion = false;

  /// 轻量检查订阅版本：订阅正常时不重复拉取完整订阅信息/配置，只有服务端状态、套餐、订阅池、地区或节点内容变化时才重新同步。
  Future<void> _checkSubscriptionVersion() async {
    if (!loggedIn || _checkingSubscriptionVersion) return;
    _checkingSubscriptionVersion = true;
    try {
      final data = await api.subscriptionVersion();
      final status = data['status'] as String? ?? 'none';
      final version = data['config_version'] as String? ?? '';
      final saved = await _loadServerConfigVersion();
      final changed =
          status != subscriptionStatus ||
          subscription == null ||
          (version.isNotEmpty && version != saved);
      if (changed) {
        await refreshSubscription().catchError((_) {});
      }
    } catch (_) {
      // 网络异常忽略，下次再检查
    } finally {
      _checkingSubscriptionVersion = false;
    }
  }

  /// 影响订阅配置内容的字段指纹：套餐/订单/池/自选地区/节点内容变化时重新拉取一次配置。
  String _profileConfigKey(Map<String, dynamic>? data) {
    if (data == null) return 'none';
    int? idOf(Object? value) =>
        value is Map ? (value['id'] as num?)?.toInt() : null;
    final nodes = data['nodes'];
    final nodeLines = <String>[];
    if (nodes is List) {
      for (final node in nodes) {
        if (node is Map) {
          nodeLines.add(
            '${node['name']}|${node['protocol']}|${node['server']}|${node['port']}'
            '|${node['link'] ?? ''}|${jsonEncode(node['clash'] ?? '')}',
          );
        }
      }
      nodeLines.sort();
    }
    final nodesHash = nodeLines.isEmpty
        ? ''
        : sha1.convert(utf8.encode(nodeLines.join('\n'))).toString().substring(0, 16);
    return [
      idOf(data['order']),
      idOf(data['plan']),
      idOf(data['pool']),
      data['location_enabled'] == true ? 1 : 0,
      data['location_region'] ?? '',
      nodesHash,
    ].join('|');
  }

  bool get _isProxyRunning {
    final container = _container;
    if (container == null) return false;
    try {
      return container.read(isStartProvider);
    } catch (_) {
      return false;
    }
  }

  bool _needsFreshUrl(String existing, String fresh) {
    final existingBase = existing.split('?').first;
    final freshBase = fresh.split('?').first;
    if (existingBase != freshBase) return true;
    final uri = Uri.tryParse(existing);
    final expire = int.tryParse(uri?.queryParameters['e'] ?? '');
    if (expire == null) return true;
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    return expire - now < 6 * 3600;
  }

  /// 本地订阅 YAML 是否可用（非空且包含 Clash 节点段），损坏则删除文件以便重新下载。
  Future<bool> _isUsableYamlFile(File file) async {
    try {
      if (await file.length() == 0) return false;
      final content = await file.readAsString();
      return content.contains('proxies:');
    } catch (_) {
      return false;
    }
  }

  Future<bool> _syncProfile({bool forceUpdate = false}) async {
    final subUrl = subscription?['sub_url'] as String?;
    if (subUrl == null || subUrl.isEmpty) return false;
    final container = _container;
    if (container == null) return false;
    final profiles = container.read(profilesProvider);
    final action = container.read(profilesActionProvider.notifier);
    for (final profile in [...profiles]) {
      if (profile.label != daBaiTuProfileLabel) {
        await action.deleteProfile(profile.id);
      }
    }
    final existing = container
        .read(profilesProvider)
        .firstWhereOrNull((profile) => profile.label == daBaiTuProfileLabel);
    Profile target;
    var urlChanged = false;
    if (existing == null) {
      target = Profile.normal(label: daBaiTuProfileLabel, url: subUrl).copyWith(
        autoUpdate: true,
        autoUpdateDuration: const Duration(hours: 12),
      );
      container.read(profilesProvider.notifier).put(target);
      urlChanged = true;
    } else {
      target = existing;
      if (_needsFreshUrl(existing.url, subUrl)) {
        target = existing.copyWith(
          url: subUrl,
          autoUpdate: true,
          autoUpdateDuration: const Duration(hours: 12),
        );
        container.read(profilesProvider.notifier).put(target);
        urlChanged = true;
      }
    }
    final file = await target.file;
    var fileExists = await file.exists();
    if (fileExists && !await _isUsableYamlFile(file)) {
      // 本地 YAML 损坏：直接删除，走文件缺失重新下载流程
      try {
        await file.delete();
      } catch (_) {
        // 删除失败按文件缺失继续尝试重新下载
      }
      fileExists = false;
    }
    final lastUpdate = target.lastUpdateDate;
    final stale =
        lastUpdate == null ||
        DateTime.now().difference(lastUpdate) > const Duration(hours: 12);
    if (forceUpdate || urlChanged || !fileExists || stale) {
      try {
        await action.updateProfile(
          container
                  .read(profilesProvider)
                  .firstWhereOrNull((item) => item.id == target.id) ??
              target,
        );
      } catch (error) {
        notice = '订阅配置更新失败：${_errorText(error)}';
        return false;
      }
    }
    profileId = target.id;
    if (container.read(currentProfileIdProvider) != target.id) {
      container.read(currentProfileIdProvider.notifier).value = target.id;
    }
    return true;
  }

  Future<void> _clearSession(String? message) async {
    if (_isProxyRunning) {
      await stopProxy(silent: true);
    }
    token = null;
    api.token = null;
    user = null;
    subscription = null;
    orders = [];
    devices = [];
    referral = null;
    maxDevices = 0;
    adminAlerts = [];
    pendingAdminAlerts = [];
    consultations = [];
    consultationPage = 1;
    consultationPageSize = 50;
    consultationTotal = 0;
    profileId = null;
    notice = message;
    await _clearPending();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
    await prefs.remove(_userKey);
    await prefs.remove(_profileConfigKeyKey);
    await prefs.remove(_serverConfigVersionKey);
    notifyListeners();
  }

  Future<void> logout() async {
    if (_isProxyRunning) {
      await stopProxy();
    }
    try {
      await api.logout();
    } catch (_) {
      // 服务端会话清理失败不影响本地退出
    }
    final container = _container;
    if (container != null) {
      final action = container.read(profilesActionProvider.notifier);
      for (final profile in [...container.read(profilesProvider)]) {
        await action.deleteProfile(profile.id);
      }
    }
    await _clearSession(null);
  }

  Future<bool> connectProxy() async {
    if (!loggedIn) {
      notice = '请先登录账号';
      notifyListeners();
      return false;
    }
    if (_isProxyRunning) return true;
    await _waitForCoreReady();
    try {
      await refreshSubscription();
    } catch (error) {
      notice = _errorText(error);
      notifyListeners();
      return false;
    }
    if (!isUsable) {
      gateMessage = statusMessage;
      notice = statusMessage;
      notifyListeners();
      return false;
    }
    final container = _container;
    if (container == null) return false;
    await _syncProfile();
    final profile = container
        .read(profilesProvider)
        .firstWhereOrNull((item) => item.label == daBaiTuProfileLabel);
    if (profile == null) {
      gateMessage = '订阅配置尚未同步，请稍后重试';
      notifyListeners();
      return false;
    }
    final file = await profile.file;
    // 服务器已定时刷新并解析订阅池，这里直接使用本地缓存配置，不再每次连接都重新下载解析
    if (!await file.exists()) {
      gateMessage = '订阅配置尚未准备好，请检查网络后重试';
      notifyListeners();
      return false;
    }
    gateMessage = null;
    notifyListeners();
    container.read(commonActionProvider.notifier).toggleRunning();
    return true;
  }

  Future<void> stopProxy({bool silent = false}) async {
    if (_stopping) return;
    if (!_isProxyRunning) {
      await flushUsage();
      return;
    }
    _stopping = true;
    try {
      await _container?.read(setupActionProvider.notifier).setRunning(false);
    } catch (_) {
      // 忽略停止过程中的异常
    } finally {
      _stopping = false;
    }
    await flushUsage();
    if (!silent) {
      notifyListeners();
    }
  }

  void _onCoreStatus(CoreStatus status) {
    if (status == CoreStatus.connected) {
      _startTrafficFeed();
      if (!loggedIn || !isUsable) {
        unawaited(_guardInvalidRun());
      }
      if (subscription != null && !locationEnabled) {
        unawaited(_enforceAutoSelection());
      }
    } else {
      unawaited(_stopTrafficFeed());
    }
  }

  /// 未开通「自选位置」时，强制使用「自动选择」线路。
  Future<void> _enforceAutoSelection() async {
    if (locationEnabled || _enforcingAuto || subscription == null) return;
    final container = _container;
    if (container == null) return;
    _enforcingAuto = true;
    try {
      for (var i = 0; i < 5; i++) {
        if (locationEnabled) return;
        try {
          if (container.read(coreStatusProvider) != CoreStatus.connected) {
            return;
          }
          final groups = container.read(groupsProvider);
          Group? target;
          for (final group in groups) {
            if (group.name == 'GLOBAL') continue;
            if (group.all.any((proxy) => proxy.name == '自动选择')) {
              target = group;
              break;
            }
          }
          if (target == null) {
            for (final group in groups) {
              if (group.name == '节点选择') {
                target = group;
                break;
              }
            }
          }
          if (target != null) {
            if (!target.all.any((proxy) => proxy.name == '自动选择')) {
              return;
            }
            final profile = container.read(currentProfileProvider);
            final selected =
                profile?.selectedMap[target.name] ?? target.now ?? '';
            if (selected != '自动选择') {
              await container
                  .read(proxiesActionProvider.notifier)
                  .changeProxy(groupName: target.name, proxyName: '自动选择');
            }
            return;
          }
        } catch (_) {
          // 分组尚未就绪
        }
        await Future<void>.delayed(const Duration(seconds: 1));
      }
    } finally {
      _enforcingAuto = false;
    }
  }

  Future<void> _guardInvalidRun() async {
    if (!loggedIn) {
      if (_isProxyRunning) {
        await stopProxy(silent: true);
      }
      return;
    }
    try {
      await refreshSubscription();
    } catch (_) {
      // 网络异常时不强制断开
    }
    if (loggedIn && !isUsable && _isProxyRunning) {
      gateMessage = statusMessage;
      notice = statusMessage;
      await stopProxy(silent: true);
    }
  }

  void _startTrafficFeed() {
    final container = _container;
    if (container == null) return;
    unawaited(_trafficSub?.cancel());
    _lastTotalUp = null;
    _lastTotalDown = null;
    try {
      final coreApi = container.read(coreHandlerProvider).api;
      _trafficSub = coreApi
          .watchTraffic(intervalMs: 1000, onlyProxy: true)
          .listen((sample) {
            final totalUp = sample.totalUp;
            final totalDown = sample.totalDown;
            if (_lastTotalUp != null &&
                _lastTotalDown != null &&
                totalUp >= _lastTotalUp! &&
                totalDown >= _lastTotalDown!) {
              final delta =
                  (totalUp - _lastTotalUp!) + (totalDown - _lastTotalDown!);
              if (delta > 0) {
                _pendingBytes += delta;
              }
            }
            _lastTotalUp = totalUp;
            _lastTotalDown = totalDown;
            speedUp = sample.up.toDouble();
            speedDown = sample.down.toDouble();
            final now = DateTime.now();
            if (now.difference(_lastSpeedNotify).inMilliseconds >= 900) {
              _lastSpeedNotify = now;
              notifyListeners();
            }
          }, onError: (_) {});
    } catch (_) {
      // 核心尚未就绪
    }
  }

  Future<void> _stopTrafficFeed() async {
    await _trafficSub?.cancel();
    _trafficSub = null;
    _lastTotalUp = null;
    _lastTotalDown = null;
    speedUp = 0;
    speedDown = 0;
    await flushUsage();
    notifyListeners();
  }

  Future<void> flushUsage() async {
    if (!loggedIn || _pendingBytes <= 0 || _flushing) return;
    final bytes = _pendingBytes;
    _flushing = true;
    try {
      final response = await api.reportUsage(bytes: bytes);
      _pendingBytes -= bytes;
      if (_pendingBytes < 0) _pendingBytes = 0;
      await _persistPending();
      _applyUsageResponse(response);
    } catch (_) {
      // 保留待上报字节并尽快持久化，下次启动或后续定时补报
      await _persistPending();
    } finally {
      _flushing = false;
    }
  }

  void _applyUsageResponse(Map<String, dynamic> response) {
    final current = subscription;
    if (current != null) {
      final used = (response['used_bytes'] as num?)?.toInt();
      final quota = (response['quota_bytes'] as num?)?.toInt();
      final remaining = (response['remaining_bytes'] as num?)?.toInt();
      final status = response['status'] as String?;
      if (used != null) current['used_bytes'] = used;
      if (quota != null) current['quota_bytes'] = quota;
      if (remaining != null) current['remaining_bytes'] = remaining;
      if (status != null) current['status'] = status;
      if (response['exhausted'] == true) {
        current['status'] = 'exhausted';
        current['message'] = monthlyReset
            ? '本月流量已用尽，将在下个重置日自动恢复'
            : '流量已用尽，请购买或续费套餐';
      }
    }
    if (response['exhausted'] == true) {
      final message = monthlyReset ? '本月流量已用尽，将在下个重置日自动恢复' : '流量已用尽，请购买或续费套餐';
      gateMessage = message;
      notice = message;
      unawaited(stopProxy(silent: true));
    }
    notifyListeners();
  }

  Future<void> setRegion(String? region) async {
    if (!loggedIn) return;
    await api.setRegion(region);
    await refreshSubscription(forceProfileUpdate: true);
    notifyListeners();
  }

  Future<void> loadDevices() async {
    if (!loggedIn) return;
    try {
      final data = await api.devices();
      maxDevices = (data['max_devices'] as num?)?.toInt() ?? 0;
      final items = data['items'];
      devices = items is List
          ? [
              for (final item in items)
                if (item is Map) item.cast<String, dynamic>(),
            ]
          : [];
      notifyListeners();
    } catch (_) {
      // 保留上次数据
    }
  }

  Future<void> removeDevice(String deviceId) async {
    await api.removeDevice(deviceId);
    await loadDevices();
  }

  Future<Map<String, dynamic>> cancelPendingOrder(int orderId) async {
    await api.cancelOrder(orderId);
    await loadOrders();
    return const {};
  }

  void notify() => notifyListeners();
}
