import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'nav_bar.dart';
import 'inventory.dart';
import 'staff.dart';
// Web/desktop screens the phone has no version of — reused as-is so both UIs
// show the same data and logic (same approach as Settings in nav_bar.dart).
import 'screens/owner/owner_transaction_screen.dart' show OwnerTransactionsScreen;
import 'screens/owner/owner_production_screen.dart' show OwnerProductionScreen;
import 'screens/owner/owner_analysis.dart' show OwnerAnalysisScreen;

const Color kPrimary = Color(0xFF355872);
const Color kAccent  = Color(0xFF4A90B8);

final supabase = Supabase.instance.client;

class _Transaction {
  final String id, items;
  final double total;
  final DateTime createdAt;
  const _Transaction({required this.id, required this.items,
      required this.total, required this.createdAt});
}

class _TopProduct {
  final String name;
  final int qtySold;
  final double revenue;
  final String? imageUrl;
  const _TopProduct({required this.name, required this.qtySold,
      required this.revenue, this.imageUrl});
}

class DashboardScreen extends StatefulWidget {
  final ValueChanged<int>? onNavTap;
  const DashboardScreen({super.key, this.onNavTap});
  @override State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _selectedIndex = 0;

  List<Map<String, dynamic>> _lowStockProducts   = [];
  List<Map<String, dynamic>> _outOfStockProducts = [];
  bool _loadingInventory = true;

  double _weekRevenue   = 0.0;
  int    _weekOrders    = 0;
  double _avgOrderValue = 0.0;
  double _revenueGrowth = 0.0;
  bool _loadingSales = true;

  List<_Transaction> _recentTransactions = [];
  List<_TopProduct> _topProducts = [];
  List<double> _weeklyBars = List.filled(7, 0.0);
  static const List<String> _weekDays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  void initState() {
    super.initState();
    _fetchInventoryAlerts();
    _fetchSalesData();
  }

