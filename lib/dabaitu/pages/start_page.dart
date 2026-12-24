import 'package:dabaitu_clash/dabaitu/session.dart';
import 'package:dabaitu_clash/dabaitu/theme.dart';
import 'package:dabaitu_clash/dabaitu/widgets.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

const _serviceMeta = <String, (Color, String)>{
  'ChatGPT': (Color(0xFF10A37F), 'AI'),
  'Claude': (Color(0xFFD97757), 'C'),
  'Gemini': (Color(0xFF4285F4), '✦'),
  'Copilot': (Color(0xFF7C3AED), 'Co'),
  'Cursor': (Color(0xFF111827), 'Cu'),
  'Perplexity': (Color(0xFF20808D), 'P'),
  'Netflix': (Color(0xFFE50914), 'N'),
  'Disney+': (Color(0xFF113CCF), 'D+'),
  'YouTube': (Color(0xFFFF0000), '▶'),
  'TikTok': (Color(0xFF111827), '♪'),
  'Spotify': (Color(0xFF1DB954), 'S'),
  'HBO Max': (Color(0xFF5B21B6), 'HBO'),
};

class StartPage extends StatefulWidget {
  const StartPage({super.key, this.onBack});

  final VoidCallback? onBack;

  @override
  State<StartPage> createState() => _StartPageState();
}

class _StartPageState extends State<StartPage> {
  final _session = DaBaiTuSession.instance;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _session,
      builder: (context, _) {
        final sub = _session.subscription;
        final onlineNodes = (sub?['online_nodes'] as num?)?.toInt() ?? 0;
        final regions = _stringList(sub?['supported_regions']);
        final ai = _stringList(sub?['supported_ai']);
        final streaming = _stringList(sub?['supported_streaming']);
        final sections = _futureSections(sub?['start_sections']);
        final clientSections = sections.where(_isClientDownloadSection).toList();
        final otherSections = sections
            .where((section) => !_isClientDownloadSection(section))
            .toList();
        return DaBaiTuBackground(
          child: SafeArea(
            bottom: false,
            child: RefreshIndicator(
              color: DaBaiTuColors.secondary,
              backgroundColor: DaBaiTuColors.surface,
              onRefresh: () => _session
                  .refreshSubscription()
                  .catchError((_) {}),
              child: LayoutBuilder(
                builder: (context, outer) {
                  final maxWidth = outer.maxWidth >= 900
                      ? 860.0
                      : outer.maxWidth;
                  return Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(maxWidth: maxWidth),
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final contentWidth =
                              (constraints.maxWidth - 40)
                                  .clamp(0.0, 820.0)
                                  .toDouble();
                          final twoCols = contentWidth >= 640;
                          final cardWidth = twoCols
                              ? (contentWidth - 12) / 2
                              : contentWidth;
                          return ListView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            padding: daBaiTuPagePadding(context),
                            children: [
                              Row(
                                children: [
                                  if (widget.onBack != null)
                                    IconButton(
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(
                                        minWidth: 32,
                                        minHeight: 32,
                                      ),
                                      onPressed: widget.onBack,
                                      icon: const Icon(
                                        Icons.arrow_back_ios_new_rounded,
                                        color: DaBaiTuColors.text,
                                        size: 20,
                                      ),
                                    ),
                                  if (widget.onBack != null)
                                    const SizedBox(width: 6),
                                  const Text(
                                    '使用说明',
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                      color: DaBaiTuColors.text,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                '快速上手与使用指引',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: DaBaiTuColors.muted,
                                ),
                              ),
                              const SizedBox(height: 16),
                              if (sub == null)
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 40),
                                  child: Center(
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.4,
                                      color: DaBaiTuColors.secondary,
                                    ),
                                  ),
                                )
                              else ...[
                                for (final section in clientSections) ...[
                                  _StartSectionCard(section: section),
                                  const SizedBox(height: 12),
                                ],
                                if (twoCols)
                                  Wrap(
                                    spacing: 12,
                                    runSpacing: 12,
                                    children: [
                                      SizedBox(
                                        width: cardWidth,
                                        child: _OnlineNodesCard(
                                          count: onlineNodes,
                                        ),
                                      ),
                                      SizedBox(
                                        width: cardWidth,
                                        child: _RegionCard(regions: regions),
                                      ),
                                      SizedBox(
                                        width: cardWidth,
                                        child: _ServiceCard(
                                          title: '可用的 AI 服务',
                                          services: ai,
                                        ),
                                      ),
                                      SizedBox(
                                        width: cardWidth,
                                        child: _ServiceCard(
                                          title: '可看的流媒体',
                                          services: streaming,
                                        ),
                                      ),
                                    ],
                                  )
                                else ...[
                                  _OnlineNodesCard(count: onlineNodes),
                                  const SizedBox(height: 12),
                                  _RegionCard(regions: regions),
                                  const SizedBox(height: 12),
                                  _ServiceCard(
                                    title: '可用的 AI 服务',
                                    services: ai,
                                  ),
                                  const SizedBox(height: 12),
                                  _ServiceCard(
                                    title: '可看的流媒体',
                                    services: streaming,
                                  ),
                                ],
                                for (final section in otherSections) ...[
                                  const SizedBox(height: 12),
                                  _StartSectionCard(section: section),
                                ],
                              ],
                            ],
                          );
                        },
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}

List<String> _stringList(Object? value) {
  if (value is! List) return const [];
  return [
    for (final item in value)
      if (item != null && '$item'.trim().isNotEmpty) '$item',
  ];
}

bool _isClientDownloadSection(Map<String, dynamic> section) {
  final title = '${section['title'] ?? ''}';
  if (title.contains('客户端下载')) return true;
  final items = section['items'];
  return items is List &&
      items.any((item) => item is Map && item['download'] == true);
}

List<Map<String, dynamic>> _futureSections(Object? value) {
  if (value is! List) return const [];
  return [
    for (final item in value)
      if (item is Map) item.cast<String, dynamic>(),
  ];
}

class _OnlineNodesCard extends StatelessWidget {
  const _OnlineNodesCard({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: const BoxDecoration(
              color: DaBaiTuColors.success,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Color(0x663DDC97),
                  blurRadius: 8,
                  spreadRadius: 2,
                ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                '在线节点',
                style: TextStyle(fontSize: 12, color: DaBaiTuColors.muted),
              ),
              const SizedBox(height: 2),
              Text(
                '$count',
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: DaBaiTuColors.text,
                  height: 1.15,
                ),
              ),
            ],
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: DaBaiTuColors.success.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: DaBaiTuColors.success.withValues(alpha: 0.4),
              ),
            ),
            child: const Text(
              '实时在线',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: DaBaiTuColors.success,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RegionCard extends StatelessWidget {
  const _RegionCard({required this.regions});

  final List<String> regions;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _CardTitle(title: '支持的国家 / 地区'),
          const SizedBox(height: 12),
          if (regions.isEmpty)
            const Text(
              '暂无数据',
              style: TextStyle(fontSize: 12, color: DaBaiTuColors.muted),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final region in regions)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0x1F4AA8FF),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0x334AA8FF)),
                    ),
                    child: Text(
                      region,
                      style: const TextStyle(
                        fontSize: 12,
                        color: DaBaiTuColors.text,
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _ServiceCard extends StatelessWidget {
  const _ServiceCard({required this.title, required this.services});

  final String title;
  final List<String> services;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _CardTitle(title: title),
          const SizedBox(height: 12),
          if (services.isEmpty)
            const Text(
              '暂无数据',
              style: TextStyle(fontSize: 12, color: DaBaiTuColors.muted),
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (final name in services)
                  _ServiceChip(name: name),
              ],
            ),
        ],
      ),
    );
  }
}

