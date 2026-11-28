import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dashboard.dart';
import 'product_management.dart';
import 'inventory.dart';
import 'materials.dart';
// Same Settings screen as the web/desktop UI (store info, discounts, VAT,
// password, logout), so both UIs share one settings implementation.
import 'screens/owner/owner_settings.dart' show OwnerSettingsScreen;

const Color kPrimary = Color(0xFF355872);

class NotchedNavClipper extends CustomClipper<Path> {
  final double notchRadius, borderRadius, notchOffset;
  NotchedNavClipper({this.notchRadius=32, this.borderRadius=40, this.notchOffset=0});

  @override
  Path getClip(Size size) {
    final double cx = (size.width / 2) + notchOffset;
    final double r  = notchRadius + 6;
    final double cr = borderRadius;
    final Path path = Path();
    path.moveTo(cr, 0);
    path.lineTo(cx - r - 12, 0);
    path.quadraticBezierTo(cx - r, 0, cx - r, r * 0.4);
    path.arcToPoint(Offset(cx + r, r * 0.4), radius: Radius.circular(r), clockwise: false);
    path.quadraticBezierTo(cx + r, 0, cx + r + 12, 0);
    path.lineTo(size.width - cr, 0);
    path.quadraticBezierTo(size.width, 0, size.width, cr);
    path.lineTo(size.width, size.height - cr);
    path.quadraticBezierTo(size.width, size.height, size.width - cr, size.height);
    path.lineTo(cr, size.height);
    path.quadraticBezierTo(0, size.height, 0, size.height - cr);
    path.lineTo(0, cr);
    path.quadraticBezierTo(0, 0, cr, 0);
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class NotchedNavBar extends StatelessWidget {
  final int selectedIndex;
  final ValueChanged<int> onTap;
  final VoidCallback onFabTap;
  // Pass true when on inventory screen to hide FAB
  final bool hideFab;

  const NotchedNavBar({super.key,
      required this.selectedIndex,
      required this.onTap,
      required this.onFabTap,
      this.hideFab = false});

  static const double navHeight     = 66;
  static const double fabRadius     = 28;
  static const double navBottom     = 16;
  static const double navSideMargin = 20;
  static const double notchOffset   = 0.0;

  void _handleTap(BuildContext context, int index) {
    if (index == selectedIndex) return;
    // Settings opens as a normal page on top (with a back arrow) instead of
    // replacing the current tab, so don't move the highlight to it.
    if (index == 3) {
      Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const OwnerSettingsScreen()));
      return;
    }
    onTap(index);
    switch (index) {
      case 0:
        Navigator.of(context).pushAndRemoveUntil(
            _route(const DashboardScreen()), (r) => false);
        break;
      case 1:
        Navigator.of(context).pushAndRemoveUntil(
            _route(const ProductListScreen()), (r) => false);
        break;
      case 2:
        Navigator.of(context).pushAndRemoveUntil(
            _route(const MaterialsScreen()), (r) => false);
        break;
    }
  }

  void _confirmLogout(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Logout',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, fontFamily: 'Poppins')),
        content: const Text('Are you sure you want to log out?',
            style: TextStyle(fontSize: 13, color: Colors.black54, fontFamily: 'Poppins')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx),
              child: Text('Cancel', style: TextStyle(color: Colors.grey.shade600, fontFamily: 'Poppins'))),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              await Supabase.instance.client.auth.signOut();
              // TODO: Navigate to login screen
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade600,
                foregroundColor: Colors.white, elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
            child: const Text('Logout', style: TextStyle(fontFamily: 'Poppins')),
          ),
        ],
      ),
    );
  }

  PageRouteBuilder<void> _route(Widget screen) => PageRouteBuilder(
    pageBuilder: (_, __, ___) => screen,
    transitionsBuilder: (_, animation, __, child) =>
        FadeTransition(opacity: animation, child: child),
    transitionDuration: const Duration(milliseconds: 200),
  );

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: navSideMargin, right: navSideMargin, bottom: navBottom,
      child: LayoutBuilder(builder: (context, constraints) {
        final double navWidth   = constraints.maxWidth;
        final double fabCenterX = (navWidth / 2) + notchOffset;

        return SizedBox(
          height: navHeight + fabRadius,
          child: Stack(clipBehavior: Clip.none, children: [

            // Nav bar body
            Positioned(left: 0, right: 0, bottom: 0,
              child: PhysicalShape(
                clipper: NotchedNavClipper(notchRadius: fabRadius,
                    borderRadius: 40, notchOffset: notchOffset),
                color: Colors.white, elevation: 12, shadowColor: Colors.black38,
                child: SizedBox(height: navHeight,
                  child: Row(children: [
                    Expanded(child: _navItem(context, Icons.home_rounded,        'Home',      0)),
                    Expanded(child: _navItem(context, Icons.inventory_2_rounded, 'Products',  1)),
                    const SizedBox(width: 64), // FAB gap
                    Expanded(child: _navItem(context, Icons.science_outlined,    'Materials', 2)),
                     Expanded(child: _navItem(context, Icons.settings_outlined,   'Settings',  3)), // ← changed
                  ]),
                ),
              ),
            ),

            // FAB — hidden on inventory screen
            if (!hideFab)
              Positioned(
                left: fabCenterX - fabRadius,
                bottom: navHeight - fabRadius - 8,
                child: GestureDetector(
                  onTap: onFabTap,
                  child: Container(
                    width: fabRadius * 2, height: fabRadius * 2,
                    decoration: BoxDecoration(
                      color: kPrimary, shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: kPrimary.withOpacity(0.4),
                          blurRadius: 12, offset: const Offset(0, 4))],
                    ),
                    child: const Icon(Icons.add, color: Colors.white, size: 28),
                  ),
                ),
              ),
          ]),
        );
      }),
    );
  }

  Widget _navItem(BuildContext context, IconData icon, String label, int index) {
    final bool selected = selectedIndex == index;
    return GestureDetector(
      onTap: () => _handleTap(context, index),
      child: Column(mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center, children: [
        Icon(icon, color: selected ? kPrimary : Colors.grey.shade400, size: 24),
        const SizedBox(height: 2),
        Text(label, style: TextStyle(fontSize: 10,
            fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
            color: selected ? kPrimary : Colors.grey.shade400, fontFamily: 'Poppins')),
      ]),
    );
  }
}