import 'dart:async';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:dabaitu_clash/dabaitu/api.dart';
import 'package:dabaitu_clash/dabaitu/session.dart';
import 'package:dabaitu_clash/dabaitu/theme.dart';
import 'package:dabaitu_clash/dabaitu/widgets.dart';
import 'package:dabaitu_clash/enum/enum.dart';
import 'package:dabaitu_clash/models/models.dart';
import 'package:dabaitu_clash/providers/providers.dart';
import 'package:dabaitu_clash/ui/qr_code.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

const _cycleLabels = {'monthly': '月付', 'quarterly': '季付', 'yearly': '年付'};

const _regionRules = <(String, String, List<String>)>[
  ('香港', '🇭🇰', ['香港', 'Hong Kong', 'HK']),
  ('台湾', '🇹🇼', ['台湾', '台灣', '台北', 'Taipei', 'Taiwan']),
  ('日本', '🇯🇵', ['日本', '东京', '東京', '大阪', 'Japan', 'Tokyo', 'Osaka']),
  ('新加坡', '🇸🇬', ['新加坡', '狮城', 'Singapore', 'SG']),
  (
    '美国',
    '🇺🇸',
    [
      '美国',
      '美國',
      '洛杉矶',
      '硅谷',
      '西雅图',
      '纽约',
      '芝加哥',
      '圣何塞',
      '达拉斯',
      'United States',
      'USA',
      'Los Angeles',
      'Dallas',
    ],
  ),
  ('韩国', '🇰🇷', ['韩国', '韓國', '首尔', '首爾', 'Korea', 'Seoul']),
  ('英国', '🇬🇧', ['英国', '英國', '伦敦', '倫敦', 'United Kingdom', 'London', 'UK']),
  ('德国', '🇩🇪', ['德国', '德國', '法兰克福', 'Germany', 'Frankfurt']),
  ('法国', '🇫🇷', ['法国', '法國', '巴黎', 'France', 'Paris']),
  ('加拿大', '🇨🇦', ['加拿大', '多伦多', '温哥华', 'Canada', 'Toronto']),
  ('澳大利亚', '🇦🇺', ['澳大利亚', '澳洲', '悉尼', '墨尔本', 'Australia', 'Sydney']),
  ('荷兰', '🇳🇱', ['荷兰', '荷蘭', '阿姆斯特丹', 'Netherlands', 'Amsterdam']),
  ('俄罗斯', '🇷🇺', ['俄罗斯', '俄羅斯', '莫斯科', 'Russia', 'Moscow']),
  ('印度', '🇮🇳', ['印度', '孟买', 'India', 'Mumbai']),
  ('土耳其', '🇹🇷', ['土耳其', '伊斯坦布尔', 'Turkey']),
  ('马来西亚', '🇲🇾', ['马来西亚', '馬來西亞', '吉隆坡', 'Malaysia']),
  ('泰国', '🇹🇭', ['泰国', '泰國', '曼谷', 'Thailand', 'Bangkok']),
  ('越南', '🇻🇳', ['越南', 'Vietnam']),
  ('菲律宾', '🇵🇭', ['菲律宾', '菲律賓', '马尼拉', 'Philippines']),
  ('印度尼西亚', '🇮🇩', ['印度尼西亚', '印尼', '雅加达', 'Indonesia']),
  ('阿联酋', '🇦🇪', ['阿联酋', '迪拜', 'Dubai', 'UAE']),
  ('巴西', '🇧🇷', ['巴西', '圣保罗', 'Brazil']),
  ('阿根廷', '🇦🇷', ['阿根廷', 'Argentina']),
  ('瑞士', '🇨🇭', ['瑞士', '苏黎世', 'Switzerland']),
  ('瑞典', '🇸🇪', ['瑞典', '斯德哥尔摩', 'Sweden']),
  ('芬兰', '🇫🇮', ['芬兰', '赫尔辛基', 'Finland']),
  ('波兰', '🇵🇱', ['波兰', 'Poland']),
  ('爱尔兰', '🇮🇪', ['爱尔兰', '都柏林', 'Ireland']),
  ('以色列', '🇮🇱', ['以色列', 'Israel']),
  ('墨西哥', '🇲🇽', ['墨西哥', 'Mexico']),
  ('南非', '🇿🇦', ['南非', 'South Africa']),
  ('乌克兰', '🇺🇦', ['乌克兰', 'Ukraine']),
  ('捷克', '🇨🇿', ['捷克', 'Czech']),
  ('奥地利', '🇦🇹', ['奥地利', 'Austria']),
  ('挪威', '🇳🇴', ['挪威', 'Norway']),
  ('丹麦', '🇩🇰', ['丹麦', 'Denmark']),
  ('西班牙', '🇪🇸', ['西班牙', 'Spain']),
  ('意大利', '🇮🇹', ['意大利', 'Italy']),
  ('葡萄牙', '🇵🇹', ['葡萄牙', 'Portugal']),
  ('罗马尼亚', '🇷🇴', ['罗马尼亚', 'Romania']),
  ('沙特', '🇸🇦', ['沙特', 'Saudi']),
  ('新西兰', '🇳🇿', ['新西兰', 'New Zealand']),
  ('澳门', '🇲🇴', ['澳门', '澳門', 'Macau']),
];

const _builtinNames = {
  'DIRECT',
  'REJECT',
  'REJECT-DROP',
  'PASS',
  'COMPATIBLE',
  'GLOBAL',
  '自动选择',
  '节点选择',
};

String _regionOf(String name) {
  final lower = name.toLowerCase();
  for (final (label, _, keywords) in _regionRules) {
    for (final keyword in keywords) {
      if (keyword.codeUnitAt(0) < 128) {
        final pattern = RegExp(
          '(?<![a-z])${RegExp.escape(keyword.toLowerCase())}(?![a-z])',
        );
        if (pattern.hasMatch(lower)) return label;
      } else if (name.contains(keyword)) {
        return label;
      }
    }
  }
  return '其他';
}

String _emojiOf(String region) {
  for (final (label, emoji, _) in _regionRules) {
    if (label == region) return emoji;
  }
  return '🌐';
}

Group? _pickGroup(List<Group> groups) {
  final selectors = groups
      .where(
        (group) =>
            group.type == GroupType.Selector &&
            group.all.any((proxy) => !_builtinNames.contains(proxy.name)),
      )
      .toList();
  if (selectors.isEmpty) return null;
  final named = selectors.where((group) => group.name == '节点选择').firstOrNull;
  if (named != null) return named;
  final notGlobal = selectors
      .where((group) => group.name.toUpperCase() != 'GLOBAL')
      .firstOrNull;
  return notGlobal ?? selectors.first;
}

class _LocationPendingPay {
  const _LocationPendingPay({
    required this.orderId,
    required this.orderNo,
    required this.payToken,
    required this.amountCents,
    required this.discountCents,
    required this.planName,
  });

