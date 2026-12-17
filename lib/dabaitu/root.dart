import 'package:dabaitu_clash/dabaitu/pages/auth_page.dart';
import 'package:dabaitu_clash/dabaitu/pages/home_page.dart';
import 'package:dabaitu_clash/dabaitu/pages/plans_page.dart';
import 'package:dabaitu_clash/dabaitu/pages/profile_page.dart';
import 'package:dabaitu_clash/dabaitu/pages/regions_page.dart';
import 'package:dabaitu_clash/dabaitu/session.dart';
import 'package:dabaitu_clash/dabaitu/theme.dart';
import 'package:dabaitu_clash/dabaitu/widgets.dart';
import 'package:flutter/material.dart';

class DaBaiTuRoot extends StatefulWidget {
  const DaBaiTuRoot({super.key});

  @override
  State<DaBaiTuRoot> createState() => _DaBaiTuRootState();
}

class _DaBaiTuRootState extends State<DaBaiTuRoot> {
  final _session = DaBaiTuSession.instance;

  @override
  void initState() {
    super.initState();
    _session.init();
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

  void _toTab(int index) {
    if (mounted) setState(() => _index = index);
    if (index == 2) {
      DaBaiTuSession.instance.loadPlans();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          child: IndexedStack(
            index: _index,
            children: [
              HomePage(onOpenPlans: () => _toTab(2)),
              RegionsPage(onOpenPlans: () => _toTab(2)),
              const PlansPage(),
              const ProfilePage(),
            ],
          ),
        ),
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
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.index, required this.onSelected});

  final int index;
  final ValueChanged<int> onSelected;

  static const _items = <(String, IconData, IconData)>[
    ('首页', Icons.home_outlined, Icons.home_rounded),
    ('地区', Icons.public_outlined, Icons.public_rounded),
    ('套餐', Icons.workspace_premium_outlined, Icons.workspace_premium_rounded),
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
