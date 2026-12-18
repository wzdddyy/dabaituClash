import 'dart:async';

import 'package:collection/collection.dart';
import 'package:dabaitu_clash/dabaitu/api.dart';
import 'package:dabaitu_clash/dabaitu/session.dart';
import 'package:dabaitu_clash/dabaitu/theme.dart';
import 'package:dabaitu_clash/dabaitu/widgets.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

const _cycleLabels = {'monthly': '月付', 'quarterly': '季付', 'yearly': '年付'};

class _PendingPay {
  _PendingPay({
    required this.orderId,
    required this.orderNo,
    required this.payToken,
    required this.amountCents,
    required this.planName,
  });

  final int orderId;
  final String orderNo;
  final String payToken;
  final int amountCents;
  final String planName;
}

class PlansPage extends StatefulWidget {
  const PlansPage({super.key});

  @override
  State<PlansPage> createState() => _PlansPageState();
}

class _PlansPageState extends State<PlansPage> {
  final _session = DaBaiTuSession.instance;

  String _cycle = 'monthly';
  int? _busyPlanId;
  bool _renewing = false;
  bool _startingPay = false;
  _PendingPay? _pendingPay;
  String? _payError;
  bool _payLaunched = false;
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

  Future<void> _purchase(Map<String, dynamic> plan, {String? cycleKey}) async {
    if (_busyPlanId != null || _session.busy) return;
    final planId = (plan['id'] as num?)?.toInt();
    if (planId == null) return;
    final planType = plan['plan_type'] as String? ?? 'standard';
    final isTrial = planType == 'trial';
    final isLocation = planType == 'location';
    final chosenCycle =
        cycleKey ?? (isLocation ? _locationCycle(plan) : _cycle);
    if (!isTrial &&
        (chosenCycle == null || _cyclePrice(plan, chosenCycle) == null)) {
      _session.showNotice('该套餐不支持所选周期，请切换其他周期');
      return;
    }
    setState(() {
      _busyPlanId = planId;
      _payError = null;
    });
    _session.clearNotice();
    try {
      final order = await _session.api.createOrder(
        planId: planId,
        billingCycle: isTrial ? null : chosenCycle,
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
    final chosenCycle = cycleKey ?? _cycle;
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
    final deadline = (order['pay_expires_at'] as num?)?.toInt();
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final remain = deadline == null
        ? 600
        : (deadline - now).clamp(1, 3600).toInt();
    if (!mounted) return;
    setState(() {
      _pendingPay = _PendingPay(
        orderId: orderId,
        orderNo: orderNo,
        payToken: payToken,
        amountCents: (order['amount_cents'] as num?)?.toInt() ?? 0,
        planName: (order['plan_name'] as String?) ?? '',
      );
      _payError = null;
      _payLaunched = false;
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
        if (mounted) {
          setState(() {
            _pendingPay = null;
            _payError = null;
          });
        }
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

  Future<void> _launchPay(String channel) async {
    final pay = _pendingPay;
    if (pay == null || _startingPay) return;
    setState(() {
      _startingPay = true;
      _payError = null;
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
      final launched = await launchUrl(
        uri,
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
        _payError = null;
      });
    }
    await _session.loadOrders();
  }

  Future<void> _closePayment() async {
    _pollTimer?.cancel();
    _countdownTimer?.cancel();
    if (mounted) {
      setState(() {
        _pendingPay = null;
        _payError = null;
      });
    }
  }

  Future<void> _cancelOrder(Map<String, dynamic> order) async {
    final orderId = (order['id'] as num?)?.toInt();
    if (orderId == null) return;
    try {
      await _session.api.cancelOrder(orderId);
      await _session.loadOrders();
      _session.showNotice('已取消待支付订单');
    } catch (error) {
      _session.showNotice(_errorText(error));
    }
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
            final subscription = _session.subscription;
            final renewTarget = _renewTarget();
            final renewPlan = _planOf(renewTarget);
            final pendingOrder = _session.pendingOrder;
            final standardPlans = _session.plans
                .where(
                  (plan) => (plan['plan_type'] ?? 'standard') == 'standard',
                )
                .toList();
            final trialPlans = _session.plans
                .where((plan) => plan['plan_type'] == 'trial')
                .toList();
            final locationPlans = _session.plans
                .where((plan) => plan['plan_type'] == 'location')
                .toList();
            final cycles = <String>[];
            for (final key in _cycleLabels.keys) {
              if (standardPlans.any((plan) => _cyclePrice(plan, key) != null)) {
                cycles.add(key);
              }
            }
            if (cycles.isNotEmpty && !cycles.contains(_cycle)) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted) setState(() => _cycle = cycles.first);
              });
            }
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
                    '套餐中心',
                    style: TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: DaBaiTuColors.text,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    '购买或续费套餐，支付成功后订阅自动生效',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: DaBaiTuColors.muted,
                    ),
                  ),
                  const SizedBox(height: 16),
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
                                  '有待支付订单：${pendingOrder['plan_name'] ?? ''} ${formatMoney((pendingOrder['amount_cents'] as num?) ?? 0)}',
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
                  if (subscription != null && subscription['status'] != 'none')
                    _buildCurrentPlanCard(subscription, renewTarget, renewPlan),
                  if (locationPlans.isNotEmpty) ...[
                    _buildLocationCard(locationPlans.first),
                    const SizedBox(height: 16),
                  ],
                  const SizedBox(height: 6),
                  if (cycles.isNotEmpty) ...[
                    _buildCycleSelector(cycles),
                    const SizedBox(height: 14),
                  ],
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
                  for (final plan in [...trialPlans, ...standardPlans]) ...[
                    _buildPlanCard(plan),
                    const SizedBox(height: 14),
                  ],
                ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildCycleSelector(List<String> cycles) {
    return Row(
      children: [
        for (final key in cycles)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(right: 10),
              child: GestureDetector(
                onTap: () => setState(() => _cycle = key),
                child: Container(
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(13),
                    gradient: key == _cycle
                        ? const LinearGradient(
                            colors: [
                              DaBaiTuColors.primary,
                              DaBaiTuColors.secondary,
                            ],
                          )
                        : null,
                    color: key == _cycle ? null : const Color(0x14FFFFFF),
                    border: Border.all(
                      color: key == _cycle
                          ? Colors.transparent
                          : const Color(0x22FFFFFF),
                    ),
                  ),
                  child: Text(
                    _cycleLabels[key] ?? key,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: key == _cycle ? Colors.white : DaBaiTuColors.muted,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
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
              Row(
                children: [
                  Expanded(
                    child: OutlinedGlassButton(
                      label:
                          '续费当前套餐（${_cycleLabels[_cycle] ?? _cycle} ${formatMoney(_cyclePrice(renewPlan, _cycle))}）',
                      icon: Icons.replay_rounded,
                      onPressed: _renewing ? null : () => _renew(renewTarget),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildLocationCard(Map<String, dynamic> plan) {
    final enabled = _session.locationEnabled;
    final cycle = _locationCycle(plan);
    final price = cycle == null ? null : _cyclePrice(plan, cycle);
    final planId = (plan['id'] as num?)?.toInt();
    final orderId = _session.locationOrderId;
    final expiresAt = fromUnixSeconds(_session.locationExpiresAt);
    final name = plan['name'] as String? ?? '自选位置';
    final description = plan['description'] as String? ?? '开通后可自行选择节点国家/地区';
    final busy = _busyPlanId != null && _busyPlanId == planId;
    return GlassCard(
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
                enabled
                    ? Icons.location_on_rounded
                    : Icons.location_off_outlined,
                size: 22,
                color: enabled ? DaBaiTuColors.success : DaBaiTuColors.warning,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  name,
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
                      (enabled ? DaBaiTuColors.success : DaBaiTuColors.warning)
                          .withValues(alpha: 0.18),
                ),
                child: Text(
                  enabled ? '已开通' : '未开通',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: enabled
                        ? DaBaiTuColors.success
                        : DaBaiTuColors.warning,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: const TextStyle(
              fontSize: 12.5,
              color: DaBaiTuColors.muted,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            '未开通时默认由客户端自动选择最优节点；开通后可在「地区」页自行选择国家/地区线路。',
            style: TextStyle(
              fontSize: 12,
              color: DaBaiTuColors.muted,
              height: 1.5,
            ),
          ),
          if (enabled) ...[
            const SizedBox(height: 10),
            Text(
              expiresAt == null
                  ? '自选位置已生效'
                  : '有效期至 ${formatDateTime(expiresAt)}',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: DaBaiTuColors.success,
              ),
            ),
          ],
          const SizedBox(height: 14),
          Row(
            children: [
              Text(
                price == null ? '¥5.00' : formatMoney(price),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: DaBaiTuColors.text,
                ),
              ),
              const SizedBox(width: 4),
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  '/月',
                  style: TextStyle(fontSize: 11.5, color: DaBaiTuColors.muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (enabled && orderId != null && planId != null && cycle != null)
            GradientButton(
              label: '续费${_cycleLabels[cycle] ?? cycle}自选位置',
              height: 44,
              loading: _renewing,
              icon: Icons.replay_rounded,
              onPressed: _renewing
                  ? null
                  : () => _renew({
                      'id': orderId,
                      'plan_id': planId,
                    }, cycleKey: cycle),
            )
          else
            GradientButton(
              label: enabled ? '自选位置已开通' : '开通自选位置',
              height: 44,
              loading: busy,
              icon: Icons.location_searching_rounded,
              onPressed: (busy || enabled || cycle == null || price == null)
                  ? null
                  : () => _purchase(plan, cycleKey: cycle),
            ),
        ],
      ),
    );
  }

  Widget _buildPlanCard(Map<String, dynamic> plan) {
    final planId = (plan['id'] as num?)?.toInt();
    final isTrial = plan['plan_type'] == 'trial';
    final name = plan['name'] as String? ?? '套餐';
    final description = plan['description'] as String? ?? '';
    final quotaBytes = (plan['quota_bytes'] as num?)?.toInt() ?? 0;
    final quotaGb = quotaBytes / (1024 * 1024 * 1024);
    final days = (plan['duration_days'] as num?)?.toInt() ?? 0;
    final trialLimit = (plan['trial_limit_per_user'] as num?)?.toInt() ?? 0;
    final price = isTrial
        ? (plan['price_cents'] as num?)?.toInt()
        : _cyclePrice(plan, _cycle);
    final busy = _busyPlanId != null && _busyPlanId == planId;
    return GlassCard(
      borderColor: isTrial ? DaBaiTuColors.accent.withValues(alpha: 0.4) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: DaBaiTuColors.text,
                          ),
                        ),
                        if (isTrial) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              color: DaBaiTuColors.accent.withValues(
                                alpha: 0.18,
                              ),
                            ),
                            child: const Text(
                              '体验',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: DaBaiTuColors.accent,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isTrial
                          ? '有效期 $days 天 · ${quotaGb.toStringAsFixed(quotaGb >= 10 ? 0 : 1)} GB 流量'
                                '${trialLimit > 0 ? ' · 每人限购 $trialLimit 次' : ''}'
                          : description.isNotEmpty
                          ? description
                          : '每月 ${quotaGb.toStringAsFixed(0)} GB 流量',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: DaBaiTuColors.muted,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    price == null ? '—' : formatMoney(price),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: DaBaiTuColors.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isTrial ? '$days 天' : (_cycleLabels[_cycle] ?? ''),
                    style: const TextStyle(
                      fontSize: 11,
                      color: DaBaiTuColors.muted,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          GradientButton(
            label: price == null ? '该周期暂不可购买' : '立即购买',
            height: 44,
            loading: busy,
            icon: Icons.shopping_cart_checkout_rounded,
            onPressed: (price == null || _busyPlanId != null)
                ? null
                : () => _purchase(plan),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentPanel(_PendingPay pay) {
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
          const SizedBox(height: 14),
          if (_payError != null) ...[
            NoticeBanner(message: _payError!, isError: true),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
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
              const SizedBox(width: 10),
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
            ],
          ),
          const SizedBox(height: 10),
          Text(
            _payLaunched ? '已调起支付应用，完成付款后会自动检测结果' : '点击上方按钮调起微信 / 支付宝完成付款',
            style: const TextStyle(fontSize: 11.5, color: DaBaiTuColors.muted),
          ),
          if (_payLaunched) ...[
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
      ),
    );
  }
}