  // Reads the same 'transactions' + 'transaction_items' tables bakerym2's
  // AppProvider.loadAllTransactions()/todayTransactions/topSellers use, and
  // derives this week's revenue/orders/avg, the 7-day bar chart, top
  // products, and recent transactions from real data instead of stubs.
  Future<void> _fetchSalesData() async {
    setState(() => _loadingSales = true);
    try {
      final now = DateTime.now();
      final todayBound = DateTime(now.year, now.month, now.day);
      final weekStart = todayBound.subtract(const Duration(days: 6));
      final prevWeekStart = weekStart.subtract(const Duration(days: 7));

      final rows = List<Map<String, dynamic>>.from(
        await supabase.from('transactions')
            .select('id, total_amount, transacted_at, '
                'transaction_items(product_name, quantity, subtotal)')
            .gte('transacted_at', prevWeekStart.toUtc().toIso8601String())
            .order('transacted_at', ascending: false));

      final thisWeek = <Map<String, dynamic>>[];
      final prevWeek = <Map<String, dynamic>>[];
      final today = <Map<String, dynamic>>[];
      final byWeekday = List<double>.filled(7, 0.0);
      // Today-only aggregation, matching bakerym2's AppProvider.topSellers
      // getter exactly (counts/revenue from todayTransactions, not the week).
      final productAgg = <String, Map<String, num>>{};

      for (final r in rows) {
        final txAt = DateTime.tryParse(r['transacted_at'] as String? ?? '')?.toLocal();
        if (txAt == null) continue;
        final total = ((r['total_amount'] ?? 0) as num).toDouble();

        if (!txAt.isBefore(weekStart)) {
          thisWeek.add(r);
          final dayIdx = txAt.weekday - 1; // Mon=0..Sun=6
          byWeekday[dayIdx] += total;
        } else if (!txAt.isBefore(prevWeekStart)) {
          prevWeek.add(r);
        }

        if (!txAt.isBefore(todayBound)) {
          today.add(r);
          for (final item in (r['transaction_items'] as List? ?? [])) {
            final name = item['product_name'] as String? ?? '-';
            final qty  = ((item['quantity'] ?? 0) as num).toInt();
            final sub  = ((item['subtotal'] ?? 0) as num).toDouble();
            final agg  = productAgg.putIfAbsent(name, () => {'qty': 0, 'revenue': 0.0});
            agg['qty']     = (agg['qty']     as int)    + qty;
            agg['revenue'] = (agg['revenue'] as double) + sub;
          }
        }
      }

      final weekRevenue = thisWeek.fold(0.0, (s, r) => s + ((r['total_amount'] ?? 0) as num).toDouble());
      final prevRevenue = prevWeek.fold(0.0, (s, r) => s + ((r['total_amount'] ?? 0) as num).toDouble());
      final growth = prevRevenue > 0 ? ((weekRevenue - prevRevenue) / prevRevenue) * 100 : 0.0;

      final topList = productAgg.entries
          .map((e) => _TopProduct(
                name: e.key,
                qtySold: e.value['qty'] as int,
                revenue: e.value['revenue'] as double,
              ))
          .toList()
        ..sort((a, b) => b.qtySold.compareTo(a.qtySold));

      // Recent Transactions has no time-window label in the UI, so this
      // matches bakerym2's dashboard (today's transactions) rather than the
      // week window used by the explicitly week-labeled sections above.
      final recent = today.take(5).map((r) {
        final items = (r['transaction_items'] as List? ?? [])
            .map((i) => '${i['product_name']} × ${i['quantity']}')
            .join(', ');
        return _Transaction(
          // Same format as BakeryTransaction.displayTxNumber (last 6 chars).
          id: '#${(r['id'] as String).substring((r['id'] as String).length - 6).toUpperCase()}',
          items: items.isEmpty ? '-' : items,
          total: ((r['total_amount'] ?? 0) as num).toDouble(),
          createdAt: DateTime.parse(r['transacted_at'] as String).toLocal(),
        );
      }).toList();

      if (!mounted) return;
      setState(() {
        _weekRevenue    = weekRevenue;
        _weekOrders     = thisWeek.length;
        _avgOrderValue  = thisWeek.isEmpty ? 0.0 : weekRevenue / thisWeek.length;
        _revenueGrowth  = growth;
        _weeklyBars     = byWeekday;
        _topProducts    = topList.take(5).toList();
        _recentTransactions = recent;
        _loadingSales   = false;
      });
    } catch (e) {
      debugPrint('fetchSalesData error: $e');
      if (mounted) setState(() => _loadingSales = false);
    }
  }

  // bakerym2's actual products schema is `stock` / `low_stock_threshold` /
  // `is_active` (see AppProvider.loadProducts) — not stock_qty/low_stock_level/
  // status/is_out_of_stock, which this screen was querying before.
  Future<void> _fetchInventoryAlerts() async {
    try {
      final rows = List<Map<String, dynamic>>.from(
        await supabase.from('products')
            .select('id, name, stock, low_stock_threshold, image_url')
            .eq('is_active', true),
      );
      setState(() {
        _outOfStockProducts = rows.where((r) => ((r['stock'] ?? 0) as num) <= 0).toList();
        _lowStockProducts   = rows.where((r) {
          final stock = ((r['stock'] ?? 0) as num);
          final low   = ((r['low_stock_threshold'] ?? 10) as num);
          return stock > 0 && stock <= low;
        }).toList();
        _loadingInventory   = false;
      });
    } catch (e) { setState(() => _loadingInventory = false); }
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String _fmtCurrency(double v) =>
      '₱${v >= 1000 ? '${(v / 1000).toStringAsFixed(1)}k' : v.toStringAsFixed(2)}';

  String _fmtAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    return '${diff.inHours}h ${diff.inMinutes % 60}m ago';
  }

