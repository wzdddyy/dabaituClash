import 'dart:io' show Platform;

import 'package:dabaitu_clash/dabaitu/pages/auth_page.dart';
import 'package:dabaitu_clash/dabaitu/pages/home_page.dart';
import 'package:dabaitu_clash/dabaitu/pages/plans_page.dart';
import 'package:dabaitu_clash/dabaitu/pages/profile_page.dart';
import 'package:dabaitu_clash/dabaitu/pages/regions_page.dart';
import 'package:dabaitu_clash/dabaitu/pages/start_page.dart';
import 'package:dabaitu_clash/dabaitu/session.dart';
import 'package:dabaitu_clash/dabaitu/theme.dart';
import 'package:dabaitu_clash/dabaitu/updater.dart';
import 'package:dabaitu_clash/dabaitu/widgets.dart';
import 'package:dabaitu_clash/state.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class DaBaiTuRoot extends StatefulWidget {
  const DaBaiTuRoot({super.key});

  @override
  State<DaBaiTuRoot> createState() => _DaBaiTuRootState();
}

class _DaBaiTuRootState extends State<DaBaiTuRoot> {
  final _session = DaBaiTuSession.instance;
  bool _checkingAdminAlerts = false;
  int _seenUpdatePrompt = 0;
  bool _updateDialogOpen = false;

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSessionChanged);
    DaBaiTuUpdater.instance.addListener(_onUpdaterChanged);
    DaBaiTuUpdater.instance.start();
    _session.init();
  }

  @override
  void dispose() {
    DaBaiTuUpdater.instance.removeListener(_onUpdaterChanged);
    _session.removeListener(_onSessionChanged);
    super.dispose();
  }

  void _onUpdaterChanged() {
    final updater = DaBaiTuUpdater.instance;
    if (updater.promptNonce == _seenUpdatePrompt || _updateDialogOpen) return;
    _seenUpdatePrompt = updater.promptNonce;
    _updateDialogOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _showUpdateDialog());
  }

  Future<void> _showUpdateDialog() async {
    var shown = false;
    try {
      if (!mounted) return;
      final navContext = globalState.navigatorKey.currentContext;
      if (navContext == null) return;
      shown = true;
      await showDialog<void>(
        context: navContext,
        barrierDismissible: false,
        builder: (_) => const _UpdateDialog(),
      );
    } finally {
      _updateDialogOpen = false;
      if (shown &&
          mounted &&
          DaBaiTuUpdater.instance.promptNonce != _seenUpdatePrompt) {
        _onUpdaterChanged();
      }
    }
  }

  void _onSessionChanged() {
    if (_session.pendingAdminAlerts.isEmpty || _checkingAdminAlerts) return;
    _checkingAdminAlerts = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _showAdminAlerts());
  }

  Future<void> _showAdminAlerts() async {
    var shown = false;
    try {
      if (!mounted || _session.pendingAdminAlerts.isEmpty) return;
      final alerts = List<Map<String, dynamic>>.from(
        _session.pendingAdminAlerts,
      );
      final navContext = globalState.navigatorKey.currentContext;
      if (navContext == null) return;
      shown = true;
      await showDialog<void>(
        context: navContext,
        barrierDismissible: false,
        builder: (_) => _AdminAlertDialog(alerts: alerts),
      );
      await _session.ackAdminAlerts(alerts);
    } finally {
      _checkingAdminAlerts = false;
      if (shown && mounted && _session.pendingAdminAlerts.isNotEmpty) {
        _onSessionChanged();
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _session,
      builder: (context, _) {
        Widget child;
        if (!_session.initialized) {
          child = const _SplashPage();
        } else if (!_session.loggedIn) {
          child = const AuthPage();
        } else {
          child = const _MainShell();
        }
        return Theme(
          data: buildDaBaiTuMaterialTheme(),
          child: Material(color: DaBaiTuColors.bgTop, child: child),
        );
      },
    );
  }
}

class _AdminAlertDialog extends StatelessWidget {
  const _AdminAlertDialog({required this.alerts});

