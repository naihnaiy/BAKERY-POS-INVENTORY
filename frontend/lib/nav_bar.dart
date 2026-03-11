import 'package:flutter/material.dart';
import 'dashboard.dart';
import 'product_management.dart';
// import 'reports_screen.dart';   // ← uncomment when you have this
// import 'materials_screen.dart'; // ← uncomment when you have this

const Color kPrimary = Color(0xFF355872);

class NotchedNavClipper extends CustomClipper<Path> {
  final double notchRadius;
  final double borderRadius;
  final double notchOffset;

  NotchedNavClipper({
    this.notchRadius = 32,
    this.borderRadius = 40,
    this.notchOffset = 0,
  });

  @override
  Path getClip(Size size) {
    final double centerX = (size.width / 2) + notchOffset;
    final double notchR = notchRadius;
    final double gap = 6;
    final double r = notchR + gap;
    final double cornerR = borderRadius;

    final Path path = Path();
    path.moveTo(cornerR, 0);
    path.lineTo(centerX - r - 12, 0);
    path.quadraticBezierTo(centerX - r, 0, centerX - r, r * 0.4);
    path.arcToPoint(
      Offset(centerX + r, r * 0.4),
      radius: Radius.circular(r),
      clockwise: false,
    );
    path.quadraticBezierTo(centerX + r, 0, centerX + r + 12, 0);
    path.lineTo(size.width - cornerR, 0);
    path.quadraticBezierTo(size.width, 0, size.width, cornerR);
    path.lineTo(size.width, size.height - cornerR);
    path.quadraticBezierTo(size.width, size.height, size.width - cornerR, size.height);
    path.lineTo(cornerR, size.height);
    path.quadraticBezierTo(0, size.height, 0, size.height - cornerR);
    path.lineTo(0, cornerR);
    path.quadraticBezierTo(0, 0, cornerR, 0);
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

  const NotchedNavBar({
    super.key,
    required this.selectedIndex,
    required this.onTap,
    required this.onFabTap,
  });

  static const double navHeight      = 66;
  static const double fabRadius      = 28;
  static const double navBottom      = 16;
  static const double navSideMargin  = 20;
  static const double notchOffset    = -30.0;

  // ── Central navigation handler ────────────────────────────────────────────
  void _handleTap(BuildContext context, int index) {
    // Don't navigate if already on this screen
    if (index == selectedIndex) return;

    onTap(index); // update highlighted tab

    switch (index) {
      case 0: // Home → Dashboard
        Navigator.of(context).pushAndRemoveUntil(
          _route(const DashboardScreen()),
          (route) => false,
        );
        break;

      case 1: // Reports
        // Navigator.of(context).pushAndRemoveUntil(
        //   _route(const ReportsScreen()),
        //   (route) => false,
        // );
        ScaffoldMessenger.of(context).showSnackBar(
          _comingSoonSnack('Reports'),
        );
        break;

      case 2: // Products
        Navigator.of(context).pushAndRemoveUntil(
          _route(const ProductListScreen()),
          (route) => false,
        );
        break;

      case 3: // Materials
        // Navigator.of(context).pushAndRemoveUntil(
        //   _route(const MaterialsScreen()),
        //   (route) => false,
        // );
        ScaffoldMessenger.of(context).showSnackBar(
          _comingSoonSnack('Materials'),
        );
        break;

      case 4: // Logout
        _confirmLogout(context);
        break;
    }
  }

  // ── Logout confirmation ───────────────────────────────────────────────────
  void _confirmLogout(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Logout',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold,
                fontFamily: 'Poppins')),
        content: const Text('Are you sure you want to log out?',
            style: TextStyle(fontSize: 13, color: Colors.black54,
                fontFamily: 'Poppins')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel',
                style: TextStyle(color: Colors.grey.shade600, fontFamily: 'Poppins')),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              // TODO: add your sign-out logic here, e.g.:
              // supabase.auth.signOut();
              // Navigator.of(context).pushAndRemoveUntil(
              //   _route(const LoginScreen()), (route) => false);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
            child: const Text('Logout', style: TextStyle(fontFamily: 'Poppins')),
          ),
        ],
      ),
    );
  }

  // ── Helpers ───────────────────────────────────────────────────────────────
  PageRouteBuilder<void> _route(Widget screen) => PageRouteBuilder(
        pageBuilder: (_, __, ___) => screen,
        transitionsBuilder: (_, animation, __, child) => FadeTransition(
          opacity: animation,
          child: child,
        ),
        transitionDuration: const Duration(milliseconds: 200),
      );

  SnackBar _comingSoonSnack(String name) => SnackBar(
        content: Text('$name coming soon!',
            style: const TextStyle(fontFamily: 'Poppins')),
        backgroundColor: kPrimary,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        duration: const Duration(seconds: 2),
      );

  // ─────────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: navSideMargin,
      right: navSideMargin,
      bottom: navBottom,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double navWidth    = constraints.maxWidth;
          final double fabCenterX = (navWidth / 2) + notchOffset;

          return SizedBox(
            height: navHeight + fabRadius,
            child: Stack(
              clipBehavior: Clip.none,
              children: <Widget>[
                // ── Nav bar body ──
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: PhysicalShape(
                    clipper: NotchedNavClipper(
                      notchRadius: fabRadius,
                      borderRadius: 40,
                      notchOffset: notchOffset,
                    ),
                    color: Colors.white,
                    elevation: 12,
                    shadowColor: Colors.black38,
                    child: SizedBox(
                      height: navHeight,
                      child: Row(
                        children: <Widget>[
                          Expanded(child: _buildNavItem(context, Icons.home_rounded,       'Home',      0)),
                          Expanded(child: _buildNavItem(context, Icons.bar_chart_rounded,  'Reports',   1)),
                          const SizedBox(width: 64), // FAB gap
                          Expanded(child: _buildNavItem(context, Icons.inventory_2_rounded,'Products',  2)),
                          Expanded(child: _buildNavItem(context, Icons.category_rounded,   'Materials', 3)),
                          Expanded(child: _buildNavItem(context, Icons.logout_rounded,     'Logout',    4)),
                        ],
                      ),
                    ),
                  ),
                ),

                // ── FAB ──
                Positioned(
                  left: fabCenterX - fabRadius,
                  bottom: navHeight - fabRadius - 8,
                  child: GestureDetector(
                    onTap: onFabTap,
                    child: Container(
                      width: fabRadius * 2,
                      height: fabRadius * 2,
                      decoration: BoxDecoration(
                        color: kPrimary,
                        shape: BoxShape.circle,
                        boxShadow: <BoxShadow>[
                          BoxShadow(
                            color: kPrimary.withOpacity(0.4),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(Icons.add, color: Colors.white, size: 28),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Widget _buildNavItem(BuildContext context, IconData icon, String label, int index) {
    final bool selected = selectedIndex == index;
    return GestureDetector(
      onTap: () => _handleTap(context, index),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(icon,
              color: selected ? kPrimary : Colors.grey.shade400, size: 24),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
              color: selected ? kPrimary : Colors.grey.shade400,
              fontFamily: 'Poppins',
            ),
          ),
        ],
      ),
    );
  }
}