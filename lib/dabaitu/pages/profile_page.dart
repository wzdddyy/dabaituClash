import 'package:dabaitu_clash/dabaitu/api.dart';
import 'package:dabaitu_clash/dabaitu/legal.dart';
import 'package:dabaitu_clash/dabaitu/session.dart';
import 'package:dabaitu_clash/dabaitu/theme.dart';
import 'package:dabaitu_clash/dabaitu/widgets.dart';
import 'package:dabaitu_clash/state.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

enum _ProfileSubPage { none, about, disclaimer, announcements, devices }

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  final _session = DaBaiTuSession.instance;
  _ProfileSubPage _subPage = _ProfileSubPage.none;
  bool _confirmLogout = false;
  bool _confirmReset = false;
  bool _resetting = false;

  String _errorText(Object error) {
    if (error is DaBaiTuApiException) return error.message;
    return '操作失败，请稍后重试';
  }

  Future<void> _resetSubscription() async {
    if (_resetting) return;
    setState(() {
      _resetting = true;
      _confirmReset = false;
    });
    try {
      await _session.api.resetSubscription();
      await _session.refreshSubscription();
      _session.showNotice('订阅地址已重置，旧订阅地址已失效');
    } catch (error) {
      _session.showNotice(_errorText(error));
    } finally {
      if (mounted) setState(() => _resetting = false);
    }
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
                onBack: () => setState(() => _subPage = _ProfileSubPage.none),
              );
            }
            if (_subPage == _ProfileSubPage.disclaimer) {
              return _DisclaimerPage(
                onBack: () => setState(() => _subPage = _ProfileSubPage.none),
              );
            }
            if (_subPage == _ProfileSubPage.announcements) {
              return _AnnouncementsPage(
                announcements: _session.announcements,
                onBack: () => setState(() => _subPage = _ProfileSubPage.none),
              );
            }
            if (_subPage == _ProfileSubPage.devices) {
              return _DevicesPage(
                session: _session,
                onBack: () => setState(() => _subPage = _ProfileSubPage.none),
              );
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
          onTap: () => setState(() => _subPage = _ProfileSubPage.announcements),
        ),
        _MenuItem(
          icon: Icons.devices_outlined,
          title: '设备管理',
          subtitle: _session.maxDevices > 0
              ? '最多同时使用 ${_session.maxDevices} 台设备'
              : '管理已绑定的登录设备',
          onTap: () {
            setState(() => _subPage = _ProfileSubPage.devices);
            _session.loadDevices();
          },
        ),
        _MenuItem(
          icon: Icons.auto_awesome_outlined,
          title: '关于 DaBaiTu',
          subtitle: '版本 ${_versionText()}',
          onTap: () => setState(() => _subPage = _ProfileSubPage.about),
        ),
        _MenuItem(
          icon: Icons.gavel_outlined,
          title: '免责声明与用户条款',
          subtitle: '使用前请仔细阅读',
          onTap: () => setState(() => _subPage = _ProfileSubPage.disclaimer),
        ),
        _MenuItem(
          icon: Icons.refresh_rounded,
          title: _resetting ? '正在重置订阅地址…' : '重置订阅地址',
          subtitle: '怀疑订阅地址泄漏时可重置，旧地址立即失效',
          onTap: _resetting ? null : () => setState(() => _confirmReset = true),
        ),
        if (_confirmReset) ...[
          const SizedBox(height: 10),
          GlassCard(
            borderColor: DaBaiTuColors.warning.withValues(alpha: 0.5),
            child: Row(
              children: [
                const Expanded(
                  child: Text(
                    '确定要重置订阅地址吗？重置后所有设备需要重新拉取配置。',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: DaBaiTuColors.text,
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                TextButton(
                  onPressed: () => setState(() => _confirmReset = false),
                  child: const Text('取消'),
                ),
                TextButton(
                  onPressed: _resetSubscription,
                  child: const Text(
                    '确认重置',
                    style: TextStyle(color: DaBaiTuColors.warning),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 10),
        _MenuItem(
          icon: Icons.logout_rounded,
          title: '退出登录',
          subtitle: '退出后将断开代理并清除本地订阅',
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
      return _daBaiTuVersionLabel();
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
  const _SubPageHeader({required this.title, required this.onBack});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return DaBaiTuPage(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 20, 12),
        child: Row(
          children: [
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

String _daBaiTuVersionLabel() {
  final info = globalState.packageInfo;
  var seq = const String.fromEnvironment('APP_BUILD_SEQ').trim();
  var rev = const String.fromEnvironment('APP_BUILD_REV').trim();
  var time = const String.fromEnvironment('APP_BUILD_TIME').trim();
  final buildNumber = info.buildNumber.trim();
  final numericBuild = RegExp(r'^\d{10}$').hasMatch(buildNumber);
  if (seq.isEmpty) {
    if (numericBuild) {
      final tail = int.parse(buildNumber.substring(8));
      seq = '${tail > 0 ? tail : 1}';
    } else {
      seq = '1';
    }
  }
  if (rev.isEmpty) rev = '1';
  if (time.isEmpty && numericBuild) time = '${buildNumber}00';
  final base = 'v${info.version}.$seq-r$rev';
  return time.isEmpty ? base : '$base-$time';
}

class _AboutPage extends StatelessWidget {
  const _AboutPage({required this.onBack});

  final VoidCallback onBack;

  String _version() {
    try {
      return _daBaiTuVersionLabel();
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
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 40),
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
                    const _AboutRow(label: '服务支持', value: '请在官网登录后联系在线咨询'),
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
          const Spacer(),
          Text(
            value,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: onTap != null
                  ? DaBaiTuColors.secondary
                  : DaBaiTuColors.text,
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
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 40),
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
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 40),
            children: [
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(
                  session.maxDevices > 0
                      ? '当前套餐最多允许 ${session.maxDevices} 台设备使用订阅，超出时新设备无法获取配置，可在此解绑旧设备。'
                      : '当前套餐不限制设备数量，以下为已记录的使用设备。',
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
                  padding: const EdgeInsets.fromLTRB(20, 6, 20, 40),
                  itemCount: announcements.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) {
                    final item = announcements[index];
                    final title = item['title'] as String? ?? '系统公告';
                    final content = item['content'] as String? ?? '';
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