  final List<Map<String, dynamic>> alerts;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: DaBaiTuColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Row(
        children: [
          Icon(
            Icons.notifications_active_outlined,
            color: DaBaiTuColors.warning,
            size: 22,
          ),
          SizedBox(width: 8),
          Text(
            '重要提醒',
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: DaBaiTuColors.text,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 380),
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: alerts.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, index) {
              final item = alerts[index];
              final danger = item['level'] == 'danger';
              final color = danger
                  ? DaBaiTuColors.danger
                  : DaBaiTuColors.warning;
              return Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: color.withValues(alpha: 0.35)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          danger
                              ? Icons.error_outline_rounded
                              : Icons.warning_amber_rounded,
                          size: 18,
                          color: color,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${item['title'] ?? '重要提醒'}',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: color,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${item['detail'] ?? ''}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: DaBaiTuColors.text,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text(
            '知道了',
            style: TextStyle(
              color: DaBaiTuColors.secondary,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

class _UpdateDialog extends StatelessWidget {
  const _UpdateDialog();

  @override
  Widget build(BuildContext context) {
    final updater = DaBaiTuUpdater.instance;
    final isDesktop =
        Platform.isWindows || Platform.isMacOS || Platform.isLinux;
    return AnimatedBuilder(
      animation: updater,
      builder: (context, _) {
        final u = updater;
        final latest = u.latest;
        final status = u.status;
        String readyLabel() {
          if (Platform.isWindows) return '重启并更新';
          if (Platform.isAndroid) return '安装更新';
          if (Platform.isMacOS) return '重启并更新';
          if (Platform.isLinux &&
              (Platform.environment['APPIMAGE'] ?? '').isNotEmpty) {
            return '重启并更新';
          }
          return '打开安装包';
        }

        final showAction = status == UpdateStatus.ready;
        final downloading = status == UpdateStatus.downloading;
        final installing = status == UpdateStatus.installing;
        return AlertDialog(
          backgroundColor: DaBaiTuColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Row(
            children: [
              Icon(
                Icons.system_update_rounded,
                color: DaBaiTuColors.secondary,
                size: 22,
              ),
              SizedBox(width: 8),
              Text(
                '软件更新',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: DaBaiTuColors.text,
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '当前版本：${u.currentVersionText}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: DaBaiTuColors.muted,
                  ),
                ),
                if (latest != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    '最新版本：${latest.displayVersion}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: DaBaiTuColors.secondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                if (status == UpdateStatus.checking) ...[
                  const SizedBox(height: 16),
                  const Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.4,
                        color: DaBaiTuColors.secondary,
                      ),
                    ),
                  ),
                ],
                if (downloading) ...[
                  const SizedBox(height: 14),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: u.total > 0 ? u.progress : null,
                      minHeight: 8,
                      backgroundColor: const Color(0x1FFFFFFF),
                      valueColor: const AlwaysStoppedAnimation(
                        DaBaiTuColors.secondary,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '正在下载更新 ${u.progressText}',
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: DaBaiTuColors.text,
                    ),
                  ),
                ],
                if (status == UpdateStatus.available) ...[
                  const SizedBox(height: 12),
                  const Text(
                    '发现新版本，正在准备下载...',
                    style: TextStyle(fontSize: 12.5, color: DaBaiTuColors.text),
                  ),
                ],
                if (showAction || installing) ...[
                  const SizedBox(height: 12),
                  Text(
                    installing
                        ? '正在启动安装...'
                        : (u.message ??
                              (isDesktop
                                  ? '更新已下载，重启后自动完成更新'
                                  : '更新已下载，点击下方按钮安装')),
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: DaBaiTuColors.text,
                      height: 1.5,
                    ),
                  ),
                ],
                if (u.message != null &&
                    !downloading &&
                    !installing &&
                    !showAction) ...[
                  const SizedBox(height: 12),
                  Text(
                    u.message!,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: DaBaiTuColors.text,
                      height: 1.5,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            if (downloading)
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('后台下载'),
              ),
            if (showAction)
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('稍后'),
              ),
            if (showAction)
              TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  u.install();
                },
                child: Text(
                  readyLabel(),
                  style: const TextStyle(
                    color: DaBaiTuColors.secondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            if (!showAction && !downloading && !installing)
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('关闭'),
              ),
          ],
        );
      },
    );
  }
}

class _SplashPage extends StatelessWidget {
  const _SplashPage();

