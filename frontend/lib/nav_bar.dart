import 'package:flutter/material.dart';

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

  static const double navHeight = 66;
  static const double fabRadius = 28;
  static const double navBottom = 16;
  static const double navSideMargin = 20;
  static const double notchOffset = -30.0;

  @override
  Widget build(BuildContext context) {
    return Positioned(
      left: navSideMargin,
      right: navSideMargin,
      bottom: navBottom,
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          final double navWidth = constraints.maxWidth;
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
                  // PhysicalShape paints the shadow along the actual clipped
                  // path, so there is no rectangular grey box artifact.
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
                          Expanded(child: _buildNavItem(Icons.home_rounded, 'Home', 0)),
                          Expanded(child: _buildNavItem(Icons.bar_chart_rounded, 'Reports', 1)),
                          const SizedBox(width: 64), // FAB gap
                          Expanded(child: _buildNavItem(Icons.inventory_2_rounded, 'Products', 2)),
                          Expanded(child: _buildNavItem(Icons.category_rounded, 'Materials', 3)),
                          Expanded(child: _buildNavItem(Icons.logout_rounded, 'Logout', 4)),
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

  Widget _buildNavItem(IconData icon, String label, int index) {
    final bool selected = selectedIndex == index;
    return GestureDetector(
      onTap: () => onTap(index),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(icon, color: selected ? kPrimary : Colors.grey.shade400, size: 24),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              fontWeight: selected ? FontWeight.w600 : FontWeight.normal,
              color: selected ? kPrimary : Colors.grey.shade400,
            ),
          ),
        ],
      ),
    );
  }
}