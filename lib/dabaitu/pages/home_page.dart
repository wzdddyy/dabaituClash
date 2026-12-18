import 'dart:async';

import 'package:dabaitu_clash/dabaitu/session.dart';
import 'package:dabaitu_clash/dabaitu/theme.dart';
import 'package:dabaitu_clash/dabaitu/widgets.dart';
import 'package:dabaitu_clash/enum/enum.dart';
import 'package:dabaitu_clash/providers/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class HomePage extends ConsumerWidget {
  const HomePage({
    super.key,
    required this.onOpenPlans,
    required this.onOpenReferral,
  });

  final VoidCallback onOpenPlans;
  final VoidCallback onOpenReferral;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = DaBaiTuSession.instance;
    final running = ref.watch(isStartProvider);
    final coreStatus = ref.watch(coreStatusProvider);
    final mode = ref.watch(
      patchClashConfigProvider.select((state) => state.mode),
    );
    return AnimatedBuilder(
      animation: session,
      builder: (context, _) {
        final subscription = session.subscription;
        final quota = session.quotaBytes;
        final used = session.usedBytes;
        final remaining =
            (session.remainingBytes ?? (quota - used).clamp(0, quota)).toInt();
        final ratio = quota > 0
            ? (used / quota).clamp(0.0, 1.0).toDouble()
            : 0.0;
        final expiresAt = fromUnixSeconds(session.expiresAt);
        final resetAt = fromUnixSeconds(session.resetAt);
        final connecting = coreStatus == CoreStatus.connecting && running;
        return DaBaiTuBackground(
          child: SafeArea(
            bottom: false,
            child: RefreshIndicator(
              color: DaBaiTuColors.secondary,
              backgroundColor: DaBaiTuColors.surface,
              onRefresh: () => session.refreshAll(),
              child: DaBaiTuPage(
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: daBaiTuPagePadding(context),
                  children: [
                  _Header(
                    email: session.email,
                    commissionCents:
                        (session.referral?['balance_cents'] as num?)?.toInt() ??
                        0,
                    onOpenReferral: onOpenReferral,
                  ),
                  const SizedBox(height: 20),
                  if (session.notice != null) ...[
                    NoticeBanner(
                      message: session.notice!,
                      onDismiss: session.clearNotice,
                    ),
                    const SizedBox(height: 14),
                  ],
                  _ConnectCard(
                    running: running,
                    connecting: connecting,
                    usable: session.isUsable,
                    planName: session.planName,
                    statusText: _statusText(running, session),
                    regions: _supportedRegions(subscription),
                    mode: mode,
                    onModeChanged: (next) {
                      ref.read(setupActionProvider.notifier).changeMode(next);
                    },
                    onPressed: () async {
                      if (running) {
                        await session.stopProxy();
                        return;
                      }
                      final ok = await session.connectProxy();
                      if (!ok && !session.isUsable) {
                        onOpenPlans();
                      }
                    },
                  ),
                  const SizedBox(height: 16),
                  if (subscription == null ||
                      session.subscriptionStatus == 'none')
                    _NoPlanCard(onOpenPlans: onOpenPlans)
                  else ...[
                    _UsageCard(
                      quota: quota,
                      used: used,
                      remaining: remaining,
                      ratio: ratio,
                      expiresAt: expiresAt,
                      resetAt: resetAt,
                      monthlyReset: session.monthlyReset,
                      statusMessage: session.isUsable
                          ? null
                          : session.statusMessage,
                      onOpenPlans: onOpenPlans,
                    ),
                    const SizedBox(height: 16),
                    _SpeedCard(
                      up: session.speedUp,
                      down: session.speedDown,
                      running: running,
                    ),
                  ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  String _statusText(bool running, DaBaiTuSession session) {
    if (!session.isUsable) {
      return session.subscriptionStatus == 'none'
          ? '未购买套餐'
          : (session.statusMessage ?? '套餐不可用');
    }
    return running ? '已连接' : '未连接';
  }

  String _supportedRegions(Map<String, dynamic>? subscription) {
    final regions = subscription?['supported_regions'];
    if (regions is List && regions.isNotEmpty) {
      return '${regions.length} 个国家/地区可选';
    }
    return '请在「我的套餐」页选择线路';
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.email,
    required this.commissionCents,
    required this.onOpenReferral,
  });

  final String email;
  final int commissionCents;
  final VoidCallback onOpenReferral;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const DaBaiTuLogo(size: 44),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'DaBaiTu',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: DaBaiTuColors.text,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                email,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: DaBaiTuColors.muted,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Flexible(
                    child: Text(
                      '账户佣金：${formatMoney(commissionCents)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: DaBaiTuColors.warning,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onOpenReferral,
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          '获取佣金',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: DaBaiTuColors.secondary,
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          size: 15,
                          color: DaBaiTuColors.secondary,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _ConnectCard extends StatelessWidget {
  const _ConnectCard({
    required this.running,
    required this.connecting,
    required this.usable,
    required this.planName,
    required this.statusText,
    required this.regions,
    required this.mode,
    required this.onModeChanged,
    required this.onPressed,
  });

  final bool running;
  final bool connecting;
  final bool usable;
  final String? planName;
  final String statusText;
  final String regions;
  final Mode mode;
  final ValueChanged<Mode> onModeChanged;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final ringColor = running
        ? DaBaiTuColors.success
        : (usable ? DaBaiTuColors.primary : DaBaiTuColors.muted);
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      gradient: running
          ? const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0x333DDC97), Color(0x146D5EFC)],
            )
          : null,
      child: Column(
        children: [
          Text(
            planName ?? '暂无套餐',
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: DaBaiTuColors.text,
            ),
          ),
          const SizedBox(height: 16),
          GestureDetector(
            onTap: connecting ? null : onPressed,
            child: Container(
              width: 132,
              height: 132,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: running
                      ? const [Color(0xFF3DDC97), Color(0xFF4AA8FF)]
                      : (usable
                            ? const [
                                DaBaiTuColors.primary,
                                DaBaiTuColors.secondary,
                              ]
                            : const [Color(0xFF3B4470), Color(0xFF2A3258)]),
                ),
                boxShadow: [
                  BoxShadow(
                    color: ringColor.withValues(alpha: 0.5),
                    blurRadius: 34,
                    spreadRadius: 2,
                  ),
                ],
              ),
              child: Container(
                margin: const EdgeInsets.all(8),
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0x33000000),
                ),
                child: Center(
                  child: connecting
                      ? const SizedBox(
                          width: 34,
                          height: 34,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.6,
                            color: Colors.white,
                          ),
                        )
                      : Icon(
                          Icons.power_settings_new_rounded,
                          size: 50,
                          color: Colors.white.withValues(alpha: 0.95),
                        ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Text(
            statusText,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: running ? DaBaiTuColors.success : DaBaiTuColors.text,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            running ? '点击按钮断开连接' : (usable ? '点击按钮启动代理' : '购买套餐后即可启动代理'),
            style: const TextStyle(fontSize: 12, color: DaBaiTuColors.muted),
          ),
          const SizedBox(height: 4),
          Text(
            regions,
            style: const TextStyle(fontSize: 11, color: Color(0x889AA6D4)),
          ),
          const SizedBox(height: 18),
          const Text(
            '代理模式',
            style: TextStyle(fontSize: 11, color: Color(0x889AA6D4)),
          ),
          const SizedBox(height: 8),
          _ModeSelector(
            mode: mode,
            enabled: !connecting,
            onChanged: onModeChanged,
          ),
        ],
      ),
    );
  }
}

class _ModeSelector extends StatelessWidget {
  const _ModeSelector({
    required this.mode,
    required this.enabled,
    required this.onChanged,
  });

  final Mode mode;
  final bool enabled;
  final ValueChanged<Mode> onChanged;

  static const _labels = <Mode, String>{
    Mode.rule: '规则',
    Mode.global: '全局',
    Mode.direct: '直连',
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0x1FFFFFFF)),
      ),
      child: Row(
        children: [
          for (final item in Mode.values)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: enabled && item != mode
                    ? () => onChanged(item)
                    : null,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: 36,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    gradient: item == mode
                        ? const LinearGradient(
                            colors: [
                              DaBaiTuColors.primary,
                              DaBaiTuColors.secondary,
                            ],
                          )
                        : null,
                  ),
                  child: Text(
                    _labels[item] ?? item.name,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: item == mode
                          ? FontWeight.w700
                          : FontWeight.w500,
                      color: item == mode
                          ? Colors.white
                          : DaBaiTuColors.muted,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _NoPlanCard extends StatelessWidget {
  const _NoPlanCard({required this.onOpenPlans});

  final VoidCallback onOpenPlans;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '还没有生效中的套餐',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: DaBaiTuColors.text,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            '前往套餐页面选择适合自己的流量套餐，支付成功后即可自动同步订阅并连接。',
            style: TextStyle(
              fontSize: 12.5,
              color: DaBaiTuColors.muted,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 14),
          GradientButton(
            label: '去购买套餐',
            height: 44,
            icon: Icons.shopping_bag_outlined,
            onPressed: onOpenPlans,
          ),
        ],
      ),
    );
  }
}

