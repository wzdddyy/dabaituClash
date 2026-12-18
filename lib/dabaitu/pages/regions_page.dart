import 'package:collection/collection.dart';
import 'package:dabaitu_clash/dabaitu/session.dart';
import 'package:dabaitu_clash/dabaitu/theme.dart';
import 'package:dabaitu_clash/dabaitu/widgets.dart';
import 'package:dabaitu_clash/enum/enum.dart';
import 'package:dabaitu_clash/models/models.dart';
import 'package:dabaitu_clash/providers/providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
    final locationPlan = session.plans.firstWhereOrNull(
      (plan) => (plan['plan_type'] ?? 'standard') == 'location',
    );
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
            '选择地区',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: DaBaiTuColors.text,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          '默认由客户端自动选择延迟最低的节点',
          style: TextStyle(fontSize: 12.5, color: DaBaiTuColors.muted),
        ),
        const SizedBox(height: 18),
        if (session.notice != null) ...[
          NoticeBanner(
            message: session.notice!,
            onDismiss: session.clearNotice,
          ),
          const SizedBox(height: 14),
        ],
        GlassCard(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 26),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0x226D5EFC), Color(0x14FF6EA9)],
          ),
          child: Column(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: DaBaiTuColors.warning.withValues(alpha: 0.14),
                ),
                child: const Icon(
                  Icons.lock_outline_rounded,
                  size: 34,
                  color: DaBaiTuColors.warning,
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                '自选位置未开通',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: DaBaiTuColors.text,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                '正常情况下节点会自动选择，无需手动切换。\n购买「自选位置」套餐后，即可自行选择国家/地区线路。',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  color: DaBaiTuColors.muted,
                  height: 1.6,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                monthlyPrice == null
                    ? '¥5.00/月'
                    : '${formatMoney(monthlyPrice)}/月',
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: DaBaiTuColors.text,
                ),
              ),
              const SizedBox(height: 18),
              GradientButton(
                label: '去购买自选位置',
                icon: Icons.location_on_outlined,
                onPressed: widget.onOpenPlans,
              ),
            ],
          ),
        ),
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
            if (!session.locationEnabled) {
              return _buildLocked(context, session);
            }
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
                    '选择地区',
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
                const SizedBox(height: 18),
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