  String _fullDate() {
    const months = ['January','February','March','April','May','June',
                    'July','August','September','October','November','December'];
    const days   = ['Monday','Tuesday','Wednesday','Thursday','Friday','Saturday','Sunday'];
    final now = DateTime.now();
    return '${days[now.weekday - 1]}, ${months[now.month - 1]} ${now.day}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: SafeArea(child: Stack(children: [
        RefreshIndicator(
          color: kPrimary,
          onRefresh: () => Future.wait([_fetchInventoryAlerts(), _fetchSalesData()]),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 36, 16, 130),
            children: [
              _buildHeader(),
              const SizedBox(height: 20),
              _buildSalesCards(),
              const SizedBox(height: 20),
              _buildQuickActions(),
              const SizedBox(height: 20),
              _buildWeeklyChart(),
              const SizedBox(height: 20),
              _buildInventoryAlerts(),
              const SizedBox(height: 20),
              _buildTopProducts(),
              const SizedBox(height: 20),
              _buildRecentTransactions(),
            ],
          ),
        ),
        NotchedNavBar(
          selectedIndex: _selectedIndex,
          onTap: (i) { setState(() => _selectedIndex = i); widget.onNavTap?.call(i); },
          onFabTap: () {},
        ),
      ])),
    );
  }

  // ── Header ────────────────────────────────────────────────────────────────
  Widget _buildHeader() {
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(_greeting(),
            style: TextStyle(fontSize: 13, color: Colors.grey.shade500,
                fontFamily: 'Poppins', fontWeight: FontWeight.w500)),
        const SizedBox(height: 2),
        const Text('Dashboard',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800,
                color: Color(0xFF1A2D3D), fontFamily: 'Poppins',
                letterSpacing: -0.5, height: 1.1)),
        const SizedBox(height: 4),
        Text(_fullDate(),
            style: TextStyle(fontSize: 12, color: Colors.grey.shade400,
                fontFamily: 'Poppins')),
      ])),
      Container(
        width: 44, height: 44,
        decoration: BoxDecoration(
          color: kPrimary, borderRadius: BorderRadius.circular(14),
          boxShadow: [BoxShadow(color: kPrimary.withOpacity(0.3),
              blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: const Icon(Icons.storefront_rounded, color: Colors.white, size: 22),
      ),
    ]);
  }

  // ── Quick Actions ─────────────────────────────────────────────────────────
  Widget _buildQuickActions() {
    // Mirrors the web sidebar (owner_shell.dart), minus the items already in
    // the phone's bottom bar (Dashboard, Products, Materials, Settings).
    // Same order and icons as the web.
    void open(Widget screen) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => screen));

    final List<Map<String, dynamic>> actions = [
      {
        'icon':  Icons.receipt_long_outlined,
        'label': 'Transactions',
        'color': const Color(0xFF1D6FA4),
        'bg':    const Color(0xFFE8F2FA),
        'onTap': () => open(const OwnerTransactionsScreen()),
      },
      {
        'icon':  Icons.local_fire_department_outlined,
        'label': 'Production',
        'color': const Color(0xFFCC5500),
        'bg':    const Color(0xFFFFF0E6),
        'onTap': () => open(const OwnerProductionScreen()),
      },
      {
        'icon':  Icons.warehouse_outlined,
        'label': 'Inventory',
        'color': const Color(0xFF355872),
        'bg':    const Color(0xFFEAF1F8),
        'onTap': () => open(const InventoryScreen()),
      },
      {
        'icon':  Icons.assessment_outlined,
        'label': 'Analysis',
        'color': const Color(0xFFB91C1C),
        'bg':    const Color(0xFFFFEEEE),
        'onTap': () => open(const OwnerAnalysisScreen()),
      },
      {
        'icon':  Icons.people_outline,
        'label': 'Staff',
        'color': const Color(0xFF6A1B9A),
        'bg':    const Color(0xFFF3E5F5),
        'onTap': () => open(const StaffScreen()),
      },
    ];

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _sectionTitle('Quick Actions', icon: Icons.flash_on_rounded),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: Colors.grey.shade200,
              blurRadius: 6, offset: const Offset(0, 3))],
        ),
        child: LayoutBuilder(builder: (context, constraints) {
          // Fit as many columns as the width allows (min ~58px per item),
          // then balance rows so nothing is left alone on the last row
          // (e.g. 5 items → one row of 5, or 3+2 — never 4+1).
          const double minItemWidth = 58;
          final int maxCols =
              (constraints.maxWidth / minItemWidth).floor().clamp(1, actions.length);
          final int rows = (actions.length / maxCols).ceil();
          final int cols = (actions.length / rows).ceil();

          return Column(
            children: List.generate(rows, (row) {
              final start = row * cols;
              final end = (start + cols).clamp(0, actions.length);
              final rowItems = actions.sublist(start, end);
              return Padding(
                padding: EdgeInsets.only(bottom: row < rows - 1 ? 20 : 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Equal-width cells keep columns aligned between rows.
                    ...rowItems.map((a) => Expanded(child: _actionItem(
                      icon:  a['icon']  as IconData,
                      label: a['label'] as String,
                      color: a['color'] as Color,
                      bg:    a['bg']    as Color,
                      onTap: a['onTap'] as VoidCallback,
                    ))),
                    // Pad a short last row so its items stay in the grid.
                    for (var i = rowItems.length; i < cols; i++)
                      const Expanded(child: SizedBox()),
                  ],
                ),
              );
            }),
          );
        }),
      ),
    ]);
  }

  Widget _actionItem({
    required IconData icon,
    required String label,
    required Color color,
    required Color bg,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 52, height: 52,
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
          child: Icon(icon, color: color, size: 24),
        ),
        const SizedBox(height: 6),
        Text(label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600,
                color: Colors.grey.shade700, fontFamily: 'Poppins')),
      ]),
    );
  }

  void _comingSoon(String name) {
    // Kept for now in case you want to wire it to a future action;
    // no button currently calls this after trimming Quick Actions to
    // only the modules that exist in bakerym2.
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text('$name coming soon!',
          style: const TextStyle(fontFamily: 'Poppins', fontSize: 13)),
      backgroundColor: kPrimary,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      duration: const Duration(seconds: 2),
    ));
  }

  // ── Sales Cards ───────────────────────────────────────────────────────────
  Widget _buildSalesCards() {
    return Column(children: [
      Container(
        width: double.infinity, padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
              colors: [Color(0xFF355872), Color(0xFF4A90B8)],
              begin: Alignment.topLeft, end: Alignment.bottomRight),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [BoxShadow(color: kPrimary.withOpacity(0.35),
              blurRadius: 16, offset: const Offset(0, 6))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            const Text('This Week\'s Revenue',
                style: TextStyle(fontSize: 12, color: Colors.white70,
                    fontFamily: 'Poppins', fontWeight: FontWeight.w500)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: Colors.white.withOpacity(0.2),
                  borderRadius: BorderRadius.circular(20)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.arrow_upward_rounded, size: 11, color: Colors.greenAccent),
                const SizedBox(width: 3),
                Text('+${_revenueGrowth.toStringAsFixed(1)}%',
                    style: const TextStyle(fontSize: 11, color: Colors.greenAccent,
                        fontWeight: FontWeight.w600, fontFamily: 'Poppins')),
              ]),
            ),
          ]),
          const SizedBox(height: 8),
          Text('₱${_weekRevenue.toStringAsFixed(2)}',
              style: const TextStyle(fontSize: 32, fontWeight: FontWeight.w800,
                  color: Colors.white, fontFamily: 'Poppins', letterSpacing: -1)),
          const SizedBox(height: 4),
          Text('vs last week',
              style: TextStyle(fontSize: 11,
                  color: Colors.white.withOpacity(0.6), fontFamily: 'Poppins')),
        ]),
      ),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: _statCard(
          icon: Icons.receipt_long_rounded, label: 'Orders',
          value: '$_weekOrders', sub: 'this week',
          iconBg: const Color(0xFFEAF1F8), iconColor: kPrimary,
        )),
        const SizedBox(width: 12),
        Expanded(child: _statCard(
          icon: Icons.shopping_basket_rounded, label: 'Avg Order',
          value: _fmtCurrency(_avgOrderValue), sub: 'per transaction',
          iconBg: const Color(0xFFF3E5F5), iconColor: const Color(0xFF7B1FA2),
        )),
      ]),
    ]);
  }

  Widget _statCard({required IconData icon, required String label,
      required String value, required String sub,
      required Color iconBg, required Color iconColor}) =>
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [BoxShadow(color: Colors.grey.shade200,
                blurRadius: 6, offset: const Offset(0, 3))]),
        child: Row(children: [
          Container(width: 40, height: 40,
            decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, size: 20, color: iconColor)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label, style: TextStyle(fontSize: 11, color: Colors.grey.shade500, fontFamily: 'Poppins')),
            Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800,
                color: Color(0xFF1A2D3D), fontFamily: 'Poppins')),
            Text(sub, style: TextStyle(fontSize: 10, color: Colors.grey.shade400, fontFamily: 'Poppins')),
          ])),
        ]),
      );

  // ── Weekly Chart ──────────────────────────────────────────────────────────
  Widget _buildWeeklyChart() {
    final double maxVal = _weeklyBars.reduce((a, b) => a > b ? a : b);
    final int todayIndex = DateTime.now().weekday - 1;

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: BoxDecoration(color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: Colors.grey.shade200,
              blurRadius: 6, offset: const Offset(0, 3))]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _sectionTitle('Sales This Week', icon: Icons.bar_chart_rounded),
        const SizedBox(height: 16),
        SizedBox(
          height: 100,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(_weeklyBars.length, (i) {
              final pct = maxVal > 0 ? _weeklyBars[i] / maxVal : 0.0;
              final isToday = i == todayIndex;
              return Expanded(child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 3),
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  if (isToday) Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(_fmtCurrency(_weeklyBars[i]),
                        style: const TextStyle(fontSize: 8, fontWeight: FontWeight.w700,
                            color: kPrimary, fontFamily: 'Poppins')),
                  ),
                  Flexible(child: FractionallySizedBox(
                    heightFactor: pct.clamp(0.08, 1.0),
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: isToday ? const LinearGradient(
                            colors: [Color(0xFF355872), Color(0xFF4A90B8)],
                            begin: Alignment.bottomCenter, end: Alignment.topCenter) : null,
                        color: isToday ? null : const Color(0xFFEAF1F8),
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  )),
                  const SizedBox(height: 6),
                  Text(_weekDays[i],
                      style: TextStyle(fontSize: 11,
                          fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                          color: isToday ? kPrimary : Colors.grey.shade400,
                          fontFamily: 'Poppins')),
                ]),
              ));
            }),
          ),
        ),
      ]),
    );
  }

  // ── Inventory Alerts ──────────────────────────────────────────────────────
  Widget _buildInventoryAlerts() {
    final int total = _outOfStockProducts.length + _lowStockProducts.length;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _sectionTitle('Inventory Alerts', icon: Icons.notifications_active_rounded,
          badge: total > 0 ? total : null),
      const SizedBox(height: 12),
      if (_loadingInventory)
        const Center(child: Padding(padding: EdgeInsets.all(24),
            child: CircularProgressIndicator(color: kPrimary)))
      else if (total == 0)
        _emptyCard(Icons.check_circle_outline_rounded, 'All stocked up!',
            'No alerts at the moment.', const Color(0xFFE8F5E9), const Color(0xFF2E7D32))
      else ...[
        if (_outOfStockProducts.isNotEmpty) ...[
          _alertGroupLabel('Out of Stock', Colors.red.shade600),
          const SizedBox(height: 8),
          ..._outOfStockProducts.map((p) => _alertProductRow(p, isOut: true)),
          const SizedBox(height: 12),
        ],
        if (_lowStockProducts.isNotEmpty) ...[
          _alertGroupLabel('Low Stock', const Color(0xFFF57F17)),
          const SizedBox(height: 8),
          ..._lowStockProducts.map((p) => _alertProductRow(p, isOut: false)),
        ],
      ],
    ]);
  }

  Widget _alertGroupLabel(String label, Color color) => Row(children: [
    Container(width: 10, height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
    const SizedBox(width: 6),
    Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600,
        color: color, fontFamily: 'Poppins')),
  ]);

  Widget _alertProductRow(Map<String, dynamic> p, {required bool isOut}) {
    final String? img = p['image_url'] as String?;
    final double qty  = ((p['stock'] ?? 0) as num).toDouble();
    final double low  = ((p['low_stock_threshold'] ?? 10) as num).toDouble();
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12),
          border: Border.all(color: isOut ? const Color(0xFFFFCDD2) : const Color(0xFFFFE082)),
          boxShadow: [BoxShadow(color: Colors.grey.shade100,
              blurRadius: 4, offset: const Offset(0, 2))]),
      child: Row(children: [
        Container(width: 40, height: 40,
          decoration: BoxDecoration(color: Colors.grey.shade100,
              borderRadius: BorderRadius.circular(10)),
          child: img != null
              ? ClipRRect(borderRadius: BorderRadius.circular(10),
                  child: Image.network(img, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) =>
                          Icon(Icons.image_outlined, color: Colors.grey.shade400, size: 18)))
              : Icon(Icons.fastfood_rounded, color: Colors.grey.shade400, size: 18)),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(p['name'] as String, style: const TextStyle(fontSize: 13,
              fontWeight: FontWeight.w600, color: Color(0xFF1A2D3D), fontFamily: 'Poppins')),
          Text(isOut ? 'Out of stock' : '${qty.toInt()} / ${low.toInt()} units remaining',
              style: TextStyle(fontSize: 11,
                  color: isOut ? Colors.red.shade400 : const Color(0xFFF57F17),
                  fontFamily: 'Poppins')),
        ])),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
              color: isOut ? const Color(0xFFFFEBEE) : const Color(0xFFFFF8E1),
              borderRadius: BorderRadius.circular(8)),
          child: Text(isOut ? 'Restock' : 'Low',
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700,
                  color: isOut ? Colors.red.shade600 : const Color(0xFFF57F17),
                  fontFamily: 'Poppins')),
        ),
      ]),
    );
  }

  // ── Top Products ──────────────────────────────────────────────────────────
  Widget _buildTopProducts() {
    if (_topProducts.isEmpty) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _sectionTitle('Top Products', icon: Icons.emoji_events_rounded),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [BoxShadow(color: Colors.grey.shade200,
                  blurRadius: 6, offset: const Offset(0, 3))]),
          child: Text(_loadingSales ? 'Loading…' : 'No sales yet today',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade500,
                  fontFamily: 'Poppins')),
        ),
      ]);
    }
    final int maxQty = _topProducts.map((p) => p.qtySold).reduce((a, b) => a > b ? a : b);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _sectionTitle('Top Products', icon: Icons.emoji_events_rounded),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [BoxShadow(color: Colors.grey.shade200,
                blurRadius: 6, offset: const Offset(0, 3))]),
        child: Column(children: List.generate(_topProducts.length, (i) {
          final p = _topProducts[i];
          final pct = maxQty > 0 ? p.qtySold / maxQty : 0.0;
          final isFirst = i == 0;
          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: Row(children: [
              SizedBox(width: 22,
                  child: Text('${i + 1}', style: TextStyle(fontSize: 13,
                      fontWeight: isFirst ? FontWeight.w800 : FontWeight.w500,
                      color: isFirst ? kPrimary : Colors.grey.shade400,
                      fontFamily: 'Poppins'))),
              const SizedBox(width: 8),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text(p.name, style: TextStyle(fontSize: 13,
                      fontWeight: isFirst ? FontWeight.w700 : FontWeight.w500,
                      color: const Color(0xFF1A2D3D), fontFamily: 'Poppins')),
                  Text('${p.qtySold} sold', style: TextStyle(fontSize: 11,
                      color: Colors.grey.shade400, fontFamily: 'Poppins')),
                ]),
                const SizedBox(height: 6),
                Stack(children: [
                  Container(height: 6, decoration: BoxDecoration(
                      color: Colors.grey.shade100, borderRadius: BorderRadius.circular(3))),
                  FractionallySizedBox(widthFactor: pct,
                    child: Container(height: 6, decoration: BoxDecoration(
                      gradient: LinearGradient(colors: isFirst
                          ? [const Color(0xFF355872), const Color(0xFF4A90B8)]
                          : [Colors.grey.shade300, Colors.grey.shade200]),
                      borderRadius: BorderRadius.circular(3),
                    )),
                  ),
                ]),
              ])),
              const SizedBox(width: 12),
              Text(_fmtCurrency(p.revenue), style: const TextStyle(fontSize: 13,
                  fontWeight: FontWeight.w700, color: Color(0xFF1A2D3D), fontFamily: 'Poppins')),
            ]),
          );
        })),
      ),
    ]);
  }

  // ── Recent Transactions ───────────────────────────────────────────────────
  Widget _buildRecentTransactions() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _sectionTitle('Recent Transactions', icon: Icons.receipt_rounded),
      const SizedBox(height: 12),
      ..._recentTransactions.map((t) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [BoxShadow(color: Colors.grey.shade200,
                blurRadius: 5, offset: const Offset(0, 2))]),
        child: Row(children: [
          Container(width: 40, height: 40,
            decoration: BoxDecoration(color: const Color(0xFFEAF1F8),
                borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.receipt_long_rounded, color: kPrimary, size: 20)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.id, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700,
                color: Color(0xFF1A2D3D), fontFamily: 'Poppins')),
            const SizedBox(height: 2),
            Text(t.items, style: TextStyle(fontSize: 11, color: Colors.grey.shade500,
                fontFamily: 'Poppins'), maxLines: 1, overflow: TextOverflow.ellipsis),
          ])),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('₱${t.total.toStringAsFixed(2)}',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800,
                    color: Color(0xFF1A2D3D), fontFamily: 'Poppins')),
            const SizedBox(height: 2),
            Text(_fmtAgo(t.createdAt), style: TextStyle(fontSize: 10,
                color: Colors.grey.shade400, fontFamily: 'Poppins')),
          ]),
        ]),
      )),
    ]);
  }

  // ── Shared Widgets ────────────────────────────────────────────────────────
  Widget _sectionTitle(String title, {required IconData icon, int? badge}) =>
      Row(children: [
        Icon(icon, size: 18, color: kPrimary),
        const SizedBox(width: 7),
        Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700,
            color: Color(0xFF1A2D3D), fontFamily: 'Poppins')),
        if (badge != null) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(color: Colors.red.shade600,
                borderRadius: BorderRadius.circular(20)),
            child: Text('$badge', style: const TextStyle(fontSize: 10,
                fontWeight: FontWeight.w700, color: Colors.white, fontFamily: 'Poppins')),
          ),
        ],
      ]);

  Widget _emptyCard(IconData icon, String title, String sub, Color bg, Color fg) =>
      Container(
        width: double.infinity, padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Icon(icon, color: fg, size: 28),
          const SizedBox(width: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700,
                color: fg, fontFamily: 'Poppins')),
            Text(sub, style: TextStyle(fontSize: 11, color: fg.withOpacity(0.7),
                fontFamily: 'Poppins')),
          ]),
        ]),
      );
}