import 'package:dabaitu_clash/dabaitu/api.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dabaitu_clash/dabaitu/api.dart';
import 'package:dabaitu_clash/dabaitu/legal.dart';
import 'package:dabaitu_clash/dabaitu/pages/start_page.dart';
import 'package:dabaitu_clash/dabaitu/session.dart';
import 'package:dabaitu_clash/dabaitu/theme.dart';
import 'package:dabaitu_clash/dabaitu/updater.dart';
import 'package:dabaitu_clash/dabaitu/version.dart';
import 'package:dabaitu_clash/dabaitu/widgets.dart';
import 'package:dabaitu_clash/enum/enum.dart';
import 'package:dabaitu_clash/providers/providers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

enum _ProfileSubPage {
  none,
  about,
  disclaimer,
  announcements,
  consultations,
  devices,
  guide,
}

const _modeLabels = <Mode, String>{
  Mode.rule: '规则',
  Mode.global: '全局',
  Mode.direct: '直连',
};

class _ModeSelector extends StatelessWidget {
  const _ModeSelector({required this.mode, required this.onChanged});

  final Mode mode;
  final ValueChanged<Mode> onChanged;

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
                onTap: item != mode ? () => onChanged(item) : null,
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
                    _modeLabels[item] ?? item.name,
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

class ProfilePage extends StatefulWidget {
  const ProfilePage({
    super.key,
    this.openAnnouncementsRequest,
    this.closeSubPageRequest,
    this.onSubPageChanged,
  });

  final ValueListenable<int>? openAnnouncementsRequest;
  final ValueListenable<int>? closeSubPageRequest;
  final ValueChanged<bool>? onSubPageChanged;

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _session = DaBaiTuSession.instance;
  _ProfileSubPage _subPage = _ProfileSubPage.none;
  bool _confirmLogout = false;
  bool _modeExpanded = false;

  @override
  void initState() {
    super.initState();
    widget.openAnnouncementsRequest?.addListener(_onOpenAnnouncementsRequest);
    widget.closeSubPageRequest?.addListener(_onCloseSubPageRequest);
  }

  @override
  void didUpdateWidget(covariant ProfilePage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.openAnnouncementsRequest != widget.openAnnouncementsRequest) {
      oldWidget.openAnnouncementsRequest?.removeListener(
        _onOpenAnnouncementsRequest,
      );
      widget.openAnnouncementsRequest?.addListener(
        _onOpenAnnouncementsRequest,
      );
    }
    if (oldWidget.onSubPageChanged != widget.onSubPageChanged) {
      widget.onSubPageChanged?.call(_subPage != _ProfileSubPage.none);
    }
    if (oldWidget.closeSubPageRequest != widget.closeSubPageRequest) {
      oldWidget.closeSubPageRequest?.removeListener(_onCloseSubPageRequest);
      widget.closeSubPageRequest?.addListener(_onCloseSubPageRequest);
    }
  }

  @override
  void dispose() {
    widget.openAnnouncementsRequest?.removeListener(
      _onOpenAnnouncementsRequest,
    );
    widget.closeSubPageRequest?.removeListener(_onCloseSubPageRequest);
    super.dispose();
  }

  void _setSubPage(_ProfileSubPage page) {
    if (!mounted || _subPage == page) return;
    setState(() => _subPage = page);
    widget.onSubPageChanged?.call(_subPage != _ProfileSubPage.none);
  }

  void _closeSubPage() => _setSubPage(_ProfileSubPage.none);

  void _onCloseSubPageRequest() {
    if (!mounted) return;
    _closeSubPage();
  }

  void _onOpenAnnouncementsRequest() {
    if (!mounted) return;
    _setSubPage(_ProfileSubPage.announcements);
    _session.loadAnnouncements();
  }

