import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';
import 'owner_dashboard_screen.dart';
import 'owner_transaction_screen.dart';
import 'owner_products_screen.dart';
import 'owner_inventory.dart';
import 'owner_materials.dart';
import 'owner_production_screen.dart';
import 'owner_analysis.dart';
import 'owner_staff_screen.dart';
import 'owner_settings.dart';
import 'owner_recipe.dart';

class OwnerShell extends StatefulWidget {
  const OwnerShell({super.key});
  @override
  State<OwnerShell> createState() => _OwnerShellState();
}

class _OwnerShellState extends State<OwnerShell> {
  int _idx = 0;
  bool _railCollapsed = false;
  static const _navItems = [
    _NavItem(icon: Icons.dashboard_outlined,             label: 'Dashboard'), 
    _NavItem(icon: Icons.inventory_2_outlined,           label: 'Products'),
    _NavItem(icon: Icons.receipt_long_outlined,          label: 'Transactions'),
    _NavItem(icon: Icons.local_fire_department_outlined, label: 'Production'),
    _NavItem(icon: Icons.warehouse_outlined,             label: 'Inventory'),
    _NavItem(icon: Icons.science_outlined,               label: 'Materials'),
    _NavItem(icon: Icons.assessment_outlined,            label: 'Analysis'),
    _NavItem(icon: Icons.menu_book_outlined,             label: 'Recipes'),
    _NavItem(icon: Icons.people_outline,                 label: 'Staff'),
    _NavItem(icon: Icons.settings_outlined,              label: 'Settings'),
  ];

  final List<Widget> _screens = const [
    OwnerDashboardScreen(),
    OwnerProductsScreen(),
    OwnerTransactionsScreen(),
    OwnerProductionScreen(),
    OwnerInventoryScreen(),
    OwnerMaterialsScreen(),
    OwnerAnalysisScreen(),
    RecipeListScreen(),
    OwnerStaffScreen(),
    OwnerSettingsScreen(),
  ];

  Widget get _currentScreen => _screens[_idx];
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();

    final navIndex = app.consumeNavIndex();
    if (navIndex != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _idx = navIndex);
      });
    }

    return Scaffold(
    body: Stack(children: [
      Row(children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeInOut,
          width: _railCollapsed ? 70 : 220,
          color: kPrimaryDark,
          child: Column(children: [
            const SizedBox(height: 24),

            CircleAvatar(
              backgroundColor: Colors.white24,
              radius: 26,
              child: const Icon(Icons.bakery_dining, color: Colors.white, size: 36),
            ),
            ClipRect(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: _railCollapsed == false
                    ? Column(
                        key: const ValueKey('expanded_info'),
                        children: [
                          const SizedBox(height: 4),
                          Text(
                            app.currentUser?.roleLabel ?? 'Owner',
                            style: const TextStyle(
                                color: kAccent, fontSize: 14, fontWeight: FontWeight.bold),
                            maxLines: 1,
                          ),
                          const SizedBox(height: 1),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              app.currentUser?.displayName ?? '',
                              style: const TextStyle(color: Colors.white70, fontSize: 13),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                              textAlign: TextAlign.center,
                            ),
                          ),
                        ],
                      )
                    : const SizedBox(height: 4, key: ValueKey('collapsed_info')),
              ),
            ),
            const SizedBox(height: 16),

            // Nav items
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(top: 16, bottom: 4), 
                children: List.generate(_navItems.length, (i) {
                  final item     = _navItems[i];
                  final selected = _idx == i;
                  return Tooltip(
                    message: _railCollapsed == true ? item.label : '',
                    preferBelow: false,
                    child: GestureDetector(
                      onTap: () => setState(() => _idx = i),
                      child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
                          decoration: BoxDecoration(
                            color: selected ? kPrimary : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: _railCollapsed == true
                              // Collapsed: center the icon
                              ? Center(
                                  child: Icon(
                                    item.icon,
                                    color: selected ? Colors.white : Colors.white60,
                                    size: 26,
                                  ),
                                )
                              : Row(children: [
                                  Icon(
                                    item.icon,
                                    color: selected ? Colors.white : Colors.white60,
                                    size: 26,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      item.label,
                                      style: TextStyle(
                                        color: selected ? Colors.white : Colors.white70,
                                        fontSize: 13,
                                        fontWeight: selected ? FontWeight.w700 : FontWeight.normal,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ]),
                        ),
                    ),
                  );
                }),
              ),
            ),

            // Logout
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: ClipRect( 
                child: _railCollapsed == true
                    ? Center(
                          child: IconButton(
                            icon: const Icon(Icons.logout, color: Colors.white70),
                            iconSize: 20,
                            onPressed: () => _confirmLogout(context),
                            tooltip: 'Logout',
                            splashRadius: 20,
                          ),
                        )
                    : Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: GestureDetector(
                          onTap: () => _confirmLogout(context),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 10, vertical: 10),
                            decoration: BoxDecoration(
                              color: Colors.white10,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(children: [
                              const Icon(Icons.logout, color: Colors.white70, size: 20),
                              const SizedBox(width: 10),
                              const Flexible(  
                                child: Text(
                                  'Logout',
                                  style: TextStyle(color: Colors.white70, fontSize: 13),
                                  overflow: TextOverflow.ellipsis, 
                                  maxLines: 1,
                                ),
                              ),
                            ]),
                          ),
                        ),
                    ),
              ),
            ),
          ]),
        ),
        Expanded(child: _currentScreen),
      ]),

      AnimatedPositioned(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
        left: (_railCollapsed ? 70 : 220) - 14, 
        top: 16,
        child: GestureDetector(
          onTap: () => setState(() => _railCollapsed = !_railCollapsed),
          child: Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFDDE3ED), width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.12),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Icon(
              _railCollapsed ? Icons.chevron_right : Icons.chevron_left,
              color: kPrimaryDark,
              size: 18,
            ),
          ),
        ),
      ),
    ]),
    );
  }
  void _confirmLogout(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to log out?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              context.read<AppProvider>().logout();
            },
            child: const Text('Logout'),
          ),
        ],
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final String label;
  const _NavItem({required this.icon, required this.label});
}