class _UsageCard extends StatelessWidget {
  const _UsageCard({
    required this.quota,
    required this.used,
    required this.remaining,
    required this.ratio,
    required this.expiresAt,
    required this.resetAt,
    required this.monthlyReset,
    required this.statusMessage,
    required this.onOpenPlans,
  });

  final int quota;
  final int used;
  final int remaining;
  final double ratio;
  final DateTime? expiresAt;
  final DateTime? resetAt;
  final bool monthlyReset;
  final String? statusMessage;
  final VoidCallback onOpenPlans;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                '流量用量',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: DaBaiTuColors.text,
                ),
              ),
              const Spacer(),
              Text(
                '剩余 ${formatBytes(remaining)}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: DaBaiTuColors.secondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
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
          const SizedBox(height: 10),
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
                '额度 ${formatBytes(quota)}',
                style: const TextStyle(
                  fontSize: 12,
                  color: DaBaiTuColors.muted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _InfoRow(
            icon: Icons.event_available_outlined,
            label: '到期时间',
            value: formatDateTime(expiresAt),
          ),
          if (monthlyReset && resetAt != null) ...[
            const SizedBox(height: 8),
            _InfoRow(
              icon: Icons.autorenew_rounded,
              label: '下次重置',
              value: formatDateTime(resetAt),
            ),
          ],
          if (statusMessage != null) ...[
            const SizedBox(height: 12),
            NoticeBanner(message: statusMessage!, isError: true),
            const SizedBox(height: 12),
            OutlinedGlassButton(
              label: '去续费 / 购买套餐',
              icon: Icons.shopping_bag_outlined,
              onPressed: onOpenPlans,
            ),
          ],
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: DaBaiTuColors.muted),
        const SizedBox(width: 8),
        Text(
          label,
          style: const TextStyle(fontSize: 12.5, color: DaBaiTuColors.muted),
        ),
        const Spacer(),
        Text(
          value,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: DaBaiTuColors.text,
          ),
        ),
      ],
    );
  }
}

class _SpeedCard extends StatelessWidget {
  const _SpeedCard({
    required this.up,
    required this.down,
    required this.running,
  });

  final double up;
  final double down;
  final bool running;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: _SpeedItem(
              icon: Icons.arrow_upward_rounded,
              label: '上传',
              value: running ? formatSpeed(up) : '—',
              color: DaBaiTuColors.accent,
            ),
          ),
          Container(width: 1, height: 34, color: const Color(0x1FFFFFFF)),
          Expanded(
            child: _SpeedItem(
              icon: Icons.arrow_downward_rounded,
              label: '下载',
              value: running ? formatSpeed(down) : '—',
              color: DaBaiTuColors.secondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _SpeedItem extends StatelessWidget {
  const _SpeedItem({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 8),
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 11, color: DaBaiTuColors.muted),
            ),
            Text(
              value,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: DaBaiTuColors.text,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

