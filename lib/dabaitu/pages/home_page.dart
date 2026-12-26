import 'dart:async';

import 'package:dabaitu_clash/dabaitu/pages/regions_page.dart';
import 'package:dabaitu_clash/dabaitu/session.dart';
import 'package:dabaitu_clash/dabaitu/theme.dart';
import 'package:dabaitu_clash/dabaitu/widgets.dart';
import 'package:dabaitu_clash/enum/enum.dart';
import 'package:dabaitu_clash/models/models.dart';
import 'package:dabaitu_clash/providers/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class HomePage extends ConsumerWidget {
  const HomePage({
    super.key,
    required this.onOpenPlans,
    required this.onOpenReferral,
    required this.onOpenAnnouncements,
  });

  final VoidCallback onOpenPlans;
  final VoidCallback onOpenReferral;
  final VoidCallback onOpenAnnouncements;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = DaBaiTuSession.instance;
    final running = ref.watch(isStartProvider);
    final coreStatus = ref.watch(coreStatusProvider);
    final groups = ref.watch(groupsProvider);
    final profile = ref.watch(currentProfileProvider);
    final group = daBaiTuMainGroup(groups);
    final selected = group == null
        ? ''
        : (profile?.selectedMap[group.name] ?? group.now ?? '');
    final autoSelected = selected.isEmpty || selected == '自动选择';
    final regionGroupSelected = selected.startsWith(daBaiTuRegionGroupPrefix);
    final selectedRegion = autoSelected
        ? ''
        : (regionGroupSelected
              ? selected.substring(daBaiTuRegionGroupPrefix.length)
              : daBaiTuRegionOf(selected));
    final exitNode = _resolveExitNode(groups, selected);
    final grouped = daBaiTuNodesByRegion(
      group == null ? const [] : daBaiTuNodesOf(group),
    );
    final serverRegions = daBaiTuServerRegions(group);
    final regions = serverRegions.isNotEmpty
        ? serverRegions
        : (grouped.keys.toList()
          ..sort((a, b) {
            if (a == '其他') return 1;
            if (b == '其他') return -1;
            return grouped[b]!.length.compareTo(grouped[a]!.length);
          }));
    final hasAuto =
        group?.all.any((proxy) => proxy.name == '自动选择') ?? false;
    final exitRegion = exitNode.isNotEmpty
        ? daBaiTuRegionOf(exitNode)
        : (regionGroupSelected ? selectedRegion : '');
    final exitCountry = !running
        ? '出口国家：未连接'
        : (exitRegion.isEmpty
              ? '出口国家：检测中'
              : (exitRegion == '其他' && exitNode.isNotEmpty
                    ? '出口国家：$exitNode'
                    : '出口国家：${daBaiTuRegionEmoji(exitRegion)} $exitRegion'));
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
                    hasUpdate: _hasAppUpdate(session),
                    onOpenUpdate: onOpenAnnouncements,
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
                    exitCountry: exitCountry,
                    regions: regions,
                    selectedRegion: selectedRegion,
                    hasAuto: hasAuto,
                    autoSelected: autoSelected,
                    onSelectRegion: (region) =>
                        _selectRegion(ref, group, region),
                    onSelectAuto: () => _selectAuto(ref, group),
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

  String _resolveExitNode(List<Group> groups, String selected) {
    var name = selected;
    for (var depth = 0; depth < 4 && name.isNotEmpty; depth++) {
      Group? matched;
      for (final item in groups) {
        if (item.name == name) {
          matched = item;
          break;
        }
      }
      if (matched == null) return name;
      name = matched.now ?? '';
    }
    return name;
  }

  Future<void> _selectRegion(
    WidgetRef ref,
    Group? group,
    String region,
  ) async {
    if (group == null) return;
    final regionGroupName = '$daBaiTuRegionGroupPrefix$region';
    if (group.all.any((proxy) => proxy.name == regionGroupName)) {
      try {
        await ref
            .read(proxiesActionProvider.notifier)
            .changeProxy(groupName: group.name, proxyName: regionGroupName);
      } catch (_) {}
      return;
    }
    final nodes = daBaiTuNodesOf(
      group,
    ).where((node) => daBaiTuRegionOf(node.name) == region).toList();
    if (nodes.isEmpty) return;
    try {
      var target = nodes.first;
      if (nodes.length > 1) {
        await ref.read(proxiesActionProvider.notifier).delayTest(nodes);
        var best = 1 << 30;
        for (final node in nodes) {
          final value = ref.read(delayProvider(proxyName: node.name));
          if (value != null && value > 0 && value < best) {
            best = value;
            target = node;
          }
        }
      }
      await ref
          .read(proxiesActionProvider.notifier)
          .changeProxy(groupName: group.name, proxyName: target.name);
    } catch (_) {}
  }

  Future<void> _selectAuto(WidgetRef ref, Group? group) async {
    if (group == null) return;
    try {
      await ref
          .read(proxiesActionProvider.notifier)
          .changeProxy(groupName: group.name, proxyName: '自动选择');
    } catch (_) {}
  }

  bool _hasAppUpdate(DaBaiTuSession session) {
    for (final item in session.announcements) {
      final url = (item['download_url'] as String? ?? '').trim();
      if (url.startsWith('http://') || url.startsWith('https://')) {
        return true;
      }
    }
    return false;
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.email,
    required this.commissionCents,
    required this.onOpenReferral,
    required this.hasUpdate,
    required this.onOpenUpdate,
  });

  final String email;
  final int commissionCents;
  final VoidCallback onOpenReferral;
  final bool hasUpdate;
  final VoidCallback onOpenUpdate;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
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
        if (hasUpdate) ...[
          const SizedBox(width: 8),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onOpenUpdate,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: const LinearGradient(
                  colors: [Color(0x33FFB547), Color(0x22FF6EA9)],
                ),
                border: Border.all(
                  color: DaBaiTuColors.warning.withValues(alpha: 0.55),
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.system_update_rounded,
                    size: 14,
                    color: DaBaiTuColors.warning,
                  ),
                  SizedBox(width: 4),
                  Text(
                    '发现新版app',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: DaBaiTuColors.warning,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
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
    required this.exitCountry,
    required this.regions,
    required this.selectedRegion,
    required this.hasAuto,
    required this.autoSelected,
    required this.onSelectRegion,
    required this.onSelectAuto,
    required this.onPressed,
  });

  final bool running;
  final bool connecting;
  final bool usable;
  final String? planName;
  final String statusText;
  final String exitCountry;
  final List<String> regions;
  final String selectedRegion;
  final bool hasAuto;
  final bool autoSelected;
  final Future<void> Function(String) onSelectRegion;
  final VoidCallback onSelectAuto;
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
            exitCountry,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: Color(0x889AA6D4)),
          ),
          const SizedBox(height: 6),
          _ExitRegionPicker(
            regions: regions,
            selectedRegion: selectedRegion,
            hasAuto: hasAuto,
            autoSelected: autoSelected,
            onSelectRegion: onSelectRegion,
            onSelectAuto: onSelectAuto,
          ),
        ],
      ),
    );
  }
}