  Widget _buildModeCard() {
    return Consumer(
      builder: (context, ref, _) {
        final mode = ref.watch(
          patchClashConfigProvider.select((state) => state.mode),
        );
        final hint = switch (mode) {
          Mode.rule => '默认使用规则模式，国内直连、国外走代理，一般无需修改。',
          Mode.global => '所有流量都走代理，可能影响国内应用速度和流量消耗。',
          Mode.direct => '所有流量都不走代理，仅适合本地测试，正常使用请切回规则。',
        };
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: GlassCard(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
            radius: 18,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _modeExpanded = !_modeExpanded),
                  child: Row(
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: DaBaiTuColors.secondary.withValues(
                            alpha: 0.14,
                          ),
                        ),
                        child: const Icon(
                          Icons.tune_rounded,
                          size: 19,
                          color: DaBaiTuColors.secondary,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              '代理模式',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: DaBaiTuColors.text,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '当前：${_modeLabels[mode] ?? ''}模式',
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: DaBaiTuColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(
                        _modeExpanded
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        color: DaBaiTuColors.muted,
                        size: 20,
                      ),
                    ],
                  ),
                ),
                if (_modeExpanded) ...[
                  const SizedBox(height: 10),
                  Padding(
                    padding: const EdgeInsets.only(left: 50),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          hint,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: DaBaiTuColors.muted,
                            height: 1.5,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _ModeSelector(
                          mode: mode,
                          onChanged: (next) {
                            ref
                                .read(setupActionProvider.notifier)
                                .changeMode(next);
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _logout() async {
    setState(() => _confirmLogout = false);
    await _session.logout();
  }

  @override
  Widget build(BuildContext context) {
    return DaBaiTuBackground(
      child: SafeArea(
        bottom: false,
        child: AnimatedBuilder(
          animation: _session,
          builder: (context, _) {
            if (_subPage == _ProfileSubPage.about) {
              return _AboutPage(
                onBack: _closeSubPage,
              );
            }
            if (_subPage == _ProfileSubPage.disclaimer) {
              return _DisclaimerPage(
                onBack: _closeSubPage,
              );
            }
            if (_subPage == _ProfileSubPage.announcements) {
              return _AnnouncementsPage(
                announcements: _session.announcements,
                onBack: _closeSubPage,
              );
            }
            if (_subPage == _ProfileSubPage.consultations) {
              return _ConsultationsPage(
                session: _session,
                onBack: _closeSubPage,
              );
            }
            if (_subPage == _ProfileSubPage.devices) {
              return _DevicesPage(
                session: _session,
                onBack: _closeSubPage,
              );
            }
            if (_subPage == _ProfileSubPage.guide) {
              return StartPage(onBack: _closeSubPage);
            }
            return _buildMain(context);
          },
        ),
      ),
    );
  }

  Widget _buildMain(BuildContext context) {
    final email = _session.email;
    final initial = email.isNotEmpty
        ? email.substring(0, 1).toUpperCase()
        : 'D';
    final statusLabel = switch (_session.subscriptionStatus) {
      'active' => '套餐生效中',
      'exhausted' => '流量已用尽',
      'expired' => '套餐已到期',
      'pending_pool' => '等待分配节点',
      _ => '未购买套餐',
    };
    return DaBaiTuPage(
      child: ListView(
        padding: daBaiTuPagePadding(context),
        children: [
          const Text(
            '我的',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: DaBaiTuColors.text,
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
        GlassCard(
          padding: const EdgeInsets.all(18),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0x336D5EFC), Color(0x1AFF6EA9)],
          ),
          child: Row(
            children: [
              Container(
                width: 54,
                height: 54,
                alignment: Alignment.center,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [DaBaiTuColors.primary, DaBaiTuColors.secondary],
                  ),
                ),
                child: Text(
                  initial,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      email.isEmpty ? 'DaBaiTu 用户' : email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: DaBaiTuColors.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _session.planName == null
                          ? statusLabel
                          : '${_session.planName} · $statusLabel',
                      style: const TextStyle(
                        fontSize: 12,
                        color: DaBaiTuColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const DaBaiTuLogo(size: 34),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _MenuItem(
          icon: Icons.campaign_outlined,
          title: '系统公告',
          subtitle: _session.announcements.isEmpty
              ? '暂无公告'
              : '${_session.announcements.length} 条公告',
          onTap: () => _setSubPage(_ProfileSubPage.announcements),
        ),
        _MenuItem(
          icon: Icons.support_agent_rounded,
          title: '咨询服务',
          subtitle: _session.isAdmin ? '查看并回复用户咨询' : '提交问题与查看回复',
          onTap: () {
            _setSubPage(_ProfileSubPage.consultations);
            _session.loadConsultations(page: 1);
          },
        ),
        _MenuItem(
          icon: Icons.menu_book_outlined,
          title: '使用说明',
          subtitle: '快速上手与使用指引',
          onTap: () => _setSubPage(_ProfileSubPage.guide),
        ),
        _MenuItem(
          icon: Icons.devices_outlined,
          title: '设备管理',
          subtitle: _session.maxDevices > 0
              ? '最多同时使用 ${_session.maxDevices} 台设备'
              : '管理已绑定的登录设备',
          onTap: () {
            _setSubPage(_ProfileSubPage.devices);
            _session.loadDevices();
          },
        ),
        _buildModeCard(),
        _MenuItem(
          icon: Icons.gavel_outlined,
          title: '免责声明与用户条款',
          subtitle: '使用前请仔细阅读',
          onTap: () => _setSubPage(_ProfileSubPage.disclaimer),
        ),
        const SizedBox(height: 10),
        _MenuItem(
          icon: Icons.auto_awesome_outlined,
          title: '关于 DaBaiTu',
          subtitle: '版本 ${_versionText()}',
          onTap: () => _setSubPage(_ProfileSubPage.about),
        ),
        const SizedBox(height: 10),
        _MenuItem(
          icon: Icons.logout_rounded,
          title: '退出登录',
          subtitle: '退出后将断开代理并清除本地数据',
          color: DaBaiTuColors.danger,
          onTap: () => setState(() => _confirmLogout = true),
        ),
        if (_confirmLogout) ...[
          const SizedBox(height: 10),
          GlassCard(
            borderColor: DaBaiTuColors.danger.withValues(alpha: 0.5),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    '确定退出登录吗？',
                    style: TextStyle(fontSize: 13, color: DaBaiTuColors.text),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => _confirmLogout = false),
                  child: const Text('取消'),
                ),
                TextButton(
                  onPressed: _logout,
                  child: const Text(
                    '确认退出',
                    style: TextStyle(color: DaBaiTuColors.danger),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 22),
        Center(
          child: Text(
            'DaBaiTu · dabaitu.org',
            style: const TextStyle(fontSize: 11, color: Color(0x669AA6D4)),
          ),
        ),
      ],
      ),
    );
  }

  String _versionText() {
    try {
      return daBaiTuVersionLabel();
    } catch (_) {
      return '';
    }
  }
}

class _MenuItem extends StatelessWidget {
  const _MenuItem({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final foreground = color ?? DaBaiTuColors.text;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        radius: 18,
        onTap: onTap,
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: (color ?? DaBaiTuColors.secondary).withValues(
                  alpha: 0.14,
                ),
              ),
              child: Icon(
                icon,
                size: 19,
                color: color ?? DaBaiTuColors.secondary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: foreground,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: DaBaiTuColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              color: DaBaiTuColors.muted,
              size: 20,
            ),
          ],
        ),
      ),
    );
  }
}

class _SubPageHeader extends StatelessWidget {
  const _SubPageHeader({required this.title, this.onBack});

  final String title;
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return DaBaiTuPage(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 20, 12),
        child: Row(
          children: [
            if (onBack != null)
              IconButton(
                onPressed: onBack,
                icon: const Icon(
                  Icons.arrow_back_ios_new_rounded,
                  color: DaBaiTuColors.text,
                  size: 20,
                ),
              ),
            Text(
              title,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: DaBaiTuColors.text,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AboutPage extends StatelessWidget {
  const _AboutPage({required this.onBack});

  final VoidCallback onBack;

  String _version() {
    try {
      return daBaiTuVersionLabel();
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _SubPageHeader(title: '关于 DaBaiTu', onBack: onBack),
        Expanded(
          child: DaBaiTuPage(
            child: ListView(
            padding: daBaiTuPagePadding(context, top: 6),
            children: [
              const SizedBox(height: 10),
              const Center(child: DaBaiTuLogo(size: 86)),
              const SizedBox(height: 16),
              const Text(
                'DaBaiTu',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                  color: DaBaiTuColors.text,
                  letterSpacing: 1,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '版本 ${_version()}',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 12,
                  color: DaBaiTuColors.muted,
                ),
              ),
              const SizedBox(height: 20),
              GlassCard(
                child: Text(
                  daBaiTuAboutDesc,
                  style: const TextStyle(
                    fontSize: 13,
                    color: DaBaiTuColors.text,
                    height: 1.7,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              GlassCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Column(
                  children: [
                    _AboutRow(
                      label: '官方网站',
                      value: daBaiTuWebsite,
                      onTap: () => launchUrl(
                        Uri.parse(daBaiTuWebsite),
                        mode: LaunchMode.externalApplication,
                      ),
                    ),
                    const Divider(height: 20, color: Color(0x1FFFFFFF)),
                    const _AboutRow(label: '客户端', value: 'DaBaiTu 官方客户端'),
                    const Divider(height: 20, color: Color(0x1FFFFFFF)),
                    AnimatedBuilder(
                      animation: DaBaiTuUpdater.instance,
                      builder: (context, _) {
                        final updater = DaBaiTuUpdater.instance;
                        final value = switch (updater.status) {
                          UpdateStatus.checking => '正在检查更新...',
                          UpdateStatus.downloading =>
                            '正在下载更新 ${updater.progressText}',
                          UpdateStatus.ready =>
                            '发现新版本 ${updater.latest?.displayVersion ?? ''}，点击安装',
                          UpdateStatus.installing => '正在启动安装...',
                          UpdateStatus.available =>
                            '发现新版本 ${updater.latest?.displayVersion ?? ''}',
                          UpdateStatus.error => updater.message ?? '检查更新失败',
                          UpdateStatus.idle => '当前版本 ${_version()}',
                        };
                        return _AboutRow(
                          label: '软件更新',
                          value: value,
                          onTap: () => DaBaiTuUpdater.instance.manualCheck(),
                        );
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              const Center(
                child: Text(
                  'Copyright © 2026 DaBaiTu',
                  style: TextStyle(fontSize: 11, color: Color(0x669AA6D4)),
                ),
              ),
            ],
          ),
          ),
        ),
      ],
    );
  }
}

class _AboutRow extends StatelessWidget {
  const _AboutRow({required this.label, required this.value, this.onTap});

  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 13, color: DaBaiTuColors.muted),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: onTap != null
                    ? DaBaiTuColors.secondary
                    : DaBaiTuColors.text,
              ),
            ),
          ),
          if (onTap != null)
            const Padding(
              padding: EdgeInsets.only(left: 4),
              child: Icon(
                Icons.open_in_new_rounded,
                size: 14,
                color: DaBaiTuColors.secondary,
              ),
            ),
        ],
      ),
    );
  }
}

class _DisclaimerPage extends StatelessWidget {
  const _DisclaimerPage({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _SubPageHeader(title: '免责声明与用户条款', onBack: onBack),
        Expanded(
          child: DaBaiTuPage(
            child: ListView(
            padding: daBaiTuPagePadding(context, top: 6),
            children: [
              GlassCard(
                child: Text(
                  daBaiTuDisclaimerIntro,
                  style: const TextStyle(
                    fontSize: 13,
                    color: DaBaiTuColors.text,
                    height: 1.7,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              for (final (index, section) in daBaiTuDisclaimerSections.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: GlassCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 26,
                              height: 26,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: DaBaiTuColors.primary.withValues(
                                  alpha: 0.25,
                                ),
                              ),
                              child: Text(
                                '${index + 1}',
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: DaBaiTuColors.text,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                section.title,
                                style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: DaBaiTuColors.text,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(
                          section.content,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: DaBaiTuColors.muted,
                            height: 1.7,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          ),
        ),
      ],
    );
  }
}

class _DevicesPage extends StatelessWidget {
  const _DevicesPage({required this.session, required this.onBack});

  final DaBaiTuSession session;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _SubPageHeader(title: '设备管理', onBack: onBack),
        Expanded(
          child: DaBaiTuPage(
            child: ListView(
            padding: daBaiTuPagePadding(context, top: 6),
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  session.maxDevices > 0
                      ? '当前账号最多允许 ${session.maxDevices} 台设备同时在线，超出时最早登录的设备会被挤掉，可在此解绑旧设备。'
                      : '当前账号不限制设备数量，以下为已记录的使用设备。',
                  style: const TextStyle(
                    fontSize: 12,
                    color: DaBaiTuColors.muted,
                    height: 1.5,
                  ),
                ),
              ),
              if (session.devices.isEmpty)
                const GlassCard(
                  child: Center(
                    child: Text(
                      '暂无设备记录',
                      style: TextStyle(
                        color: DaBaiTuColors.muted,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
              for (final device in session.devices)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: GlassCard(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          (device['platform'] as String? ?? '').contains(
                                'android',
                              )
                              ? Icons.android_rounded
                              : Icons.computer_rounded,
                          size: 22,
                          color: DaBaiTuColors.secondary,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${device['name'] ?? device['platform'] ?? '未知设备'}${device['current'] == true ? '（当前设备）' : ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: DaBaiTuColors.text,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                '最近使用：${formatDateTime(fromUnixSeconds(device['last_seen_at'] as num?))}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: DaBaiTuColors.muted,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (device['current'] != true)
                          TextButton(
                            onPressed: () async {
                              final id = device['device_id'] as String?;
                              if (id == null) return;
                              try {
                                await session.removeDevice(id);
                                session.showNotice('已解绑设备');
                              } catch (error) {
                                session.showNotice('$error');
                              }
                            },
                            child: const Text(
                              '解绑',
                              style: TextStyle(color: DaBaiTuColors.danger),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          ),
        ),
      ],
    );
  }
}

class _AnnouncementsPage extends StatelessWidget {
  const _AnnouncementsPage({required this.announcements, required this.onBack});

  final List<Map<String, dynamic>> announcements;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _SubPageHeader(title: '系统公告', onBack: onBack),
        Expanded(
          child: DaBaiTuPage(
            child: announcements.isEmpty
              ? const Center(
                  child: Text(
                    '暂无公告',
                    style: TextStyle(color: DaBaiTuColors.muted, fontSize: 13),
                  ),
                )
              : ListView.separated(
                  padding: daBaiTuPagePadding(context, top: 6),
                  itemCount: announcements.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final item = announcements[index];
                    final title = item['title'] as String? ?? '系统公告';
                    final content = item['content'] as String? ?? '';
                    final downloadUrl =
                        (item['download_url'] as String? ?? '').trim();
                    final hasDownload =
                        downloadUrl.startsWith('http://') ||
                        downloadUrl.startsWith('https://');
                    final createdAt = fromUnixSeconds(
                      item['created_at'] as num?,
                    );
                    return GlassCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                              color: DaBaiTuColors.text,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            formatDateTime(createdAt),
                            style: const TextStyle(
                              fontSize: 11,
                              color: DaBaiTuColors.muted,
                            ),
                          ),
                          const SizedBox(height: 10),
                          Text(
                            content,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: DaBaiTuColors.muted,
                              height: 1.7,
                            ),
                          ),
                          if (hasDownload) ...[
                            const SizedBox(height: 12),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: OutlinedGlassButton(
                                label: '点击下载',
                                icon: Icons.download_rounded,
                                onPressed: () => launchUrl(
                                  Uri.parse(downloadUrl),
                                  mode: LaunchMode.externalApplication,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
            ),
        ),
      ],
    );
  }
}

class ReferralPage extends StatefulWidget {
  const ReferralPage({super.key, required this.session, this.onBack});

  final DaBaiTuSession session;
  final VoidCallback? onBack;

  @override
  State<ReferralPage> createState() => _ReferralPageState();
}

class _ReferralPageState extends State<ReferralPage> {
  final _amountController = TextEditingController();
  String _qrData = '';
  Uint8List? _qrBytes;
  bool _submitting = false;
  bool _picking = false;

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _pickQr() async {
    if (_picking) return;
    setState(() => _picking = true);
    try {
      final xFile = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        imageQuality: 85,
      );
      if (xFile == null) return;
      final bytes = await xFile.readAsBytes();
      var mime = xFile.mimeType ?? '';
      if (!mime.startsWith('image/')) {
        final lower = xFile.name.toLowerCase();
        if (lower.endsWith('.png')) {
          mime = 'image/png';
        } else if (lower.endsWith('.webp')) {
          mime = 'image/webp';
        } else {
          mime = 'image/jpeg';
        }
      }
      final data = 'data:$mime;base64,${base64Encode(bytes)}';
      if (data.length > 1500000) {
        widget.session.showNotice('收款码图片过大，请选择 1MB 以内的图片');
        return;
      }
      if (!mounted) return;
      setState(() {
        _qrData = data;
        _qrBytes = bytes;
      });
    } catch (error) {
      widget.session.showNotice('选择图片失败：$error');
    } finally {
      if (mounted) setState(() => _picking = false);
    }
  }

  Future<void> _submitWithdraw() async {
    if (_submitting) return;
    final session = widget.session;
    final amount = double.tryParse(_amountController.text.trim());
    if (amount == null || amount <= 0) {
      session.showNotice('请输入正确的提现金额');
      return;
    }
    final amountCents = (amount * 100).round();
    final data = session.referral;
    final minCents = (data?['min_withdraw_cents'] as num?)?.toInt() ?? 0;
    final balanceCents = (data?['balance_cents'] as num?)?.toInt() ?? 0;
    if (amountCents < minCents) {
      session.showNotice('最低提现金额为 ${formatMoney(minCents)}');
      return;
    }
    if (amountCents > balanceCents) {
      session.showNotice('提现金额超过可用佣金余额');
      return;
    }
    if (_qrData.isEmpty) {
      session.showNotice('请上传收款码');
      return;
    }
    setState(() => _submitting = true);
    try {
      await session.api.withdraw(amountCents: amountCents, qrImage: _qrData);
      if (!mounted) return;
      setState(() {
        _amountController.clear();
        _qrData = '';
        _qrBytes = null;
      });
      await session.loadReferral();
      session.showNotice('提现申请已提交，等待管理员审核');
    } catch (error) {
      session.showNotice(
        error is DaBaiTuApiException ? error.message : '提交失败，请稍后重试',
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _copy(String text, String tip) async {
    if (text.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    widget.session.showNotice(tip);
  }

  @override
  Widget build(BuildContext context) {
    final session = widget.session;
    return Column(
      children: [
        _SubPageHeader(title: '我的推广', onBack: widget.onBack),
        Expanded(
          child: AnimatedBuilder(
            animation: session,
            builder: (context, _) {
              final data = session.referral;
              return RefreshIndicator(
                color: DaBaiTuColors.secondary,
                backgroundColor: DaBaiTuColors.surface,
                onRefresh: () => session.loadReferral().catchError((_) {}),
                child: DaBaiTuPage(
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: daBaiTuPagePadding(context, top: 6),
                    children: [
                      if (session.notice != null) ...[
                        NoticeBanner(
                          message: session.notice!,
                          onDismiss: session.clearNotice,
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (data == null)
                        GlassCard(
                          child: Column(
                            children: [
                              const Text(
                                '正在加载推广信息…',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: DaBaiTuColors.muted,
                                ),
                              ),
                              const SizedBox(height: 12),
                              OutlinedGlassButton(
                                label: '重新加载',
                                icon: Icons.refresh_rounded,
                                onPressed: () => session.loadReferral(),
                              ),
                            ],
                          ),
                        )
                      else
                        ..._buildContent(session, data),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  List<Widget> _buildContent(
    DaBaiTuSession session,
    Map<String, dynamic> data,
  ) {
    final code = '${data['referral_code'] ?? ''}';
    final link = '${data['referral_link'] ?? ''}';
    final rate = (data['rate_percent'] as num?)?.toDouble() ?? 0;
    final minCents = (data['min_withdraw_cents'] as num?)?.toInt() ?? 0;
    final balance = (data['balance_cents'] as num?)?.toInt() ?? 0;
    final total = (data['total_cents'] as num?)?.toInt() ?? 0;
    final withdrawn = (data['withdrawn_cents'] as num?)?.toInt() ?? 0;
    final pending = (data['pending_withdraw_cents'] as num?)?.toInt() ?? 0;
    final referred = (data['referred_count'] as num?)?.toInt() ?? 0;
    final recordsRaw = data['records'];
    final records = recordsRaw is List
        ? recordsRaw
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList()
        : const <Map<String, dynamic>>[];
    final withdrawalsRaw = data['withdrawals'];
    final withdrawals = withdrawalsRaw is List
        ? withdrawalsRaw
              .whereType<Map>()
              .map((e) => e.cast<String, dynamic>())
              .toList()
        : const <Map<String, dynamic>>[];
    return [
      GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.link_rounded,
                  size: 18,
                  color: DaBaiTuColors.secondary,
                ),
                SizedBox(width: 6),
                Text(
                  '推广链接',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: DaBaiTuColors.text,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SelectableText(
              link.isEmpty ? '-' : link,
              style: const TextStyle(
                fontSize: 12,
                color: DaBaiTuColors.secondary,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              '好友打开链接注册会自动绑定邀请人，适合网页端注册使用',
              style: TextStyle(
                fontSize: 11.5,
                color: DaBaiTuColors.muted,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 10),
            OutlinedGlassButton(
              label: '复制推广链接',
              icon: Icons.link_rounded,
              onPressed: () => _copy(link, '推广链接已复制'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      GlassCard(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x336D5EFC), Color(0x1AFF6EA9)],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(
                  Icons.card_giftcard_outlined,
                  size: 18,
                  color: DaBaiTuColors.accent,
                ),
                SizedBox(width: 6),
                Text(
                  '推广码',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: DaBaiTuColors.text,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SelectableText(
              code.isEmpty ? '-' : code,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: DaBaiTuColors.text,
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              '好友在 App 注册页面填写此推广码即可绑定邀请人',
              style: TextStyle(
                fontSize: 11.5,
                color: DaBaiTuColors.muted,
                height: 1.4,
              ),
            ),
            const SizedBox(height: 10),
            OutlinedGlassButton(
              label: '复制推广码',
              icon: Icons.copy_rounded,
              onPressed: () => _copy(code, '推广码已复制'),
            ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      Text(
        '好友通过你的链接或推广码注册后，每次购买套餐并实际付款，你都可获得该笔实付金额 ${rate.toStringAsFixed(rate == rate.roundToDouble() ? 0 : 1)}% 的佣金；佣金可用于购买套餐、续费和升级抵扣，也可申请提现。',
        style: const TextStyle(
          fontSize: 12,
          color: DaBaiTuColors.muted,
          height: 1.5,
        ),
      ),
      const SizedBox(height: 12),
      LayoutBuilder(
        builder: (context, constraints) {
          final w = (constraints.maxWidth - 10) / 2;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              SizedBox(
                width: w,
                child: _RefStat(label: '可用佣金', value: formatMoney(balance)),
              ),
              SizedBox(
                width: w,
                child: _RefStat(label: '累计佣金', value: formatMoney(total)),
              ),
              SizedBox(
                width: w,
                child: _RefStat(label: '已提现', value: formatMoney(withdrawn)),
              ),
              SizedBox(
                width: w,
                child: _RefStat(
                  label: '待处理提现',
                  value: formatMoney(pending),
                ),
              ),
              SizedBox(
                width: w,
                child: _RefStat(label: '邀请人数', value: '$referred 人'),
              ),
            ],
          );
        },
      ),
      const SizedBox(height: 14),
      GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '申请提现',
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: DaBaiTuColors.text,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '最低提现 ${formatMoney(minCents)}，当前可提现 ${formatMoney(balance)}',
              style: const TextStyle(
                fontSize: 11.5,
                color: DaBaiTuColors.muted,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: const TextStyle(color: DaBaiTuColors.text),
              decoration: daBaiTuInputDecoration(
                hint: '提现金额（元）',
                prefixIcon: const Icon(
                  Icons.payments_outlined,
                  size: 20,
                  color: DaBaiTuColors.muted,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                OutlinedGlassButton(
                  label: _qrBytes == null ? '上传收款码' : '重新选择收款码',
                  icon: Icons.image_outlined,
                  onPressed: (_picking || _submitting) ? null : _pickQr,
                ),
                if (_qrBytes != null) ...[
                  const SizedBox(width: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(
                      _qrBytes!,
                      width: 56,
                      height: 56,
                      fit: BoxFit.cover,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),
            GradientButton(
              label: '提交提现申请',
              loading: _submitting,
              onPressed: _submitting ? null : _submitWithdraw,
            ),
          ],
        ),
      ),
      if (withdrawals.isNotEmpty) ...[
        const SizedBox(height: 14),
        const Text(
          '提现记录',
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            color: DaBaiTuColors.text,
          ),
        ),
        const SizedBox(height: 8),
        for (final item in withdrawals)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: GlassCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          formatMoney(item['amount_cents'] as num?),
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: DaBaiTuColors.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${formatDateTime(fromUnixSeconds(item['created_at'] as num?))}'
                          '${item['note'] != null ? ' · ${item['note']}' : ''}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: DaBaiTuColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    _withdrawStatusLabel(item['status'] as String?),
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: _withdrawStatusColor(item['status'] as String?),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
      if (records.isNotEmpty) ...[
        const SizedBox(height: 14),
        const Text(
          '佣金明细',
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w700,
            color: DaBaiTuColors.text,
          ),
        ),
        const SizedBox(height: 8),
        for (final item in records.take(20))
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: GlassCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _recordTypeLabel(item['type'] as String?),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: DaBaiTuColors.text,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${item['description'] ?? ''}'
                          '${(item['description'] ?? '').toString().isEmpty ? '' : ' · '}'
                          '${formatDateTime(fromUnixSeconds(item['created_at'] as num?))}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: DaBaiTuColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Text(
                    (item['amount_cents'] as num? ?? 0) >= 0
                        ? '+${formatMoney(item['amount_cents'] as num?)}'
                        : formatMoney(item['amount_cents'] as num?),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: (item['amount_cents'] as num? ?? 0) >= 0
                          ? DaBaiTuColors.success
                          : DaBaiTuColors.muted,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ];
  }

  String _recordTypeLabel(String? type) {
    return switch (type) {
      'earn' => '推广提成',
      'redeem' => '购买抵扣',
      'withdraw' => '提现',
      'refund' => '退回',
      'clawback' => '退款扣回',
      _ => type ?? '佣金',
    };
  }

  String _withdrawStatusLabel(String? status) {
    return switch (status) {
      'pending' => '待审核',
      'paid' => '已打款',
      'rejected' => '已驳回',
      _ => status ?? '',
    };
  }

  Color _withdrawStatusColor(String? status) {
    return switch (status) {
      'paid' => DaBaiTuColors.success,
      'rejected' => DaBaiTuColors.danger,
      _ => DaBaiTuColors.warning,
    };
  }
}

class _ConsultationsPage extends StatefulWidget {
  const _ConsultationsPage({required this.session, required this.onBack});

  final DaBaiTuSession session;
  final VoidCallback onBack;

  @override
  State<_ConsultationsPage> createState() => _ConsultationsPageState();
}

class _ConsultationsPageState extends State<_ConsultationsPage> {
  final _titleController = TextEditingController();
  final _contentController = TextEditingController();
  bool _submitting = false;

  @override
  void dispose() {
    _titleController.dispose();
    _contentController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final title = _titleController.text.trim();
    final content = _contentController.text.trim();
    final session = widget.session;
    if (title.isEmpty || content.isEmpty) {
      session.showNotice('请填写咨询标题和问题描述');
      return;
    }
    setState(() => _submitting = true);
    try {
      await session.submitConsultation(title: title, content: content);
      if (!mounted) return;
      _titleController.clear();
      _contentController.clear();
      session.showNotice('咨询已提交，等待管理员回复');
    } catch (error) {
      session.showNotice(
        error is DaBaiTuApiException ? error.message : '提交失败，请稍后重试',
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  Future<void> _delete(Map<String, dynamic> item) async {
    final id = (item['id'] as num?)?.toInt();
    if (id == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: DaBaiTuColors.surface,
        title: const Text(
          '删除咨询',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: DaBaiTuColors.text,
          ),
        ),
        content: Text(
          '确定删除咨询《${item['title'] ?? ''}》吗？',
          style: const TextStyle(color: DaBaiTuColors.text),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              '删除',
              style: TextStyle(color: DaBaiTuColors.danger),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.session.deleteConsultation(id);
      widget.session.showNotice('咨询已删除');
    } catch (error) {
      widget.session.showNotice(
        error is DaBaiTuApiException ? error.message : '删除失败，请稍后重试',
      );
    }
  }

  Future<void> _reply(Map<String, dynamic> item) async {
    final id = (item['id'] as num?)?.toInt();
    if (id == null) return;
    final controller = TextEditingController(text: '${item['reply'] ?? ''}');
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: DaBaiTuColors.surface,
        title: Text(
          '回复咨询',
          style: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: DaBaiTuColors.text,
          ),
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '用户：${item['email'] ?? item['username'] ?? ''}',
                style: const TextStyle(
                  fontSize: 12,
                  color: DaBaiTuColors.muted,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '标题：${item['title'] ?? ''}',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: DaBaiTuColors.text,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${item['content'] ?? ''}',
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  color: DaBaiTuColors.text,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                maxLines: 4,
                style: const TextStyle(color: DaBaiTuColors.text),
                decoration: daBaiTuInputDecoration(hint: '请输入回复内容'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(controller.text.trim()),
            child: const Text(
              '提交回复',
              style: TextStyle(
                color: DaBaiTuColors.secondary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    Future<void>.delayed(
      const Duration(milliseconds: 300),
      controller.dispose,
    );
    if (result == null) return;
    if (result.isEmpty) {
      widget.session.showNotice('回复内容不能为空');
      return;
    }
    try {
      await widget.session.replyConsultation(id, result);
      widget.session.showNotice('回复已提交');
    } catch (error) {
      widget.session.showNotice(
        error is DaBaiTuApiException ? error.message : '回复失败，请稍后重试',
      );
    }
  }

  String _statusLabel(String? status) => status == 'replied' ? '已回复' : '待回复';

  Color _statusColor(String? status) =>
      status == 'replied' ? DaBaiTuColors.success : DaBaiTuColors.warning;

  Widget _buildCard(Map<String, dynamic> item, bool isAdmin) {
    final title = '${item['title'] ?? '咨询'}';
    final content = '${item['content'] ?? ''}';
    final reply = '${item['reply'] ?? ''}';
    final status = item['status'] as String?;
    final statusColor = _statusColor(status);
    final createdAt = formatDateTime(
      fromUnixSeconds(item['created_at'] as num?),
    );
    final userText = isAdmin
        ? '${item['email'] ?? item['username'] ?? '用户'} · '
        : '';
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GlassCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: DaBaiTuColors.text,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: statusColor.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Text(
                    _statusLabel(status),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '$userText$createdAt',
              style: const TextStyle(
                fontSize: 11.5,
                color: DaBaiTuColors.muted,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              content,
              style: const TextStyle(
                fontSize: 12.5,
                color: DaBaiTuColors.text,
                height: 1.6,
              ),
            ),
            if (reply.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0x1A4AA8FF),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0x334AA8FF)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '官方回复',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: DaBaiTuColors.secondary,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      reply,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: DaBaiTuColors.text,
                        height: 1.6,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: isAdmin
                  ? OutlinedGlassButton(
                      label: '回复',
                      icon: Icons.reply_rounded,
                      onPressed: () => _reply(item),
                    )
                  : TextButton.icon(
                      onPressed: () => _delete(item),
                      icon: const Icon(
                        Icons.delete_outline_rounded,
                        size: 18,
                        color: DaBaiTuColors.danger,
                      ),
                      label: const Text(
                        '删除',
                        style: TextStyle(color: DaBaiTuColors.danger),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPager(DaBaiTuSession session) {
    final pageSize = session.consultationPageSize <= 0
        ? 50
        : session.consultationPageSize;
    final maxPage = session.consultationTotal <= 0
        ? 1
        : (session.consultationTotal + pageSize - 1) ~/ pageSize;
    final page = session.consultationPage.clamp(1, maxPage);
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      children: [
        TextButton.icon(
          onPressed: page > 1
              ? () => session.loadConsultations(page: page - 1)
              : null,
          icon: const Icon(Icons.chevron_left_rounded, size: 18),
          label: const Text('上一页'),
        ),
        Text(
          '第 $page / $maxPage 页',
          style: const TextStyle(fontSize: 12, color: DaBaiTuColors.muted),
        ),
        TextButton.icon(
          onPressed: page < maxPage
              ? () => session.loadConsultations(page: page + 1)
              : null,
          icon: const Icon(Icons.chevron_right_rounded, size: 18),
          label: const Text('下一页'),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _SubPageHeader(title: '咨询服务', onBack: widget.onBack),
        Expanded(
          child: AnimatedBuilder(
            animation: widget.session,
            builder: (context, _) {
              final session = widget.session;
              final isAdmin = session.isAdmin;
              final items = session.consultations;
              return RefreshIndicator(
                color: DaBaiTuColors.secondary,
                backgroundColor: DaBaiTuColors.surface,
                onRefresh: () =>
                    session.loadConsultations().catchError((_) {}),
                child: DaBaiTuPage(
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: daBaiTuPagePadding(context, top: 6),
                    children: [
                      if (session.notice != null) ...[
                        NoticeBanner(
                          message: session.notice!,
                          onDismiss: session.clearNotice,
                        ),
                        const SizedBox(height: 14),
                      ],
                      if (isAdmin) ...[
                        Text(
                          '管理员视图：仅显示待回复咨询，共 ${session.consultationTotal} 条',
                          style: const TextStyle(
                            fontSize: 12,
                            color: DaBaiTuColors.muted,
                          ),
                        ),
                        const SizedBox(height: 8),
                        _buildPager(session),
                        const SizedBox(height: 10),
                      ] else ...[
                        GlassCard(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                '提交咨询',
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                  color: DaBaiTuColors.text,
                                ),
                              ),
                              const SizedBox(height: 10),
                              TextField(
                                controller: _titleController,
                                maxLength: 120,
                                style: const TextStyle(
                                  color: DaBaiTuColors.text,
                                ),
                                decoration: daBaiTuInputDecoration(
                                  hint: '咨询标题',
                                ),
                              ),
                              const SizedBox(height: 8),
                              TextField(
                                controller: _contentController,
                                maxLines: 4,
                                maxLength: 5000,
                                style: const TextStyle(
                                  color: DaBaiTuColors.text,
                                ),
                                decoration: daBaiTuInputDecoration(
                                  hint: '请描述你遇到的问题',
                                ),
                              ),
                              const SizedBox(height: 4),
                              GradientButton(
                                label: '提交咨询',
                                height: 46,
                                loading: _submitting,
                                onPressed: _submitting ? null : _submit,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Text(
                          '我的咨询记录',
                          style: TextStyle(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: DaBaiTuColors.text,
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (items.isEmpty)
                        GlassCard(
                          child: Center(
                            child: Text(
                              isAdmin ? '暂无待回复咨询' : '暂无咨询记录',
                              style: const TextStyle(
                                color: DaBaiTuColors.muted,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        )
                      else
                        for (final item in items) _buildCard(item, isAdmin),
                      if (isAdmin && items.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        _buildPager(session),
                      ],
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _RefStat extends StatelessWidget {
  const _RefStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 11.5, color: DaBaiTuColors.muted),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: DaBaiTuColors.text,
            ),
          ),
        ],
      ),
    );
  }
}