class _ServiceChip extends StatelessWidget {
  const _ServiceChip({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final meta = _serviceMeta[name];
    final color = meta?.$1 ?? DaBaiTuColors.primary;
    final label = meta?.$2 ??
        (name.length <= 2 ? name.toUpperCase() : name.substring(0, 2).toUpperCase());
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x1FFFFFFF)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(7),
            ),
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            name,
            style: const TextStyle(
              fontSize: 12.5,
              color: DaBaiTuColors.text,
            ),
          ),
        ],
      ),
    );
  }
}

class _CardTitle extends StatelessWidget {
  const _CardTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        fontSize: 14.5,
        fontWeight: FontWeight.w700,
        color: DaBaiTuColors.text,
      ),
    );
  }
}

/// 预留后续板块渲染：客户端下载、媒体 App 下载、视频媒体地址、使用教程等。
/// 后端在 subscription['start_sections'] 返回 [{title, items:[{title, desc, url}]}] 即可自动展示。
class _StartSectionCard extends StatelessWidget {
  const _StartSectionCard({required this.section});

  final Map<String, dynamic> section;

  @override
  Widget build(BuildContext context) {
    final title = '${section['title'] ?? ''}'.trim();
    final itemsRaw = section['items'];
    final items = itemsRaw is List
        ? itemsRaw.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList()
        : const <Map<String, dynamic>>[];
    if (title.isEmpty && items.isEmpty) return const SizedBox.shrink();
    return GlassCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title.isNotEmpty) _CardTitle(title: title),
          if (items.isNotEmpty) const SizedBox(height: 10),
          for (final (index, item) in items.indexed) ...[
            if (index > 0) const Divider(height: 18, color: Color(0x1FFFFFFF)),
            _StartLinkRow(item: item),
          ],
        ],
      ),
    );
  }
}

class _StartLinkRow extends StatelessWidget {
  const _StartLinkRow({required this.item});

  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final title = '${item['title'] ?? ''}'.trim();
    final desc = '${item['desc'] ?? item['description'] ?? ''}'.trim();
    final url = '${item['url'] ?? ''}'.trim();
    final hasUrl = url.startsWith('http://') || url.startsWith('https://');
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: hasUrl
          ? () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)
          : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title.isEmpty ? url : title,
                    style: const TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: DaBaiTuColors.text,
                    ),
                  ),
                  if (desc.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      desc,
                      style: const TextStyle(
                        fontSize: 12,
                        color: DaBaiTuColors.muted,
                        height: 1.4,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (hasUrl) ...[
              const SizedBox(width: 8),
              const Icon(
                Icons.open_in_new_rounded,
                size: 16,
                color: DaBaiTuColors.secondary,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