  final int orderId;
  final String orderNo;
  final String payToken;
  final int amountCents;
  final int discountCents;
  final String planName;
}

class RegionsPage extends ConsumerStatefulWidget {
  const RegionsPage({super.key, required this.onOpenPlans});

  final VoidCallback onOpenPlans;

  @override
  ConsumerState<RegionsPage> createState() => _RegionsPageState();
}

class _RegionsPageState extends ConsumerState<RegionsPage> {
  String? _expandedRegion;
  bool _selecting = false;
  bool _changingRegion = false;
  bool _buyingLocation = false;
  bool _renewingCurrent = false;
  bool _changingPlan = false;
  bool _useCommissionForUpgrade = false;
  bool _useCommissionForRenew = false;
  bool _useCommissionForLocation = false;
  String _renewCycle = 'monthly';
  bool _startingPay = false;
  bool _payLaunched = false;
  bool _showWechatQr = false;
  String? _wechatQrUrl;
  String _lastChannel = 'wechat';
  String? _payError;
  _LocationPendingPay? _pendingPay;
  int? _payPanelToken;
  Timer? _pollTimer;
  Timer? _countdownTimer;
  int _remainingSeconds = 0;

  @override
  void dispose() {
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    super.dispose();
  }

  bool get _isMobilePlatform => Platform.isAndroid || Platform.isIOS;

  String _errorText(Object error) {
    if (error is DaBaiTuApiException) return error.message;
    return '操作失败，请稍后重试';
  }

  Map<String, dynamic>? _locationPlanOf(DaBaiTuSession session) {
    return session.plans.firstWhereOrNull(
      (plan) => (plan['plan_type'] ?? 'standard') == 'location',
    );
  }

  List<Map<String, dynamic>> _cyclesOf(Map<String, dynamic> plan) {
    final cycles = plan['cycles'];
    if (cycles is List) {
      return [
        for (final item in cycles)
          if (item is Map) item.cast<String, dynamic>(),
      ];
    }
    return const [];
  }

  String? _locationCycle(Map<String, dynamic> plan) {
    final cycles = _cyclesOf(plan);
    if (cycles.any((cycle) => cycle['key'] == 'monthly')) return 'monthly';
    final first = cycles.firstOrNull;
    if (first != null && first['key'] is String) {
      return first['key'] as String;
    }
    if (plan['monthly_price_cents'] != null) return 'monthly';
    return null;
  }

  int? _cyclePrice(Map<String, dynamic> plan, String? cycle) {
    if (cycle == null) return null;
    final info = _cyclesOf(
      plan,
    ).firstWhereOrNull((item) => item['key'] == cycle);
    final price = (info?['price_cents'] as num?)?.toInt();
    if (price != null) return price;
    if (cycle == 'monthly') {
      return (plan['monthly_price_cents'] as num?)?.toInt();
    }
    return null;
  }

  Map<String, dynamic>? _planOfId(DaBaiTuSession session, Object? planId) {
    return session.plans.firstWhereOrNull((plan) => plan['id'] == planId);
  }

  Map<String, dynamic>? _renewTarget(DaBaiTuSession session) {
    final active = session.activeOrder;
    if (active != null) return active;
    return session.orders.firstWhereOrNull((order) {
      final status = order['status'];
      if (status != 'active' && status != 'exhausted' && status != 'expired') {
        return false;
      }
      final plan = _planOfId(session, order['plan_id']);
      return plan != null && (plan['plan_type'] ?? 'standard') == 'standard';
    });
  }

  Future<void> _renewCurrent(
    Map<String, dynamic> order,
    Map<String, dynamic> plan,
    String cycle, {
    bool useCommission = false,
  }) async {
    if (_renewingCurrent) return;
    final session = DaBaiTuSession.instance;
    final orderId = (order['id'] as num?)?.toInt();
    if (orderId == null || _cyclePrice(plan, cycle) == null) {
      session.showNotice('当前套餐不支持所选续费周期');
      return;
    }
    setState(() {
      _renewingCurrent = true;
      _payError = null;
    });
    session.clearNotice();
    try {
      final newOrder = await session.api.renewOrder(
        orderId: orderId,
        billingCycle: cycle,
        useCommission: useCommission,
      );
      final status = newOrder['status'] as String?;
      if (status == 'active' ||
          status == 'completed' ||
          status == 'created') {
        await session.refreshAll();
        session.showNotice('续费成功，套餐已顺延');
        return;
      }
      await _openPayment(newOrder);
    } catch (error) {
      session.showNotice(_errorText(error));
    } finally {
      if (mounted) setState(() => _renewingCurrent = false);
    }
  }