class _ExitRegionPicker extends StatefulWidget {
  const _ExitRegionPicker({
    required this.regions,
    required this.selectedRegion,
    required this.hasAuto,
    required this.autoSelected,
    required this.onSelectRegion,
    required this.onSelectAuto,
  });

  final List<String> regions;
  final String selectedRegion;
  final bool hasAuto;
  final bool autoSelected;
  final Future<void> Function(String) onSelectRegion;
  final VoidCallback onSelectAuto;

  @override
  State<_ExitRegionPicker> createState() => _ExitRegionPickerState();
}

class _ExitRegionPickerState extends State<_ExitRegionPicker> {
  bool _expanded = false;
  bool _testing = false;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => setState(() => _expanded = !_expanded),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _expanded ? '收起出口国家' : '选择出口国家',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: DaBaiTuColors.secondary,
                ),
              ),
              Icon(
                _expanded
                    ? Icons.expand_less_rounded
                    : Icons.expand_more_rounded,
                size: 16,
                color: DaBaiTuColors.secondary,
              ),
            ],
          ),
        ),
        if (_expanded) ...[
          const SizedBox(height: 10),
          if (widget.regions.isEmpty && !widget.hasAuto)
            const Text(
              '连接后可选择出口国家',
              style: TextStyle(fontSize: 11.5, color: DaBaiTuColors.muted),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                if (widget.hasAuto)
                  _buildChip(
                    '自动选择',
                    selected: widget.autoSelected,
                    onTap: () {
                      if (_testing) return;
                      widget.onSelectAuto();
                      setState(() => _expanded = false);
                    },
                  ),
                for (final region in widget.regions)
                  _buildChip(
                    '${daBaiTuRegionEmoji(region)} $region',
                    selected: !widget.autoSelected &&
                        region == widget.selectedRegion,
                    onTap: () async {
                      if (_testing) return;
                      setState(() => _testing = true);
                      try {
                        await widget.onSelectRegion(region);
                        if (!mounted) return;
                        setState(() => _expanded = false);
                      } finally {
                        if (mounted) setState(() => _testing = false);
                      }
                    },
                  ),
              ],
            ),
          if (_testing)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(
                '正在测速，自动选择该地区最快节点…',
                style: TextStyle(fontSize: 11.5, color: DaBaiTuColors.muted),
              ),
            ),
        ],
      ],
    );
  }

  Widget _buildChip(
    String label, {
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          gradient: selected
              ? const LinearGradient(
                  colors: [DaBaiTuColors.primary, DaBaiTuColors.secondary],
                )
              : null,
          color: selected ? null : const Color(0x14FFFFFF),
          border: Border.all(
            color: selected ? Colors.transparent : const Color(0x26FFFFFF),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
            color: selected ? Colors.white : DaBaiTuColors.muted,
          ),
        ),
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

