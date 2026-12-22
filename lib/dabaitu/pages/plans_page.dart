import 'dart:async';
import 'dart:io';

import 'package:collection/collection.dart';
import 'package:dabaitu_clash/dabaitu/api.dart';
import 'package:dabaitu_clash/dabaitu/session.dart';
import 'package:dabaitu_clash/dabaitu/theme.dart';
import 'package:dabaitu_clash/dabaitu/widgets.dart';
import 'package:dabaitu_clash/ui/qr_code.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

const _cycleLabels = {'monthly': '月付', 'quarterly': '季付', 'yearly': '年付'};

class _PendingPay {
  _PendingPay({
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

class PlansPage extends StatefulWidget {
  const PlansPage({super.key});

  @override
  State<PlansPage> createState() => _PlansPageState();
}

class _PlansPageState extends State<PlansPage> {
  final _session = DaBaiTuSession.instance;

  String _renewCycle = 'monthly';
  final Map<int, String> _planCycles = {};
  int? _busyPlanId;
  bool _renewing = false;
  bool _startingPay = false;
  bool _useCommission = false;
  _PendingPay? _pendingPay;
  int? _payPanelToken;
  String? _payError;
  bool _payLaunched = false;
  bool _showWechatQr = false;
  String? _wechatQrUrl;
  String _lastChannel = 'wechat';
  Timer? _pollTimer;
  Timer? _countdownTimer;
  int _remainingSeconds = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _session.loadPlans();
      _session.loadOrders();
      _session.refreshSubscription().catchError((_) {});
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    super.dispose();
  }

  String _errorText(Object error) {
    if (error is DaBaiTuApiException) return error.message;
    return '操作失败，请稍后重试';
  }

  List<Map<String, dynamic>> _cyclesOf(Map<String, dynamic>? plan) {
    if (plan == null) return const [];
    final cycles = plan['cycles'];
    if (cycles is List) {
      return [
        for (final item in cycles)
          if (item is Map) item.cast<String, dynamic>(),
      ];
    }
    return const [];
  }

  String? _selectedCycleOf(Map<String, dynamic>? plan) {
    if (plan == null) return null;
    final cycles = _cyclesOf(plan);
    final keys = <String>[
      for (final cycle in cycles)
        if (cycle['key'] is String) cycle['key'] as String,
    ];
    if (keys.isEmpty) return null;
    final planId = (plan['id'] as num?)?.toInt();
    final selected = planId == null ? null : _planCycles[planId];
    if (selected != null && keys.contains(selected)) return selected;
    return keys.first;
  }

  Map<String, dynamic>? _planOf(Map<String, dynamic>? order) {
    if (order == null) return null;
    final planId = order['plan_id'];
    return _session.plans.firstWhereOrNull((plan) => plan['id'] == planId);
  }

  String? _locationCycle(Map<String, dynamic> plan) {
    final cycles = _cyclesOf(plan);
    if (cycles.any((cycle) => cycle['key'] == 'monthly')) return 'monthly';
    final first = cycles.firstOrNull;
    if (first != null) return first['key'] as String?;
    if (plan['monthly_price_cents'] != null) return 'monthly';
    return null;
  }

  Map<String, dynamic>? _renewTarget() {
    final active = _session.activeOrder;
    if (active != null) return active;
    return _session.orders.firstWhereOrNull((order) {
      final status = order['status'];
      if (status != 'active' && status != 'exhausted' && status != 'expired') {
        return false;
      }
      final plan = _planOf(order);
      return plan != null && (plan['plan_type'] ?? 'standard') == 'standard';
    });
  }

  int? _cyclePrice(Map<String, dynamic> plan, String cycle) {
    final cycleInfo = _cyclesOf(plan)
        .firstWhereOrNull((item) => item['key'] == cycle);
    return (cycleInfo?['price_cents'] as num?)?.toInt();
  }

  Future<void> _refreshAll() async {
    await _session.refreshSubscription().catchError((_) {});
    await _session.loadOrders();
    await _session.loadPlans();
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

  Future<void> _purchase(Map<String, dynamic> plan, {String? cycleKey}) async {
    if (_busyPlanId != null || _session.busy) return;
    final planId = (plan['id'] as num?)?.toInt();
    if (planId == null) return;
    final planType = plan['plan_type'] as String? ?? 'standard';
    final isTrial = planType == 'trial';
    final isLocation = planType == 'location';
    final chosenCycle =
        cycleKey ??
        (isLocation
            ? _locationCycle(plan)
            : (_cyclesOf(plan).firstOrNull?['key'] as String?));
    if (!isTrial &&
        (chosenCycle == null || _cyclePrice(plan, chosenCycle) == null)) {
      _session.showNotice('该套餐不支持所选周期，请切换其他周期');
      return;
    }
    final price = isTrial
        ? (plan['price_cents'] as num?)?.toInt() ?? 0
        : _cyclePrice(plan, chosenCycle!) ?? 0;
    final commissionBalance =
        (_session.referral?['balance_cents'] as num?)?.toInt() ?? 0;
    final useCommission = _useCommission && commissionBalance > 0;
    final discount = useCommission
        ? (commissionBalance < price ? commissionBalance : price)
        : 0;
    final cycleLabel = isTrial ? '体验套餐' : (_cycleLabels[chosenCycle] ?? chosenCycle);
    final ok = await _confirmAction(
      '确认购买套餐',
      '确认购买「${plan['name']}」${isTrial ? '' : '（$cycleLabel）'}？'
          '${useCommission ? '\n将优先使用推广佣金抵扣 ${formatMoney(discount)}，实付 ${formatMoney(price - discount)}。' : '\n金额 ${formatMoney(price)}。'}',
    );
    if (!ok || !mounted) return;
    setState(() {
      _busyPlanId = planId;
      _payError = null;
    });
    _session.clearNotice();
    try {
      final order = await _session.api.createOrder(
        planId: planId,
        billingCycle: isTrial ? null : chosenCycle,
        useCommission: useCommission,
      );
      final status = order['status'] as String?;
      if (status == 'active' || status == 'completed' || status == 'created') {
        await _session.refreshAll();
        _session.showNotice(isLocation ? '开通成功，自选位置已生效' : '购买成功，套餐已生效');
        return;
      }
      await _openPayment(order);
    } catch (error) {
      _session.showNotice(_errorText(error));
    } finally {
      if (mounted) setState(() => _busyPlanId = null);
    }
  }

  Future<void> _renew(Map<String, dynamic> order, {String? cycleKey}) async {
    if (_renewing) return;
    final orderId = (order['id'] as num?)?.toInt();
    if (orderId == null) return;
    final plan = _planOf(order);
    final chosenCycle = cycleKey ?? _renewCycle;
    if (plan == null || _cyclePrice(plan, chosenCycle) == null) {
      _session.showNotice('当前套餐不支持所选续费周期');
      return;
    }
    setState(() {
      _renewing = true;
      _payError = null;
    });
    _session.clearNotice();
    try {
      final newOrder = await _session.api.renewOrder(
        orderId: orderId,
        billingCycle: chosenCycle,
      );
      final status = newOrder['status'] as String?;
      if (status == 'active' || status == 'completed' || status == 'created') {
        await _session.refreshAll();
        _session.showNotice('续费成功，套餐已顺延');
        return;
      }
      await _openPayment(newOrder);
    } catch (error) {
      _session.showNotice(_errorText(error));
    } finally {
      if (mounted) setState(() => _renewing = false);
    }
  }

  Future<void> _openPayment(Map<String, dynamic> order) async {
    final orderId = (order['id'] as num?)?.toInt();
    if (orderId == null) return;
    final payment = await _session.api.createPayment(orderId);
    final orderNo = (payment['order_no'] ?? order['order_no'] ?? '').toString();
    final payToken = (payment['pay_token'] ?? '').toString();
    if (orderNo.isEmpty || payToken.isEmpty) {
      throw const DaBaiTuApiException('创建支付订单失败，请稍后重试');
    }
    await _session.loadOrders();
    final deadline = (order['pay_expires_at'] as num?)?.toInt();
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final remain = deadline == null
        ? 600
        : (deadline - now).clamp(1, 3600).toInt();
    if (!mounted) return;
    final panelToken = _session.beginPayPanel();
    setState(() {
      _pendingPay = _PendingPay(
        orderId: orderId,
        orderNo: orderNo,
        payToken: payToken,
        amountCents: (order['amount_cents'] as num?)?.toInt() ?? 0,
        discountCents: (order['discount_cents'] as num?)?.toInt() ?? 0,
        planName: (order['plan_name'] as String?) ?? '',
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
    try {
      final result = await _session.api.paymentOrder(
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
        _session.endPayPanel(panelToken);
        await _session.refreshSubscription().catchError((_) {});
        await _session.loadOrders();
        _session.showNotice('支付成功，套餐已生效');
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

  bool get _isMobilePlatform => Platform.isAndroid || Platform.isIOS;

  String _payScanUrl(_PendingPay pay) {
    final base = dabaituApiBase.endsWith('/')
        ? dabaituApiBase.substring(0, dabaituApiBase.length - 1)
        : dabaituApiBase;
    return '$base/api/v1/payments/scan/${Uri.encodeComponent(pay.orderNo)}?t=${Uri.encodeComponent(pay.payToken)}';
  }

  Future<void> _launchPay(String channel) async {
    final pay = _pendingPay;
    if (pay == null || _startingPay) return;
    // 乐刷简易支付的微信链接依赖微信内置浏览器（UA/OAuth），外部浏览器打开是空白页；
    // 手机端微信支付直接生成乐刷支付链接二维码，微信扫一扫后可直接在微信内完成支付。
    if (_isMobilePlatform && channel == 'wechat') {
      setState(() {
        _startingPay = true;
        _payError = null;
        _showWechatQr = false;
        _wechatQrUrl = null;
        _lastChannel = channel;
      });
      try {
        final result = await _session.api.startPayment(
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
      final result = await _session.api.startPayment(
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
    final panelToken = _payPanelToken;
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    try {
      await _session.api.cancelOrder(pay.orderId);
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
    _session.endPayPanel(panelToken);
    await _session.loadOrders();
  }

  Future<void> _closePayment() async {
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
    _session.endPayPanel(panelToken);
    await _session.loadOrders();
  }

  Future<void> _cancelOrder(Map<String, dynamic> order) async {
    final orderId = (order['id'] as num?)?.toInt();
    if (orderId == null) return;
    try {
      await _session.api.cancelOrder(orderId);
      _session.closeActivePayPanel();
      await _session.loadOrders();
      _session.showNotice('已取消待支付订单');
    } catch (error) {
      _session.showNotice(_errorText(error));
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

  Future<void> _resumeOrder(Map<String, dynamic> order) async {
    try {
      await _openPayment(order);
    } catch (error) {
      _session.showNotice(_errorText(error));
    }
  }

  String _countdownText() {
    final m = _remainingSeconds ~/ 60;
    final s = _remainingSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return DaBaiTuBackground(
      child: SafeArea(
        bottom: false,
        child: AnimatedBuilder(
          animation: _session,
          builder: (context, _) {
            _cleanupStalePayment(_session);
            final commissionBalance =
                (_session.referral?['balance_cents'] as num?)?.toInt() ?? 0;
            final pendingOrder = _session.pendingOrder;
            final pendingDiscount =
                (pendingOrder?['discount_cents'] as num?)?.toInt() ?? 0;
            final purchasePlans = _session.plans
                .where((plan) {
                  final type = plan['plan_type'] ?? 'standard';
                  return type == 'standard' || type == 'trial';
                })
                .toList();
            return RefreshIndicator(
              color: DaBaiTuColors.secondary,
              backgroundColor: DaBaiTuColors.surface,
              onRefresh: _refreshAll,
              child: DaBaiTuPage(
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: daBaiTuPagePadding(context),
                  children: [
                  const Text(
                    '购买套餐',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: DaBaiTuColors.text,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    '选择适合你的流量套餐，支付成功后自动生效',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: DaBaiTuColors.muted,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (commissionBalance > 0) ...[
                    GlassCard(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Checkbox(
                            value: _useCommission,
                            onChanged: (value) => setState(
                              () => _useCommission = value ?? false,
                            ),
                            activeColor: DaBaiTuColors.primary,
                            side: const BorderSide(
                              color: DaBaiTuColors.muted,
                            ),
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            visualDensity: VisualDensity.compact,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setState(
                                () => _useCommission = !_useCommission,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '使用推广佣金抵扣（可用 ${formatMoney(commissionBalance)}）',
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: DaBaiTuColors.text,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  const Text(
                                    '购买套餐、续费、升级可用；降级不退款',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: DaBaiTuColors.muted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (_session.notice != null) ...[
                    NoticeBanner(
                      message: _session.notice!,
                      onDismiss: _session.clearNotice,
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (_pendingPay != null) ...[
                    _buildPaymentPanel(_pendingPay!),
                    const SizedBox(height: 16),
                  ],
                  if (pendingOrder != null && _pendingPay == null) ...[
                    GlassCard(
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
                                  '有待支付订单：${pendingOrder['plan_name'] ?? ''} ${formatMoney((pendingOrder['amount_cents'] as num?) ?? 0)}'
                                  '${pendingDiscount > 0 ? '（佣金抵扣 ${formatMoney(pendingDiscount)}）' : ''}',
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
                                  onPressed: () => _resumeOrder(pendingOrder),
                                ),
                              ),
                              const SizedBox(width: 10),
                              OutlinedGlassButton(
                                label: '取消订单',
                                color: DaBaiTuColors.danger,
                                onPressed: () => _cancelOrder(pendingOrder),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  const SizedBox(height: 6),
                  if (_session.plans.isEmpty)
                    const GlassCard(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 10),
                        child: Center(
                          child: Text(
                            '暂无可用套餐，请稍后下拉刷新',
                            style: TextStyle(
                              color: DaBaiTuColors.muted,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    ),
                  _buildPlanGrid(purchasePlans),
                ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildCycleTabs({
    required List<String> keys,
    required String selected,
    required ValueChanged<String> onChanged,
    bool dense = false,
  }) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0x1FFFFFFF))),
      ),
      child: Row(
        children: [
          for (final key in keys)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onChanged(key),
                child: Container(
                  height: dense ? 32 : 38,
                  decoration: BoxDecoration(
                    color: key == selected
                        ? const Color(0x14FFFFFF)
                        : Colors.transparent,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(10),
                    ),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Center(
                        child: Text(
                          _cycleLabels[key] ?? key,
                          style: TextStyle(
                            fontSize: dense ? 11.5 : 13,
                            fontWeight: key == selected
                                ? FontWeight.w700
                                : FontWeight.w600,
                            color: key == selected
                                ? DaBaiTuColors.text
                                : DaBaiTuColors.muted,
                          ),
                        ),
                      ),
                      if (key == selected)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0,
                          child: Center(
                            child: Container(
                              width: dense ? 16 : 22,
                              height: 2.5,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(2),
                                gradient: const LinearGradient(
                                  colors: [
                                    Color(0xFFB9A8FF),
                                    Color(0xFFE8DDFF),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPlanGrid(List<Map<String, dynamic>> plans) {
    if (plans.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        final mobile = _isMobilePlatform;
        final featured = mobile
            ? plans.where((plan) => plan['is_recommended'] == true).toList()
            : const <Map<String, dynamic>>[];
        final normal = mobile
            ? plans.where((plan) => plan['is_recommended'] != true).toList()
            : plans;
        final columns = constraints.maxWidth >= 760 ? 3 : 2;
        final gap = columns == 3 ? 14.0 : 10.0;
        final rows = <Widget>[];
        for (var i = 0; i < featured.length; i++) {
          rows.add(_buildPlanCard(featured[i], compact: true, featured: true));
          if (i < featured.length - 1 || normal.isNotEmpty) {
            rows.add(SizedBox(height: gap));
          }
        }
        for (var start = 0; start < normal.length; start += columns) {
          final end = start + columns < normal.length
              ? start + columns
              : normal.length;
          final slice = normal.sublist(start, end);
          rows.add(
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < columns; i++) ...[
                    if (i > 0) SizedBox(width: gap),
                    Expanded(
                      child: i < slice.length
                          ? _buildPlanCard(slice[i], compact: columns == 2)
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          );
          if (end < normal.length) {
            rows.add(SizedBox(height: gap));
          }
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: rows,
        );
      },
    );
  }

  Widget _buildCurrentPlanCard(
    Map<String, dynamic> subscription,
    Map<String, dynamic>? renewTarget,
    Map<String, dynamic>? renewPlan,
  ) {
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
        (plan is Map ? plan['name'] as String? : null) ??
        _session.planName ??
        '当前套餐';
    final quota = _session.quotaBytes;
    final used = _session.usedBytes;
    final remaining = _session.remainingBytes ?? (quota - used).clamp(0, quota);
    final ratio = quota > 0 ? (used / quota).clamp(0.0, 1.0).toDouble() : 0.0;
    final renewCycles = _cyclesOf(renewPlan);
    final canRenew =
        renewTarget != null && renewPlan != null && renewCycles.isNotEmpty;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: GlassCard(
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
                    color:
                        (status == 'active'
                                ? DaBaiTuColors.success
                                : DaBaiTuColors.warning)
                            .withValues(alpha: 0.18),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: status == 'active'
                          ? DaBaiTuColors.success
                          : DaBaiTuColors.warning,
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
                  style: const TextStyle(
                    fontSize: 12,
                    color: DaBaiTuColors.muted,
                  ),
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
              '到期时间：${formatDateTime(fromUnixSeconds(_session.expiresAt))}'
              '${_session.monthlyReset && _session.resetAt != null ? ' · 下次流量重置：${formatDateTime(fromUnixSeconds(_session.resetAt))}' : ''}',
              style: const TextStyle(fontSize: 12, color: DaBaiTuColors.muted),
            ),
            if (canRenew && renewTarget != null && renewPlan != null) ...[
              const SizedBox(height: 14),
              Builder(
                builder: (_) {
                  final renewKeys = [
                    for (final cycle in renewCycles)
                      if (cycle['key'] is String) cycle['key'] as String,
                  ];
                  final renewKey = renewKeys.contains(_renewCycle)
                      ? _renewCycle
                      : renewKeys.first;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildCycleTabs(
                        keys: renewKeys,
                        selected: renewKey,
                        onChanged: (key) => setState(() => _renewCycle = key),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedGlassButton(
                              label:
                                  '续费当前套餐（${_cycleLabels[renewKey] ?? renewKey} ${formatMoney(_cyclePrice(renewPlan, renewKey))}）',
                              icon: Icons.replay_rounded,
                              onPressed: _renewing
                                  ? null
                                  : () => _renew(
                                      renewTarget,
                                      cycleKey: renewKey,
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildPriceColumn(int? price, String label, bool compact) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          price == null ? '—' : formatMoney(price),
          style: TextStyle(
            fontSize: compact ? 17 : 22,
            fontWeight: FontWeight.w800,
            color: DaBaiTuColors.text,
          ),
        ),
        if (label.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: compact ? 10 : 11.5,
              color: DaBaiTuColors.muted,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildPlanCard(
    Map<String, dynamic> plan, {
    bool compact = false,
    bool featured = false,
  }) {
    final planId = (plan['id'] as num?)?.toInt();
    final isTrial = plan['plan_type'] == 'trial';
    final isRecommended = plan['is_recommended'] == true;
    final name = plan['name'] as String? ?? '套餐';
    final description = plan['description'] as String? ?? '';
    final quotaBytes = (plan['quota_bytes'] as num?)?.toInt() ?? 0;
    final quotaGb = quotaBytes / (1024 * 1024 * 1024);
    final days = (plan['duration_days'] as num?)?.toInt() ?? 0;
    final trialLimit = (plan['trial_limit_per_user'] as num?)?.toInt() ?? 0;
    final cycles = _cyclesOf(plan);
    final cycleKeys = [
      for (final c in cycles)
        if (c['key'] is String) c['key'] as String,
    ];
    final savedKey = planId == null ? null : _planCycles[planId];
    final selectedKey = cycleKeys.contains(savedKey)
        ? savedKey
        : (cycleKeys.isEmpty ? null : cycleKeys.first);
    final selectedCycle = cycles.firstWhereOrNull(
      (c) => c['key'] == selectedKey,
    );
    final selectedLabel =
        (selectedCycle?['label'] as String?) ??
        _cycleLabels[selectedKey] ??
        '';
    final selectedDays = (selectedCycle?['days'] as num?)?.toInt();
    final price = isTrial
        ? (plan['price_cents'] as num?)?.toInt()
        : (selectedKey == null ? null : _cyclePrice(plan, selectedKey));
    final priceLabel = isTrial
        ? '$days 天'
        : selectedLabel.isEmpty
        ? ''
        : [
            selectedLabel,
            if (selectedDays != null) '$selectedDays 天',
          ].join(' · ');
    final metaText = isTrial
        ? '有效期 $days 天 · ${quotaGb.toStringAsFixed(quotaGb >= 10 ? 0 : 1)} GB 流量'
              '${trialLimit > 0 ? ' · 每人限购 $trialLimit 次' : ''}'
        : description.isNotEmpty
        ? description
        : '每月 ${quotaGb.toStringAsFixed(0)} GB 流量';
    final busy = _busyPlanId != null && _busyPlanId == planId;
    final featuredMobile = featured && compact;
    return GlassCard(
      padding: EdgeInsets.all(
        compact ? (featuredMobile ? 16 : 12) : 20,
      ),
      borderColor: isRecommended
          ? const Color(0xCCFFC857)
          : (isTrial ? DaBaiTuColors.accent.withValues(alpha: 0.4) : null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isRecommended) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: const Color(0x22FFC857),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: const Color(0x66FFC857)),
              ),
              child: Text(
                '推荐 · 最多人购买',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: compact ? 9.5 : 11,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFFFFD776),
                ),
              ),
            ),
            SizedBox(height: compact ? (featuredMobile ? 8 : 5) : 8),
          ],
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 13.5 : 16,
                    fontWeight: FontWeight.w800,
                    color: DaBaiTuColors.text,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: (isTrial
                          ? DaBaiTuColors.accent
                          : DaBaiTuColors.secondary)
                      .withValues(alpha: 0.18),
                ),
                child: Text(
                  isTrial ? '体验' : (compact ? '标准' : '标准套餐'),
                  style: TextStyle(
                    fontSize: compact ? 9.5 : 10.5,
                    fontWeight: FontWeight.w700,
                    color: isTrial
                        ? DaBaiTuColors.accent
                        : DaBaiTuColors.secondary,
                  ),
                ),
              ),
            ],
          ),
          SizedBox(height: compact ? 4 : 6),
          Text(
            metaText,
            maxLines: compact ? (featuredMobile ? 3 : 2) : 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: compact ? 10.5 : 12.5,
              color: DaBaiTuColors.muted,
              height: 1.45,
            ),
          ),
          if (cycleKeys.isNotEmpty) ...[
            SizedBox(height: compact ? (featuredMobile ? 10 : 8) : 12),
            _buildCycleTabs(
              keys: cycleKeys,
              selected: selectedKey ?? '',
              dense: compact && !featuredMobile,
              onChanged: (key) {
                if (planId == null) return;
                setState(() => _planCycles[planId] = key);
              },
            ),
          ],
          SizedBox(height: compact ? (featuredMobile ? 14 : 8) : 12),
          if (compact) ...[
            _buildPriceColumn(price, priceLabel, true),
            SizedBox(height: featuredMobile ? 12 : 8),
            GradientButton(
              label: price == null ? '不可购买' : '购买',
              height: featuredMobile ? 42 : 38,
              loading: busy,
              onPressed: (price == null || _busyPlanId != null)
                  ? null
                  : () => _purchase(plan, cycleKey: selectedKey),
            ),
          ] else
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(child: _buildPriceColumn(price, priceLabel, false)),
                const SizedBox(width: 10),
                SizedBox(
                  width: 132,
                  child: GradientButton(
                    label: price == null ? '暂不可购买' : '立即购买',
                    height: 44,
                    loading: busy,
                    icon: Icons.shopping_cart_checkout_rounded,
                    onPressed: (price == null || _busyPlanId != null)
                        ? null
                        : () => _purchase(plan, cycleKey: selectedKey),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildPaymentPanel(_PendingPay pay) {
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
                  : (_payLaunched ? '已调起支付应用，完成付款后会自动检测结果' : '点击上方按钮调起微信 / 支付宝完成付款'),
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
}
