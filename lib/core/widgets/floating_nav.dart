import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../app/routes.dart';
import '../navigation.dart';
import '../theme/tokens.dart';

enum NavTab { home, browse, host, chat, profile }

/// Opens [tab]. The tabs replace each other on top of home, instead of piling
/// up. Hosting keeps the page it was opened from, to go back to.
void _openTab(NavTab tab) {
  switch (tab) {
    case NavTab.home:    Get.offAllNamed(Routes.home);
    case NavTab.browse:  openOverHome(Routes.browse);
    case NavTab.host:    Get.toNamed(Routes.host);
    case NavTab.chat:    openOverHome(Routes.inbox);
    case NavTab.profile: openOverHome(Routes.profile);
  }
}

class FloatingNavBar extends StatelessWidget {
  const FloatingNavBar({
    super.key,
    required this.active,
    this.unreadCount = 0,
  });

  final NavTab active;
  final int unreadCount;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: MediaQuery.of(context).padding.bottom + 18,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFF26325C), AppColors.ink],
              ),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: Colors.white.withOpacity(0.10)),
              boxShadow: [
                BoxShadow(
                  color: AppColors.ink.withOpacity(0.35),
                  blurRadius: 32,
                  offset: const Offset(0, 16),
                ),
                const BoxShadow(color: Color(0xFF070C1F), offset: Offset(0, 5)),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _NavItem(id: NavTab.home,    label: 'Home',     icon: _HomeIcon(),    active: active),
                _NavItem(id: NavTab.browse,  label: 'Browse',   icon: _SearchIcon(),  active: active),
                _HostFAB(onTap: () => _openTab(NavTab.host)),
                _NavItem(id: NavTab.chat,    label: 'Messages', icon: _ChatIcon(),    active: active, badge: unreadCount),
                _NavItem(id: NavTab.profile, label: 'Me',       icon: _ProfileIcon(), active: active),
              ],
            ),
          ))),
        ],
      ),
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({
    required this.id,
    required this.label,
    required this.icon,
    required this.active,
    this.badge = 0,
  });

  final NavTab id;
  final String label;
  final Widget icon;
  final NavTab active;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final isActive = active == id;
    // Already there, so pressing it again does nothing.
    final onTap = isActive ? null : () => _openTab(id);
    return Semantics(
      button: true,
      selected: isActive,
      label: badge > 0 ? '$label, $badge new' : label,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        padding: isActive
            ? const EdgeInsets.symmetric(horizontal: 14, vertical: 11)
            : const EdgeInsets.all(11),
        decoration: BoxDecoration(
          gradient: isActive
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [AppColors.blue700, AppColors.blue800],
                )
              : null,
          boxShadow: isActive
              ? const [BoxShadow(color: Color(0xFF1E3A94), offset: Offset(0, 3))]
              : null,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                icon,
                if (badge > 0)
                  Positioned(
                    top: -4, right: -6,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      height: 16,
                      constraints: const BoxConstraints(minWidth: 16),
                      decoration: BoxDecoration(
                        color: AppColors.hot,
                        borderRadius: BorderRadius.circular(999),
                        border: Border.all(color: AppColors.ink, width: 2),
                      ),
                      child: Center(
                        child: Text(
                          '$badge',
                          style: AppFonts.mono(9, color: Colors.white, weight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            if (isActive) ...[
              const SizedBox(width: 6),
              Text(
                label,
                style: AppFonts.display(11, color: Colors.white, letterSpacing: 0.04 * 11),
              ),
            ],
          ],
        ),
      ),
      ),
    );
  }
}

class _HostFAB extends StatelessWidget {
  const _HostFAB({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.fromLTRB(4, 0, 4, 0),
        transform: Matrix4.translationValues(0, -18, 0),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: 56, height: 56,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const RadialGradient(
                  center: Alignment(-0.32, -0.44),
                  radius: 0.85,
                  colors: [Color(0xFFFBFFDF), AppColors.ball, AppColors.ballDeep],
                  stops: [0, 0.5, 1],
                ),
                boxShadow: [
                  BoxShadow(color: AppColors.ball.withOpacity(0.40), blurRadius: 18, offset: const Offset(0, 8)),
                  const BoxShadow(color: Color(0xFF8FAE2B), offset: Offset(0, 5)),
                ],
              ),
              child: const Center(
                child: Icon(Icons.add, color: AppColors.ink, size: 24, weight: 700),
              ),
            ),
            Positioned(
              top: -15, left: -8, right: -8,
              child: Center(child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: AppColors.ink,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: AppColors.ball, width: 1.5),
                ),
                child: Text('HOST', style: AppFonts.mono(7, color: AppColors.ball, letterSpacing: 0.10)),
              )),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Nav icons (custom painters) ─────────────────────────────────────────────
class _HomeIcon extends StatelessWidget {
  @override
  Widget build(BuildContext context) => const Icon(Icons.home_outlined, color: Colors.white, size: 22);
}
class _SearchIcon extends StatelessWidget {
  @override
  Widget build(BuildContext context) => const Icon(Icons.search, color: Colors.white, size: 22);
}
class _ChatIcon extends StatelessWidget {
  @override
  Widget build(BuildContext context) => const Icon(Icons.chat_bubble_outline, color: Colors.white, size: 22);
}
class _ProfileIcon extends StatelessWidget {
  @override
  Widget build(BuildContext context) => const Icon(Icons.person_outline, color: Colors.white, size: 22);
}