  @override
  Widget build(BuildContext context) {
    return const DaBaiTuBackground(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DaBaiTuLogo(size: 86),
            SizedBox(height: 20),
            Text(
              'DaBaiTu',
              style: TextStyle(
                fontSize: 26,
                fontWeight: FontWeight.w800,
                color: DaBaiTuColors.text,
                letterSpacing: 1.4,
              ),
            ),
            SizedBox(height: 22),
            SizedBox(
              width: 26,
              height: 26,
              child: CircularProgressIndicator(
                strokeWidth: 2.4,
                color: DaBaiTuColors.secondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MainShell extends StatefulWidget {
  const _MainShell();

  @override
  State<_MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<_MainShell> {
  int _index = 0;
  bool _profileSubPageOpen = false;
  final _profileReferralRequest = ValueNotifier<int>(0);
  final _profileAnnouncementsRequest = ValueNotifier<int>(0);
  final _profileCloseRequest = ValueNotifier<int>(0);

  @override
  void dispose() {
    _profileReferralRequest.dispose();
    _profileAnnouncementsRequest.dispose();
    _profileCloseRequest.dispose();
    super.dispose();
  }

  void _toTab(int index) {
    if (mounted) setState(() => _index = index);
    if (index == 2) {
      DaBaiTuSession.instance.loadPlans();
      DaBaiTuSession.instance.loadOrders();
    }
    if (index == 3) {
      DaBaiTuSession.instance.refreshSubscription().catchError((_) {});
    }
  }

  void _openReferral() {
    _toTab(4);
    _profileReferralRequest.value++;
  }

  void _openAnnouncements() {
    _toTab(4);
    _profileAnnouncementsRequest.value++;
  }

  void _handleBack() {
    if (_index == 4 && _profileSubPageOpen) {
      _profileCloseRequest.value++;
      return;
    }
    if (_index != 0) {
      _toTab(0);
      return;
    }
    _confirmExit();
  }

  Future<void> _confirmExit() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: DaBaiTuColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          '退出应用',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: DaBaiTuColors.text,
          ),
        ),
        content: const Text(
          '确定退出 DaBaiTu 吗？',
          style: TextStyle(
            fontSize: 13.5,
            color: DaBaiTuColors.text,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text(
              '取消',
              style: TextStyle(color: DaBaiTuColors.muted),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text(
              '退出',
              style: TextStyle(
                color: DaBaiTuColors.danger,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBack();
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final pages = IndexedStack(
            index: _index,
            children: [
              HomePage(
                onOpenPlans: () => _toTab(2),
                onOpenReferral: _openReferral,
                onOpenAnnouncements: _openAnnouncements,
              ),
              const RegionsPage(),
              const PlansPage(),
              const StartPage(),
              ProfilePage(
                openReferralRequest: _profileReferralRequest,
                openAnnouncementsRequest: _profileAnnouncementsRequest,
                closeSubPageRequest: _profileCloseRequest,
                onSubPageChanged: (open) => _profileSubPageOpen = open,
              ),
            ],
          );
          if (constraints.maxWidth >= daBaiTuDesktopBreakpoint) {
            return Row(
              children: [
                _SideNav(index: _index, onSelected: _toTab),
                Expanded(child: pages),
              ],
            );
          }
          return Stack(
            children: [
              Positioned.fill(child: pages),
              Positioned(
                left: 16,
                right: 16,
                bottom: 14,
                child: SafeArea(
                  top: false,
                  child: _BottomNav(index: _index, onSelected: _toTab),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _SideNav extends StatelessWidget {
  const _SideNav({required this.index, required this.onSelected});

  final int index;
  final ValueChanged<int> onSelected;

  static const _items = <(String, IconData, IconData)>[
    ('首页', Icons.home_outlined, Icons.home_rounded),
    ('我的套餐', Icons.public_outlined, Icons.public_rounded),
    ('购买套餐', Icons.workspace_premium_outlined, Icons.workspace_premium_rounded),
    ('使用说明', Icons.play_circle_outline_rounded, Icons.play_circle_rounded),
    ('我的', Icons.person_outline_rounded, Icons.person_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    final session = DaBaiTuSession.instance;
    return Container(
      width: 220,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x1FFFFFFF), Color(0x0AFFFFFF)],
        ),
        border: Border(right: BorderSide(color: Color(0x1FFFFFFF))),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 22, 20, 24),
              child: Row(
                children: [
                  DaBaiTuLogo(size: 36),
                  SizedBox(width: 10),
                  Text(
                    'DaBaiTu',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: DaBaiTuColors.text,
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
            ),
            for (final (i, item) in _items.indexed)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: _SideNavItem(
                  label: item.$1,
                  icon: i == index ? item.$3 : item.$2,
                  selected: i == index,
                  onTap: () => onSelected(i),
                ),
              ),
            const Spacer(),
            AnimatedBuilder(
              animation: session,
              builder: (context, _) => Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      session.email.isEmpty ? 'DaBaiTu 用户' : session.email,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: DaBaiTuColors.muted,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      session.planName ?? '未购买套餐',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: DaBaiTuColors.text,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SideNavItem extends StatelessWidget {
  const _SideNavItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: 46,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: selected
                ? const LinearGradient(
                    begin: Alignment.centerLeft,
                    end: Alignment.centerRight,
                    colors: [
                      Color(0x596D5EFC),
                      Color(0x264AA8FF),
                    ],
                  )
                : null,
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 20,
                color: selected ? Colors.white : DaBaiTuColors.muted,
              ),
              const SizedBox(width: 10),
              Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? DaBaiTuColors.text : DaBaiTuColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.index, required this.onSelected});

  final int index;
  final ValueChanged<int> onSelected;

  static const _items = <(String, IconData, IconData)>[
    ('首页', Icons.home_outlined, Icons.home_rounded),
    ('我的套餐', Icons.public_outlined, Icons.public_rounded),
    ('购买套餐', Icons.workspace_premium_outlined, Icons.workspace_premium_rounded),
    ('使用说明', Icons.play_circle_outline_rounded, Icons.play_circle_rounded),
    ('我的', Icons.person_outline_rounded, Icons.person_rounded),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 64,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0x33FFFFFF), Color(0x18FFFFFF)],
        ),
        border: Border.all(color: const Color(0x26FFFFFF)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          for (final (i, item) in _items.indexed)
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => onSelected(i),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        i == index ? item.$3 : item.$2,
                        size: 23,
                        color: i == index
                            ? DaBaiTuColors.secondary
                            : DaBaiTuColors.muted,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.$1,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: i == index
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: i == index
                              ? DaBaiTuColors.text
                              : DaBaiTuColors.muted,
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
}
