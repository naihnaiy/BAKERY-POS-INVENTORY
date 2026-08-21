import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'cashier_pos_screen.dart';
import 'cashier_sales_screen.dart';
import '../../providers/app_provider.dart';
import '../../main.dart';

class CashierShell extends StatefulWidget {
  const CashierShell({super.key});
  @override
  State<CashierShell> createState() => _CashierShellState();
}

class _CashierShellState extends State<CashierShell> {
  int _idx = 0;

  // IndexedStack keeps both screens alive — cart state and sales list
  // are preserved when switching tabs.
  final List<Widget> _screens = const [
    CashierPosScreen(),
    CashierSalesScreen(),
  ];

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      final app = context.read<AppProvider>();
      app.loadProducts();
      app.loadAllTransactions(filter: 'today');
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _idx,
        children: _screens,
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: kPrimaryDark,
        indicatorColor: kAccent,
        selectedIndex: _idx,
        onDestinationSelected: (i) {
          setState(() => _idx = i);
          if (i == 1) {
            context.read<AppProvider>().loadAllTransactions(filter: 'today');
          }
        },
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.point_of_sale, color: Colors.white60),
            selectedIcon: Icon(Icons.point_of_sale, color: Colors.white),
            label: 'POS',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined, color: Colors.white60),
            selectedIcon: Icon(Icons.bar_chart, color: Colors.white),
            label: "Today's Sales",
          ),
        ],
      ),
    );
  }
}