  Future<bool> _confirmAction(String title, String message) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: DaBaiTuColors.surface,
        title: Text(
          title,
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: DaBaiTuColors.text,
          ),
        ),
        content: Text(
          message,
          style: const TextStyle(
            fontSize: 13,
            color: DaBaiTuColors.muted,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('确认'),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _upgradePlan(
    Map<String, dynamic> order,
    Map<String, dynamic> newPlan,
    int diffCents,
  ) async {
    if (_changingPlan) return;
    final session = DaBaiTuSession.instance;
    final orderId = (order['id'] as num?)?.toInt();
    final planId = (newPlan['id'] as num?)?.toInt();
    if (orderId == null || planId == null) return;
    final useCommission = _useCommissionForUpgrade;
    final commissionBalance =
        (session.referral?['balance_cents'] as num?)?.toInt() ?? 0;
    final discount = useCommission
        ? (commissionBalance < diffCents ? commissionBalance : diffCents)
        : 0;
    final payable = diffCents - discount;
    final ok = await _confirmAction(
      '确认升级套餐',
      '确认升级到「${newPlan['name']}」？需补差价 ${formatMoney(diffCents)}。'
          '${useCommission ? '\n将使用推广佣金抵扣 ${formatMoney(discount)}，实付 ${formatMoney(payable)}。' : ''}'
          '\n升级后到期时间不变，当月流量补足至新套餐标准。',
    );
    if (!ok || !mounted) return;
    setState(() => _changingPlan = true);
    try {
      final result = await session.api.upgradeOrder(
        orderId: orderId,
        planId: planId,
        useCommission: useCommission,
      );
      final status = result['status'] as String?;
      if (status == 'active' ||
          status == 'completed' ||
          status == 'created') {
        await session.refreshAll();
        session.showNotice('套餐已升级为 ${newPlan['name']}');
        return;
      }
      await _openPayment(result);
    } catch (error) {
      session.showNotice(_errorText(error));
    } finally {
      if (mounted) setState(() => _changingPlan = false);
    }
  }

  Future<void> _downgradePlan(
    Map<String, dynamic> order,
    Map<String, dynamic> newPlan,
  ) async {
    if (_changingPlan) return;
    final session = DaBaiTuSession.instance;
    final orderId = (order['id'] as num?)?.toInt();
    final planId = (newPlan['id'] as num?)?.toInt();
    if (orderId == null || planId == null) return;
    final ok = await _confirmAction(
      '确认降级套餐',
      '确认降级到「${newPlan['name']}」？\n降级后到期时间不变，当月流量调整为更低套餐标准，已用流量不退还，不退款。',
    );
    if (!ok || !mounted) return;
    setState(() => _changingPlan = true);
    try {
      await session.api.downgradeOrder(orderId: orderId, planId: planId);
      await session.refreshAll();
      session.showNotice('已降级为 ${newPlan['name']}');
    } catch (error) {
      session.showNotice(_errorText(error));
    } finally {
      if (mounted) setState(() => _changingPlan = false);
    }
  }

  Future<void> _startLocationPurchase(Map<String, dynamic> plan) async {
    if (_buyingLocation) return;
    final session = DaBaiTuSession.instance;
    final planId = (plan['id'] as num?)?.toInt();
    final cycle = _locationCycle(plan);
    if (planId == null || cycle == null || _cyclePrice(plan, cycle) == null) {
      session.showNotice('自选位置套餐暂不可购买');
      return;
    }
    setState(() {
      _buyingLocation = true;
      _payError = null;
    });
    session.clearNotice();
    try {
      final renewOrderId = session.locationEnabled
          ? session.locationOrderId
          : null;
      final commissionBalance =
          (session.referral?['balance_cents'] as num?)?.toInt() ?? 0;
      final useCommission = _useCommissionForLocation && commissionBalance > 0;
      final order = renewOrderId != null
          ? await session.api.renewOrder(
              orderId: renewOrderId,
              billingCycle: cycle,
              useCommission: useCommission,
            )
          : await session.api.createOrder(
              planId: planId,
              billingCycle: cycle,
              useCommission: useCommission,
            );
      final status = order['status'] as String?;
      if (status == 'active' ||
          status == 'completed' ||
          status == 'created') {
        await session.refreshAll();
        session.showNotice('自选位置已生效');
        return;
      }
      await _openPayment(order);
    } catch (error) {
      session.showNotice(_errorText(error));
    } finally {
      if (mounted) setState(() => _buyingLocation = false);
    }
  }

  Future<void> _openPayment(Map<String, dynamic> order) async {
    final session = DaBaiTuSession.instance;
    final orderId = (order['id'] as num?)?.toInt();
    if (orderId == null) return;
    final payment = await session.api.createPayment(orderId);
    final orderNo = (payment['order_no'] ?? order['order_no'] ?? '').toString();
    final payToken = (payment['pay_token'] ?? '').toString();
    if (orderNo.isEmpty || payToken.isEmpty) {
      throw const DaBaiTuApiException('创建支付订单失败，请稍后重试');
    }
    await session.loadOrders();
    final deadline = (order['pay_expires_at'] as num?)?.toInt();
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final remain = deadline == null
        ? 600
        : (deadline - now).clamp(1, 3600).toInt();
    if (!mounted) return;
    final panelToken = session.beginPayPanel();
    setState(() {
      _pendingPay = _LocationPendingPay(
        orderId: orderId,
        orderNo: orderNo,
        payToken: payToken,
        amountCents: (order['amount_cents'] as num?)?.toInt() ?? 0,
        discountCents: (order['discount_cents'] as num?)?.toInt() ?? 0,
        planName: (order['plan_name'] as String?) ?? '套餐',
      );
      _payPanelToken = panelToken;
      _payError = null;
      _payLaunched = false;
      _showWechatQr = false;
      _wechatQrUrl = null;
      _remainingSeconds = remain;
    });
    _startCountdown();
    _startPolling();
  }

  void _startCountdown() {
    _countdownTimer?.cancel();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_remainingSeconds <= 0) {
        timer.cancel();
        return;
      }
      setState(() => _remainingSeconds--);
    });
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _checkPayment();
    });
  }

  Future<void> _checkPayment() async {
    final pay = _pendingPay;
    if (pay == null) {
      _pollTimer?.cancel();
      return;
    }
    final session = DaBaiTuSession.instance;
    try {
      final result = await session.api.paymentOrder(
        orderNo: pay.orderNo,
        payToken: pay.payToken,
      );
      final order = result['order'];
      final status = order is Map ? order['status'] as String? : null;
      if (status == 'active' || status == 'completed' || status == 'created') {
        _pollTimer?.cancel();
        _countdownTimer?.cancel();
        final panelToken = _payPanelToken;
        if (mounted) {
          setState(() {
            _pendingPay = null;
            _payPanelToken = null;
            _payError = null;
            _showWechatQr = false;
            _wechatQrUrl = null;
          });
        }
        session.endPayPanel(panelToken);
        await session.refreshSubscription().catchError((_) {});
        await session.loadOrders();
        await session.loadPlans();
        session.showNotice('支付成功，套餐已生效');
        return;
      }
      if (status == 'cancelled' || status == 'failed' || status == 'refunded') {
        _pollTimer?.cancel();
        if (mounted) {
          setState(() => _payError = '订单状态异常（$status），请重新下单');
        }
      }
    } catch (_) {
      // 轮询失败忽略，继续等待
    }
  }

  String _payScanUrl(_LocationPendingPay pay) {
    final base = dabaituApiBase.endsWith('/')
        ? dabaituApiBase.substring(0, dabaituApiBase.length - 1)
        : dabaituApiBase;
    return '$base/api/v1/payments/scan/${Uri.encodeComponent(pay.orderNo)}?t=${Uri.encodeComponent(pay.payToken)}';
  }

  Future<void> _launchPay(String channel) async {
    final pay = _pendingPay;
    if (pay == null || _startingPay) return;
    final session = DaBaiTuSession.instance;
    if (_isMobilePlatform && channel == 'wechat') {
      setState(() {
        _startingPay = true;
        _payError = null;
        _showWechatQr = false;
        _wechatQrUrl = null;
        _lastChannel = channel;
      });
      try {
        final result = await session.api.startPayment(
          orderNo: pay.orderNo,
          payToken: pay.payToken,
          channel: channel,
        );
        final raw = result['pay_url'] ?? result['qr_code'];
        final payUrl = raw is String ? raw.trim() : '';
        final uri = payUrl.isEmpty ? null : Uri.tryParse(payUrl);
        if (uri == null || (uri.scheme != 'http' && uri.scheme != 'https')) {
          throw const DaBaiTuApiException('支付通道未返回微信支付链接，请稍后重试');
        }
        if (!mounted) return;
        setState(() {
          _wechatQrUrl = payUrl;
          _showWechatQr = true;
          _payLaunched = true;
        });
        _startPolling();
      } catch (error) {
        if (mounted) {
          setState(() {
            _showWechatQr = false;
            _wechatQrUrl = null;
            _payError = _errorText(error);
          });
        }
      } finally {
        if (mounted) setState(() => _startingPay = false);
      }
      return;
    }
    setState(() {
      _startingPay = true;
      _payError = null;
      _showWechatQr = false;
      _wechatQrUrl = null;
      _lastChannel = channel;
    });
    try {
      final result = await session.api.startPayment(
        orderNo: pay.orderNo,
        payToken: pay.payToken,
        channel: channel,
      );
      final payUrl = (result['pay_url'] ?? result['qr_code']) as String?;
      if (payUrl == null || payUrl.isEmpty) {
        throw const DaBaiTuApiException('支付通道未返回支付链接，请稍后重试');
      }
      final uri = Uri.tryParse(payUrl);
      if (uri == null) {
        throw const DaBaiTuApiException('支付链接格式异常');
      }
      var target = uri;
      if (_isMobilePlatform &&
          channel == 'alipay' &&
          (uri.scheme == 'http' || uri.scheme == 'https')) {
        final alipayUri = Uri.parse(
          'alipays://platformapi/startapp?appId=20000067&url=${Uri.encodeComponent(payUrl)}',
        );
        if (await canLaunchUrl(alipayUri)) {
          target = alipayUri;
        }
      }
      final launched = await launchUrl(
        target,
        mode: LaunchMode.externalApplication,
      );
      if (!mounted) return;
      setState(() {
        _payLaunched = true;
        if (!launched) {
          _payError = '未能自动打开支付应用，请点击下方“重新调起支付”后再试';
        }
      });
      _startPolling();
    } catch (error) {
      if (mounted) {
        setState(() => _payError = _errorText(error));
      }
    } finally {
      if (mounted) setState(() => _startingPay = false);
    }
  }

  Future<void> _cancelPending() async {
    final pay = _pendingPay;
    if (pay == null) return;
    final session = DaBaiTuSession.instance;
    final panelToken = _payPanelToken;
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    try {
      await session.api.cancelOrder(pay.orderId);
    } catch (_) {
      // 忽略取消失败
    }
    if (mounted) {
      setState(() {
        _pendingPay = null;
        _payPanelToken = null;
        _payError = null;
        _showWechatQr = false;
        _wechatQrUrl = null;
      });
    }
    session.endPayPanel(panelToken);
    await session.loadOrders();
  }

  Future<void> _closePayment() async {
    final session = DaBaiTuSession.instance;
    final panelToken = _payPanelToken;
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    if (mounted) {
      setState(() {
        _pendingPay = null;
        _payPanelToken = null;
        _payError = null;
        _showWechatQr = false;
        _wechatQrUrl = null;
      });
    }
    session.endPayPanel(panelToken);
    await session.loadOrders();
  }

  Future<void> _resumeOrder(Map<String, dynamic> order) async {
    try {
      await _openPayment(order);
    } catch (error) {
      DaBaiTuSession.instance.showNotice(_errorText(error));
    }
  }

  Future<void> _cancelOrder(Map<String, dynamic> order) async {
    final orderId = (order['id'] as num?)?.toInt();
    if (orderId == null) return;
    final session = DaBaiTuSession.instance;
    try {
      await session.api.cancelOrder(orderId);
      session.closeActivePayPanel();
      await session.loadOrders();
      session.showNotice('已取消待支付订单');
    } catch (error) {
      session.showNotice(_errorText(error));
    }
  }

  void _cleanupStalePayment(DaBaiTuSession session) {
    final pay = _pendingPay;
    final token = _payPanelToken;
    if (pay == null || token == null) return;
    if (session.activePayPanelToken == token) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_pendingPay?.orderId != pay.orderId || _payPanelToken != token) {
        return;
      }
      if (session.activePayPanelToken == token) return;
      _pollTimer?.cancel();
      _countdownTimer?.cancel();
      setState(() {
        _pendingPay = null;
        _payPanelToken = null;
        _payError = null;
        _showWechatQr = false;
        _wechatQrUrl = null;
      });
    });
  }

  Widget _buildPendingOrderCard(
    DaBaiTuSession session,
    Map<String, dynamic> order,
  ) {
    final discount = (order['discount_cents'] as num?)?.toInt() ?? 0;
    return GlassCard(
      borderColor: DaBaiTuColors.warning.withValues(alpha: 0.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.pending_actions_rounded,
                color: DaBaiTuColors.warning,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '有待支付订单：${order['plan_name'] ?? '套餐'} ${formatMoney((order['amount_cents'] as num?) ?? 0)}'
                  '${discount > 0 ? '（佣金抵扣 ${formatMoney(discount)}）' : ''}',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: DaBaiTuColors.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: GradientButton(
                  label: '继续支付',
                  height: 42,
                  onPressed: () => _resumeOrder(order),
                ),
              ),
              const SizedBox(width: 10),
              OutlinedGlassButton(
                label: '取消订单',
                color: DaBaiTuColors.danger,
                onPressed: () => _cancelOrder(order),
              ),
            ],
          ),
        ],
      ),
    );
  }

  String _countdownText() {
    final m = _remainingSeconds ~/ 60;
    final s = _remainingSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  List<Proxy> _nodesOf(Group group) {
    return group.all
        .where(
          (proxy) =>
              !_builtinNames.contains(proxy.name) &&
              proxy.type.toLowerCase() != 'direct' &&
              proxy.type.toLowerCase() != 'reject' &&
              proxy.type.toLowerCase() != 'pass' &&
              proxy.type.toLowerCase() != 'compatible',
        )
        .toList();
  }

  Map<String, List<Proxy>> _groupByRegion(List<Proxy> nodes) {
    final map = <String, List<Proxy>>{};
    for (final node in nodes) {
      final region = _regionOf(node.name);
      map.putIfAbsent(region, () => []).add(node);
    }
    return map;
  }

  Future<void> _applyRegion(Group group, String? region) async {
    if (_changingRegion) return;
    final session = DaBaiTuSession.instance;
    setState(() => _changingRegion = true);
    try {
      await session.setRegion(region);
      if (region == null) {
        await ref
            .read(proxiesActionProvider.notifier)
            .changeProxy(groupName: group.name, proxyName: '自动选择');
      }
    } catch (error) {
      session.showNotice('$error');
    } finally {
      if (mounted) setState(() => _changingRegion = false);
    }
  }

  Future<void> _select(Group group, String proxyName) async {
    if (_selecting) return;
    setState(() => _selecting = true);
    try {
      await ref
          .read(proxiesActionProvider.notifier)
          .changeProxy(groupName: group.name, proxyName: proxyName);
      if (mounted) {
        setState(() => _expandedRegion = null);
      }
    } catch (_) {
      // changeProxy 内部已提示失败
    } finally {
      if (mounted) setState(() => _selecting = false);
    }
  }

  Widget _buildLocked(BuildContext context, DaBaiTuSession session) {
    final locationPlan = _locationPlanOf(session);
    final hasNoPlan =
        session.subscription == null ||
        session.subscription!['status'] == 'none';
    final commissionBalance =
        (session.referral?['balance_cents'] as num?)?.toInt() ?? 0;
    int? monthlyPrice;
    if (locationPlan != null) {
      final cycles = locationPlan['cycles'];
      if (cycles is List) {
        final monthly = cycles.firstWhereOrNull(
          (item) => item is Map && item['key'] == 'monthly',
        );
        if (monthly is Map) {
          monthlyPrice = (monthly['price_cents'] as num?)?.toInt();
        }
      }
      monthlyPrice ??= (locationPlan['monthly_price_cents'] as num?)?.toInt();
    }
    return DaBaiTuPage(
      child: ListView(
        padding: daBaiTuPagePadding(context),
        children: [
          const Text(
            '我的套餐',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: DaBaiTuColors.text,
          ),
        ),
        const SizedBox(height: 18),
        if (session.notice != null) ...[
          NoticeBanner(
            message: session.notice!,
            onDismiss: session.clearNotice,
          ),
          const SizedBox(height: 14),
        ],
        if (_pendingPay != null) ...[
          _buildPayPanel(_pendingPay!),
          const SizedBox(height: 14),
        ] else if (session.pendingOrder != null) ...[
          _buildPendingOrderCard(session, session.pendingOrder!),
          const SizedBox(height: 14),
        ],
        if (session.subscription != null &&
            session.subscription!['status'] != 'none') ...[
          _buildCurrentPlanCard(session),
          const SizedBox(height: 14),
        ],
        if (hasNoPlan) ...[
          GlassCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(
                      Icons.workspace_premium_outlined,
                      color: DaBaiTuColors.secondary,
                      size: 22,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '当前无可用套餐',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: DaBaiTuColors.text,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                const Text(
                  '购买套餐后即可启动代理，节点默认自动选择。',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: DaBaiTuColors.muted,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 12),
                GradientButton(
                  label: '去购买',
                  height: 44,
                  icon: Icons.shopping_bag_outlined,
                  onPressed: widget.onOpenPlans,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],
        if (locationPlan != null) ...[
        GlassCard(
          padding: const EdgeInsets.all(16),
          borderColor: DaBaiTuColors.warning.withValues(alpha: 0.45),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0x22FFB547), Color(0x146D5EFC)],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.location_off_outlined,
                    color: DaBaiTuColors.warning,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          '自选位置未开通',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: DaBaiTuColors.text,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${monthlyPrice == null ? '¥5.00/月' : '${formatMoney(monthlyPrice)}/月'} · 可选国家/地区线路',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: DaBaiTuColors.warning,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedGlassButton(
                    label: _buyingLocation ? '创建中…' : '去购买',
                    onPressed:
                        (_buyingLocation ||
                            _pendingPay != null ||
                            locationPlan == null)
                        ? null
                        : () => _startLocationPurchase(locationPlan),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                '正常情况下节点会自动选择，无需手动切换；购买后可自行选择国家/地区线路。',
                style: TextStyle(
                  fontSize: 11.5,
                  color: DaBaiTuColors.muted,
                  height: 1.5,
                ),
              ),
              if (commissionBalance > 0) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Checkbox(
                      value: _useCommissionForLocation,
                      onChanged: _buyingLocation
                          ? null
                          : (value) => setState(
                              () => _useCommissionForLocation = value ?? false,
                            ),
                      activeColor: DaBaiTuColors.primary,
                      side: const BorderSide(color: DaBaiTuColors.muted),
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      visualDensity: VisualDensity.compact,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: GestureDetector(
                        onTap: _buyingLocation
                            ? null
                            : () => setState(
                                () => _useCommissionForLocation =
                                    !_useCommissionForLocation,
                              ),
                        child: Text(
                          '使用推广佣金抵扣（可用 ${formatMoney(commissionBalance)}）',
                          style: const TextStyle(
                            fontSize: 12,
                            color: DaBaiTuColors.text,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        ],
        ],
      ),
    );
  }

  Widget _buildCurrentPlanCard(DaBaiTuSession session) {
    final subscription = session.subscription;
    if (subscription == null || subscription['status'] == 'none') {
      return const SizedBox.shrink();
    }
    final status = subscription['status'] as String? ?? 'none';
    final statusLabel = switch (status) {
      'active' => '生效中',
      'pending_pool' => '等待分配',
      'exhausted' => '流量已用尽',
      'expired' => '已到期',
      _ => status,
    };
    final plan = subscription['plan'];
    final planName =
        (plan is Map ? plan['name'] as String? : null) ?? session.planName ?? '当前套餐';
    final quota = session.quotaBytes;
    final used = session.usedBytes;
    final remaining = session.remainingBytes ?? (quota - used).clamp(0, quota);
    final ratio = quota > 0 ? (used / quota).clamp(0.0, 1.0).toDouble() : 0.0;
    final target = _renewTarget(session);
    final renewPlan = target == null ? null : _planOfId(session, target['plan_id']);
    final cycles = renewPlan == null
        ? const <Map<String, dynamic>>[]
        : _cyclesOf(renewPlan);
    final cycleKeys = [
      for (final cycle in cycles)
        if (cycle['key'] is String) cycle['key'] as String,
    ];
    final renewKey = cycleKeys.contains(_renewCycle)
        ? _renewCycle
        : (cycleKeys.isEmpty ? null : cycleKeys.first);
    final canRenew =
        target != null && renewPlan != null && renewKey != null && _cyclePrice(renewPlan, renewKey) != null;
    final statusColor = status == 'active'
        ? DaBaiTuColors.success
        : DaBaiTuColors.warning;
    final orderStatus = target?['status'] as String?;
    final orderCycle =
        (target?['billing_cycle'] as String? ?? 'monthly').trim().toLowerCase();
    final canChangePlan =
        target != null &&
        renewPlan != null &&
        (renewPlan['plan_type'] ?? 'standard') == 'standard' &&
        (orderStatus == 'active' || orderStatus == 'exhausted');
    final oldQuota = (renewPlan?['quota_bytes'] as num?)?.toInt() ?? 0;
    final oldCyclePrice = renewPlan == null
        ? null
        : _cyclePrice(renewPlan, orderCycle);
    final commissionBalance =
        (session.referral?['balance_cents'] as num?)?.toInt() ?? 0;
    final upgrades = <(Map<String, dynamic>, int)>[];
    final downgrades = <Map<String, dynamic>>[];
    if (canChangePlan &&
        renewPlan != null &&
        oldCyclePrice != null &&
        oldQuota > 0) {
      for (final p in session.plans) {
        if ((p['plan_type'] ?? 'standard') != 'standard') continue;
        if (p['id'] == renewPlan['id']) continue;
        final price = _cyclePrice(p, orderCycle);
        if (price == null) continue;
        final quota = (p['quota_bytes'] as num?)?.toInt() ?? 0;
        if (quota > oldQuota) {
          final diff = price - oldCyclePrice;
          if (diff > 0) upgrades.add((p, diff));
        } else if (quota > 0 && quota < oldQuota) {
          downgrades.add(p);
        }
      }
      upgrades.sort(
        (a, b) => ((a.$1['quota_bytes'] as num?)?.toInt() ?? 0).compareTo(
          (b.$1['quota_bytes'] as num?)?.toInt() ?? 0,
        ),
      );
      downgrades.sort(
        (a, b) => ((b['quota_bytes'] as num?)?.toInt() ?? 0).compareTo(
          (a['quota_bytes'] as num?)?.toInt() ?? 0,
        ),
      );
    }
    return GlassCard(
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0x336D5EFC), Color(0x1A4AA8FF)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.workspace_premium_rounded,
                color: DaBaiTuColors.warning,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  planName,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: DaBaiTuColors.text,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  color: statusColor.withValues(alpha: 0.18),
                ),
                child: Text(
                  statusLabel,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 8,
              backgroundColor: const Color(0x1FFFFFFF),
              valueColor: AlwaysStoppedAnimation(
                ratio > 0.9 ? DaBaiTuColors.danger : DaBaiTuColors.secondary,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                '已用 ${formatBytes(used)}',
                style: const TextStyle(fontSize: 12, color: DaBaiTuColors.muted),
              ),
              const Spacer(),
              Text(
                '剩余 ${formatBytes(remaining)}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: DaBaiTuColors.secondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '到期时间：${formatDateTime(fromUnixSeconds(session.expiresAt))}'
            '${session.monthlyReset && session.resetAt != null ? ' · 下次流量重置：${formatDateTime(fromUnixSeconds(session.resetAt))}' : ''}',
            style: const TextStyle(fontSize: 12, color: DaBaiTuColors.muted),
          ),
          if (canRenew &&
              target != null &&
              renewPlan != null &&
              renewKey != null) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                for (final key in cycleKeys)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _renewCycle = key),
                      child: Container(
                        height: 34,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: key == renewKey
                              ? const Color(0x14FFFFFF)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(9),
                          border: Border.all(
                            color: key == renewKey
                                ? DaBaiTuColors.secondary.withValues(alpha: 0.6)
                                : const Color(0x1FFFFFFF),
                          ),
                        ),
                        child: Text(
                          _cycleLabels[key] ?? key,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: key == renewKey
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: key == renewKey
                                ? DaBaiTuColors.text
                                : DaBaiTuColors.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            if (commissionBalance > 0) ...[
              Row(
                children: [
                  Checkbox(
                    value: _useCommissionForRenew,
                    onChanged: _renewingCurrent
                        ? null
                        : (value) => setState(
                            () => _useCommissionForRenew = value ?? false,
                          ),
                    activeColor: DaBaiTuColors.primary,
                    side: const BorderSide(color: DaBaiTuColors.muted),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: GestureDetector(
                      onTap: _renewingCurrent
                          ? null
                          : () => setState(
                              () => _useCommissionForRenew =
                                  !_useCommissionForRenew,
                            ),
                      child: Text(
                        '使用推广佣金抵扣（可用 ${formatMoney(commissionBalance)}）',
                        style: const TextStyle(
                          fontSize: 12,
                          color: DaBaiTuColors.text,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ],
            SizedBox(
              width: double.infinity,
              child: OutlinedGlassButton(
                label:
                    '续费当前套餐（${_cycleLabels[renewKey] ?? renewKey} ${formatMoney(_cyclePrice(renewPlan, renewKey))}）',
                icon: Icons.replay_rounded,
                onPressed: _renewingCurrent
                    ? null
                    : () => _renewCurrent(
                        target,
                        renewPlan,
                        renewKey,
                        useCommission:
                            _useCommissionForRenew && commissionBalance > 0,
                      ),
              ),
            ),
          ],
          if (upgrades.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Divider(height: 1, color: Color(0x1FFFFFFF)),
            const SizedBox(height: 12),
            const Text(
              '升级套餐',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: DaBaiTuColors.text,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              '升级后到期时间不变，当月流量补足到新套餐标准，只需补差价',
              style: TextStyle(
                fontSize: 11.5,
                color: DaBaiTuColors.muted,
                height: 1.4,
              ),
            ),
            if (commissionBalance > 0) ...[
              const SizedBox(height: 6),
              Row(
                children: [
                  Checkbox(
                    value: _useCommissionForUpgrade,
                    onChanged: _changingPlan
                        ? null
                        : (value) => setState(
                            () => _useCommissionForUpgrade = value ?? false,
                          ),
                    activeColor: DaBaiTuColors.primary,
                    side: const BorderSide(color: DaBaiTuColors.muted),
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: GestureDetector(
                      onTap: _changingPlan
                          ? null
                          : () => setState(
                              () => _useCommissionForUpgrade =
                                  !_useCommissionForUpgrade,
                            ),
                      child: Text(
                        '使用推广佣金抵扣（可用 ${formatMoney(commissionBalance)}）',
                        style: const TextStyle(
                          fontSize: 12,
                          color: DaBaiTuColors.text,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            for (final (planItem, diff) in upgrades)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '升级至 ${planItem['name']}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: DaBaiTuColors.text,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            () {
                              if (_useCommissionForUpgrade &&
                                  commissionBalance > 0) {
                                final discount = commissionBalance < diff
                                    ? commissionBalance
                                    : diff;
                                return '补差价 ${formatMoney(diff)} · 佣金抵扣后应付 ${formatMoney(diff - discount)}';
                              }
                              return '补差价 ${formatMoney(diff)}';
                            }(),
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: DaBaiTuColors.muted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedGlassButton(
                      label: '升级',
                      onPressed: _changingPlan
                          ? null
                          : () => _upgradePlan(target!, planItem, diff),
                    ),
                  ],
                ),
              ),
          ],
          if (downgrades.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Divider(height: 1, color: Color(0x1FFFFFFF)),
            const SizedBox(height: 12),
            const Text(
              '降级套餐',
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: DaBaiTuColors.text,
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              '降级后到期时间不变，当月流量调整为更低套餐标准，已用流量不退还，不退款',
              style: TextStyle(
                fontSize: 11.5,
                color: DaBaiTuColors.muted,
                height: 1.4,
              ),
            ),
            for (final planItem in downgrades)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '降级至 ${planItem['name']}',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: DaBaiTuColors.text,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedGlassButton(
                      label: '降级',
                      onPressed: _changingPlan
                          ? null
                          : () => _downgradePlan(target!, planItem),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildLocationStatusCard(
    DaBaiTuSession session,
    Map<String, dynamic> plan,
  ) {
    final enabled = session.locationEnabled;
    final name = plan['name'] as String? ?? '自选位置';
    final cycle = _locationCycle(plan);
    final price = _cyclePrice(plan, cycle);
    final expiresAt = fromUnixSeconds(session.locationExpiresAt);
    final priceText = price == null ? '' : '${formatMoney(price)}/月';
    final statusText = enabled
        ? (expiresAt == null
              ? '已生效'
              : '有效期至 ${formatDateTime(expiresAt)}')
        : '未开通';
    final commissionBalance =
        (session.referral?['balance_cents'] as num?)?.toInt() ?? 0;
    return GlassCard(
      padding: const EdgeInsets.all(16),
      borderColor: (enabled ? DaBaiTuColors.success : DaBaiTuColors.warning)
          .withValues(alpha: 0.45),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: enabled
            ? const [Color(0x223DDC97), Color(0x146D5EFC)]
            : const [Color(0x22FFB547), Color(0x146D5EFC)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                enabled ? Icons.location_on_rounded : Icons.location_off_outlined,
                color: enabled ? DaBaiTuColors.success : DaBaiTuColors.warning,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: DaBaiTuColors.text,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      [name, priceText, statusText]
                          .where((e) => e.isNotEmpty)
                          .join(' · '),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: enabled
                            ? DaBaiTuColors.success
                            : DaBaiTuColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedGlassButton(
                label: enabled ? '续费' : '开通',
                onPressed:
                    (_buyingLocation ||
                        _pendingPay != null ||
                        _locationCycle(plan) == null ||
                        _cyclePrice(plan, _locationCycle(plan)) == null)
                    ? null
                    : () => _startLocationPurchase(plan),
              ),
            ],
          ),
          if (commissionBalance > 0) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                Checkbox(
                  value: _useCommissionForLocation,
                  onChanged: _buyingLocation
                      ? null
                      : (value) => setState(
                          () => _useCommissionForLocation = value ?? false,
                        ),
                  activeColor: DaBaiTuColors.primary,
                  side: const BorderSide(color: DaBaiTuColors.muted),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: GestureDetector(
                    onTap: _buyingLocation
                        ? null
                        : () => setState(
                            () => _useCommissionForLocation =
                                !_useCommissionForLocation,
                          ),
                    child: Text(
                      '使用推广佣金抵扣（可用 ${formatMoney(commissionBalance)}）',
                      style: const TextStyle(
                        fontSize: 12,
                        color: DaBaiTuColors.text,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPayPanel(_LocationPendingPay pay) {
    final isDesktop = !_isMobilePlatform;
    return GlassCard(
      borderColor: DaBaiTuColors.secondary.withValues(alpha: 0.5),
      gradient: const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0x334AA8FF), Color(0x1A6D5EFC)],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.qr_code_2_rounded,
                color: DaBaiTuColors.secondary,
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '订单支付 ${pay.planName} ${formatMoney(pay.amountCents)}',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: DaBaiTuColors.text,
                  ),
                ),
              ),
              Text(
                _remainingSeconds > 0 ? '剩余 ${_countdownText()}' : '已超时',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: _remainingSeconds <= 60
                      ? DaBaiTuColors.danger
                      : DaBaiTuColors.warning,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '订单号：${pay.orderNo}',
            style: const TextStyle(fontSize: 11, color: DaBaiTuColors.muted),
          ),
          const SizedBox(height: 4),
          Text(
            pay.discountCents > 0
                ? '订单原价 ${formatMoney(pay.amountCents + pay.discountCents)} · 佣金抵扣 ${formatMoney(pay.discountCents)} · 实付 ${formatMoney(pay.amountCents)}'
                : '实付金额 ${formatMoney(pay.amountCents)}',
            style: const TextStyle(fontSize: 11, color: DaBaiTuColors.muted),
          ),
          const SizedBox(height: 14),
          if (_payError != null) ...[
            NoticeBanner(message: _payError!, isError: true),
            const SizedBox(height: 12),
          ],
          if (isDesktop) ...[
            Center(child: QrCodeView(data: _payScanUrl(pay), size: 220)),
            const SizedBox(height: 10),
            const Center(
              child: Text(
                '请使用微信或支付宝扫码支付',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: DaBaiTuColors.text,
                ),
              ),
            ),
            const SizedBox(height: 4),
            const Center(
              child: Text(
                '支持：支付宝 · 微信支付',
                style: TextStyle(fontSize: 11.5, color: DaBaiTuColors.muted),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedGlassButton(
                    label: '取消订单',
                    color: DaBaiTuColors.danger,
                    onPressed: _cancelPending,
                  ),
                ),
                const SizedBox(width: 10),
                OutlinedGlassButton(label: '关闭', onPressed: _closePayment),
              ],
            ),
          ] else ...[
            if (_showWechatQr && _wechatQrUrl != null) ...[
              Center(child: QrCodeView(data: _wechatQrUrl!, size: 210)),
              const SizedBox(height: 10),
              const Center(
                child: Text(
                  '请使用微信扫一扫支付',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: DaBaiTuColors.text,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              const Center(
                child: Text(
                  '也可截图后在微信「扫一扫 → 相册」中识别',
                  style: TextStyle(fontSize: 11.5, color: DaBaiTuColors.muted),
                ),
              ),
              const SizedBox(height: 14),
            ],
            Row(
              children: [
                Expanded(
                  child: GradientButton(
                    label: '支付宝',
                    height: 44,
                    loading: _startingPay,
                    icon: Icons.account_balance_wallet_outlined,
                    onPressed: _startingPay || _remainingSeconds <= 0
                        ? null
                        : () => _launchPay('alipay'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GradientButton(
                    label: '微信支付',
                    height: 44,
                    loading: _startingPay,
                    icon: Icons.chat_bubble_outline_rounded,
                    onPressed: _startingPay || _remainingSeconds <= 0
                        ? null
                        : () => _launchPay('wechat'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              _showWechatQr
                  ? '使用微信扫码完成付款后会自动检测结果'
                  : (_payLaunched
                        ? '已调起支付应用，完成付款后会自动检测结果'
                        : '点击上方按钮调起微信 / 支付宝完成付款'),
              style: const TextStyle(fontSize: 11.5, color: DaBaiTuColors.muted),
            ),
            if (_payLaunched && !_showWechatQr) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedGlassButton(
                      label: '重新调起支付',
                      icon: Icons.open_in_new_rounded,
                      onPressed: _startingPay
                          ? null
                          : () => _launchPay(_lastChannel),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedGlassButton(label: '关闭', onPressed: _closePayment),
                ],
              ),
            ] else ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedGlassButton(
                      label: '取消订单',
                      color: DaBaiTuColors.danger,
                      onPressed: _cancelPending,
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedGlassButton(label: '关闭', onPressed: _closePayment),
                ],
              ),
            ],
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final groups = ref.watch(groupsProvider);
    final profile = ref.watch(currentProfileProvider);
    final session = DaBaiTuSession.instance;
    final group = _pickGroup(groups);
    final nodes = group == null ? <Proxy>[] : _nodesOf(group);
    final grouped = _groupByRegion(nodes);
    final selected = group == null
        ? ''
        : (profile?.selectedMap[group.name] ?? group.now ?? '');
    final selectedRegion = selected.isEmpty ? '' : _regionOf(selected);
    // 地区列表优先使用服务端返回的全部可用地区，切换后由服务端按地区重新下发节点
    final hasAuto = group?.all.any((proxy) => proxy.name == '自动选择') ?? false;
    return DaBaiTuBackground(
      child: SafeArea(
        bottom: false,
        child: AnimatedBuilder(
          animation: session,
          builder: (context, _) {
            _cleanupStalePayment(session);
            if (!session.locationEnabled) {
              return _buildLocked(context, session);
            }
            final locationPlan = _locationPlanOf(session);
            final supportedRaw = session.subscription?['supported_regions'];
            final regionNames = supportedRaw is List && supportedRaw.isNotEmpty
                ? [
                    for (final item in supportedRaw)
                      if (item is String && item.isNotEmpty) item,
                  ]
                : (grouped.keys.toList()..sort((a, b) {
                    if (a == '其他') return 1;
                    if (b == '其他') return -1;
                    return grouped[b]!.length.compareTo(grouped[a]!.length);
                  }));
            return DaBaiTuPage(
              child: ListView(
                padding: daBaiTuPagePadding(context),
                children: [
                  const Text(
                    '我的套餐',
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: DaBaiTuColors.text,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  selected.isEmpty ? '选择国家/地区后立即生效' : '当前线路：$selected',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: DaBaiTuColors.muted,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '自选位置已开通${session.locationRegion != null ? ' · 已选地区：${session.locationRegion}' : ' · 默认自动选择'}'
                  '${session.locationExpiresAt != null ? ' · 到期 ${formatDateTime(fromUnixSeconds(session.locationExpiresAt))}' : ''}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: DaBaiTuColors.secondary,
                  ),
                ),
                const SizedBox(height: 14),
                if (_pendingPay != null) ...[
                  _buildPayPanel(_pendingPay!),
                  const SizedBox(height: 14),
                ] else if (session.pendingOrder != null) ...[
                  _buildPendingOrderCard(session, session.pendingOrder!),
                  const SizedBox(height: 14),
                ],
                if (session.subscription != null &&
                    session.subscription!['status'] != 'none') ...[
                  _buildCurrentPlanCard(session),
                  const SizedBox(height: 14),
                ],
                if (locationPlan != null) ...[
                  _buildLocationStatusCard(session, locationPlan),
                  const SizedBox(height: 14),
                ],
                const SizedBox(height: 4),
                if (session.notice != null) ...[
                  NoticeBanner(
                    message: session.notice!,
                    onDismiss: session.clearNotice,
                  ),
                  const SizedBox(height: 14),
                ],
                if (!session.isUsable) ...[
                  const NoticeBanner(
                    message: '当前没有生效中的套餐，购买后即可选择地区线路',
                    isError: true,
                  ),
                  const SizedBox(height: 14),
                ],
                if (group == null || nodes.isEmpty)
                  GlassCard(
                    child: Column(
                      children: [
                        const Icon(
                          Icons.public_off_outlined,
                          size: 44,
                          color: DaBaiTuColors.muted,
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          '暂无可选线路',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: DaBaiTuColors.text,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          '购买套餐并成功同步订阅后，这里会显示所有可用地区。',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: DaBaiTuColors.muted,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 14),
                        OutlinedGlassButton(
                          label: '刷新线路',
                          icon: Icons.refresh_rounded,
                          onPressed: () => session.refreshSubscription(),
                        ),
                      ],
                    ),
                  )
                else ...[
                  if (hasAuto)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: GlassCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 12,
                        ),
                        borderColor:
                            selected == '自动选择' && session.locationRegion == null
                            ? DaBaiTuColors.secondary.withValues(alpha: 0.7)
                            : null,
                        onTap: (_selecting || _changingRegion)
                            ? null
                            : () => _applyRegion(group, null),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.auto_awesome_rounded,
                              color: DaBaiTuColors.secondary,
                              size: 20,
                            ),
                            const SizedBox(width: 12),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '自动选择',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: DaBaiTuColors.text,
                                    ),
                                  ),
                                  SizedBox(height: 2),
                                  Text(
                                    '自动选择延迟最低的节点',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      color: DaBaiTuColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (selected == '自动选择')
                              const Icon(
                                Icons.check_circle_rounded,
                                color: DaBaiTuColors.secondary,
                                size: 20,
                              ),
                          ],
                        ),
                      ),
                    ),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: regionNames.length,
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 180,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: 2.2,
                        ),
                    itemBuilder: (context, index) {
                      final region = regionNames[index];
                      final regionNodes = grouped[region] ?? const <Proxy>[];
                      final isSelected =
                          region == selectedRegion ||
                          session.locationRegion == region;
                      return GlassCard(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        radius: 18,
                        borderColor: isSelected
                            ? DaBaiTuColors.secondary.withValues(alpha: 0.8)
                            : null,
                        gradient: isSelected
                            ? const LinearGradient(
                                colors: [Color(0x334AA8FF), Color(0x1A6D5EFC)],
                              )
                            : null,
                        onTap: () {
                          final same =
                              session.locationRegion == region &&
                              region == selectedRegion;
                          if (!same) {
                            _applyRegion(group, region);
                          }
                          setState(() {
                            _expandedRegion = _expandedRegion == region
                                ? null
                                : region;
                          });
                        },
                        child: Row(
                          children: [
                            Text(
                              _emojiOf(region),
                              style: const TextStyle(fontSize: 24),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    region,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w700,
                                      color: DaBaiTuColors.text,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    regionNodes.isNotEmpty
                                        ? '${regionNodes.length} 个节点'
                                        : '点击切换地区',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: DaBaiTuColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (isSelected)
                              const Icon(
                                Icons.check_circle_rounded,
                                size: 18,
                                color: DaBaiTuColors.secondary,
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                  if (_expandedRegion != null &&
                      grouped[_expandedRegion!] != null) ...[
                    const SizedBox(height: 16),
                    GlassCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                '${_emojiOf(_expandedRegion!)} $_expandedRegion 节点',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: DaBaiTuColors.text,
                                ),
                              ),
                              const Spacer(),
                              GestureDetector(
                                onTap: () => setState(() {
                                  _expandedRegion = null;
                                }),
                                child: const Icon(
                                  Icons.close_rounded,
                                  size: 18,
                                  color: DaBaiTuColors.muted,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              for (final node in grouped[_expandedRegion!]!)
                                _NodeChip(
                                  name: node.name,
                                  selected: node.name == selected,
                                  onTap: _selecting
                                      ? null
                                      : () => _select(group, node.name),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _NodeChip extends StatelessWidget {
  const _NodeChip({
    required this.name,
    required this.selected,
    required this.onTap,
  });

  final String name;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: selected
              ? DaBaiTuColors.secondary.withValues(alpha: 0.22)
              : const Color(0x12FFFFFF),
          border: Border.all(
            color: selected
                ? DaBaiTuColors.secondary.withValues(alpha: 0.8)
                : const Color(0x1FFFFFFF),
          ),
        ),
        child: Text(
          name,
          style: TextStyle(
            fontSize: 12.5,
            color: selected ? DaBaiTuColors.text : DaBaiTuColors.muted,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}
