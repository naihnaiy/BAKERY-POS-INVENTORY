import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'nav_bar.dart';

const Color kPrimary = Color(0xFF355872);
const Color kAccent  = Color(0xFF4A90B8);

final supabase = Supabase.instance.client;

class _Transaction {
  final String id;
  final String items;
  final double total;
  final DateTime createdAt;

  const _Transaction({
    required this.id,
    required this.items,
    required this.total,
    required this.createdAt,
  });
}

class _TopProduct {
  final String name;
  final int qtySold;
  final double revenue;
  final String? imageUrl;

  const _TopProduct({
    required this.name,
    required this.qtySold,
    required this.revenue,
    this.imageUrl,
  });
}

class DashboardScreen extends StatefulWidget {
  final ValueChanged<int>? onNavTap;

  const DashboardScreen({super.key, this.onNavTap});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _selectedIndex = 0;

  List<Map<String, dynamic>> _lowStockProducts  = [];
  List<Map<String, dynamic>> _outOfStockProducts = [];
  bool _loadingInventory = true;

  final double _weekRevenue   = 18450.00;
  final int    _weekOrders    = 214;
  final double _avgOrderValue = 86.20;
  final double _revenueGrowth = 12.4; // % vs last week

  final List<_Transaction> _recentTransactions = [
    _Transaction(id: 'ORD-0091', items: 'Iced Latte × 2, Croissant × 1', total: 320.00,
        createdAt: DateTime.now().subtract(const Duration(minutes: 8))),
    _Transaction(id: 'ORD-0090', items: 'Americano × 1, Sandwich × 2',   total: 415.00,
        createdAt: DateTime.now().subtract(const Duration(minutes: 23))),
    _Transaction(id: 'ORD-0089', items: 'Matcha Latte × 3',               total: 480.00,
        createdAt: DateTime.now().subtract(const Duration(minutes: 41))),
    _Transaction(id: 'ORD-0088', items: 'Espresso × 1, Muffin × 1',       total: 195.00,
        createdAt: DateTime.now().subtract(const Duration(hours: 1, minutes: 5))),
    _Transaction(id: 'ORD-0087', items: 'Cold Brew × 2, Bagel × 1',       total: 370.00,
        createdAt: DateTime.now().subtract(const Duration(hours: 1, minutes: 38))),
  ];

  final List<_TopProduct> _topProducts = [
    _TopProduct(name: 'Iced Latte',    qtySold: 87,  revenue: 6960.00),
    _TopProduct(name: 'Cold Brew',     qtySold: 64,  revenue: 5120.00),
    _TopProduct(name: 'Matcha Latte',  qtySold: 58,  revenue: 4640.00),
    _TopProduct(name: 'Croissant',     qtySold: 52,  revenue: 2080.00),
    _TopProduct(name: 'Americano',     qtySold: 49,  revenue: 2450.00),
  ];

  final List<double> _weeklyBars = [2100, 3200, 2800, 3900, 2600, 4200, 3150];
  static const List<String> _weekDays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

  @override
  void initState() {
    super.initState();
    _fetchInventoryAlerts();
  }

  Future<void> _fetchInventoryAlerts() async {
    try {
      final rows = List<Map<String, dynamic>>.from(
        await supabase
            .from('products')
            .select('id, name, stock_qty, low_stock_level, is_out_of_stock, is_low_stock, image_url')
            .eq('status', 'active')
            .or('is_out_of_stock.eq.true,is_low_stock.eq.true')
            .order('is_out_of_stock', ascending: false),
      );
      setState(() {
        _outOfStockProducts = rows.where((r) => r['is_out_of_stock'] == true).toList();
        _lowStockProducts   = rows.where((r) => r['is_low_stock'] == true && r['is_out_of_stock'] == false).toList();
        _loadingInventory   = false;
      });
    } catch (e) {
      setState(() => _loadingInventory = false);
    }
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
      body: SafeArea(
        child: Stack(children: [
          RefreshIndicator(
            color: kPrimary,
            onRefresh: _fetchInventoryAlerts,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 36, 16, 130),
              children: [
                _buildHeader(),
                const SizedBox(height: 20),
                _buildSalesCards(),
                const SizedBox(height: 8),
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
            onTap: (i) {
              setState(() => _selectedIndex = i);
              widget.onNavTap?.call(i);
            },
            onFabTap: () {},
          ),
        ]),
      ),
    );
  }

  Widget _buildHeader() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
          ]),
        ),
        Container(
          width: 44, height: 44,
          decoration: BoxDecoration(
            color: kPrimary,
            borderRadius: BorderRadius.circular(14),
            boxShadow: [BoxShadow(color: kPrimary.withOpacity(0.3),
                blurRadius: 10, offset: const Offset(0, 4))],
          ),
          child: const Icon(Icons.storefront_rounded, color: Colors.white, size: 22),
        ),
      ],
    );
  }

  Widget _buildSalesCards() {
    return Column(children: [
      // Main revenue card
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF355872), Color(0xFF4A90B8)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(color: kPrimary.withOpacity(0.35),
                blurRadius: 16, offset: const Offset(0, 6)),
          ],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            const Text('This Week\'s Revenue',
                style: TextStyle(fontSize: 12, color: Colors.white70,
                    fontFamily: 'Poppins', fontWeight: FontWeight.w500)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.2),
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
              style: TextStyle(fontSize: 11, color: Colors.white.withOpacity(0.6),
                  fontFamily: 'Poppins')),
        ]),
      ),
      const SizedBox(height: 12),

      Row(children: [
        Expanded(child: _statCard(
          icon: Icons.receipt_long_rounded,
          label: 'Orders',
          value: '$_weekOrders',
          sub: 'this week',
          iconBg: const Color(0xFFEAF1F8),
          iconColor: kPrimary,
        )),
        const SizedBox(width: 12),
        Expanded(child: _statCard(
          icon: Icons.shopping_basket_rounded,
          label: 'Avg Order',
          value: _fmtCurrency(_avgOrderValue),
          sub: 'per transaction',
          iconBg: const Color(0xFFF3E5F5),
          iconColor: const Color(0xFF7B1FA2),
        )),
      ]),
    ]);
  }

  Widget _statCard({
    required IconData icon,
    required String label,
    required String value,
    required String sub,
    required Color iconBg,
    required Color iconColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.grey.shade200, blurRadius: 6, offset: const Offset(0, 3))],
      ),
      child: Row(children: [
        Container(
          width: 40, height: 40,
          decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(12)),
          child: Icon(icon, size: 20, color: iconColor),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label,
              style: TextStyle(fontSize: 11, color: Colors.grey.shade500,
                  fontFamily: 'Poppins')),
          Text(value,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800,
                  color: Color(0xFF1A2D3D), fontFamily: 'Poppins')),
          Text(sub,
              style: TextStyle(fontSize: 10, color: Colors.grey.shade400,
                  fontFamily: 'Poppins')),
        ])),
      ]),
    );
  }

  Widget _buildWeeklyChart() {
    final double maxVal = _weeklyBars.reduce((a, b) => a > b ? a : b);
    final int todayIndex = DateTime.now().weekday - 1; // 0 = Monday

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.grey.shade200, blurRadius: 6, offset: const Offset(0, 3))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _sectionTitle('Sales This Week', icon: Icons.bar_chart_rounded),
        const SizedBox(height: 16),
        SizedBox(
          height: 100,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: List.generate(_weeklyBars.length, (i) {
              final pct = _weeklyBars[i] / maxVal;
              final isToday = i == todayIndex;
              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (isToday)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Text(_fmtCurrency(_weeklyBars[i]),
                              style: const TextStyle(fontSize: 8, fontWeight: FontWeight.w700,
                                  color: kPrimary, fontFamily: 'Poppins')),
                        ),
                      Flexible(
                        child: FractionallySizedBox(
                          heightFactor: pct.clamp(0.08, 1.0),
                          child: Container(
                            decoration: BoxDecoration(
                              gradient: isToday
                                  ? const LinearGradient(
                                      colors: [Color(0xFF355872), Color(0xFF4A90B8)],
                                      begin: Alignment.bottomCenter,
                                      end: Alignment.topCenter)
                                  : null,
                              color: isToday ? null : const Color(0xFFEAF1F8),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(_weekDays[i],
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: isToday ? FontWeight.w700 : FontWeight.w400,
                              color: isToday ? kPrimary : Colors.grey.shade400,
                              fontFamily: 'Poppins')),
                    ],
                  ),
                ),
              );
            }),
          ),
        ),
      ]),
    );
  }

  Widget _buildInventoryAlerts() {
    final int total = _outOfStockProducts.length + _lowStockProducts.length;

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _sectionTitle('Inventory Alerts',
          icon: Icons.notifications_active_rounded,
          badge: total > 0 ? total : null),
      const SizedBox(height: 12),

      if (_loadingInventory)
        const Center(child: Padding(
          padding: EdgeInsets.all(24),
          child: CircularProgressIndicator(color: kPrimary),
        ))
      else if (total == 0)
        _emptyCard(Icons.check_circle_outline_rounded,
            'All stocked up!', 'No alerts at the moment.', const Color(0xFFE8F5E9),
            const Color(0xFF2E7D32))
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
    final double qty  = ((p['stock_qty'] ?? 0) as num).toDouble();
    final double low  = ((p['low_stock_level'] ?? 5) as num).toDouble();

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isOut ? const Color(0xFFFFCDD2) : const Color(0xFFFFE082),
        ),
        boxShadow: [BoxShadow(color: Colors.grey.shade100, blurRadius: 4, offset: const Offset(0, 2))],
      ),
      child: Row(children: [
        Container(
          width: 40, height: 40,
          decoration: BoxDecoration(
              color: Colors.grey.shade100, borderRadius: BorderRadius.circular(10)),
          child: img != null
              ? ClipRRect(borderRadius: BorderRadius.circular(10),
                  child: Image.network(img, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Icon(Icons.image_outlined,
                          color: Colors.grey.shade400, size: 18)))
              : Icon(Icons.fastfood_rounded, color: Colors.grey.shade400, size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(p['name'] as String,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600,
                  color: Color(0xFF1A2D3D), fontFamily: 'Poppins')),
          Text(isOut ? 'Out of stock' : '${qty.toInt()} / ${low.toInt()} units remaining',
              style: TextStyle(fontSize: 11,
                  color: isOut ? Colors.red.shade400 : const Color(0xFFF57F17),
                  fontFamily: 'Poppins')),
        ])),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: isOut ? const Color(0xFFFFEBEE) : const Color(0xFFFFF8E1),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(isOut ? 'Restock' : 'Low',
              style: TextStyle(
                  fontSize: 10, fontWeight: FontWeight.w700,
                  color: isOut ? Colors.red.shade600 : const Color(0xFFF57F17),
                  fontFamily: 'Poppins')),
        ),
      ]),
    );
  }

  Widget _buildTopProducts() {
    final int maxQty = _topProducts.map((p) => p.qtySold).reduce((a, b) => a > b ? a : b);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _sectionTitle('Top Products', icon: Icons.emoji_events_rounded),
      const SizedBox(height: 12),
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: Colors.grey.shade200, blurRadius: 6, offset: const Offset(0, 3))],
        ),
        child: Column(
          children: List.generate(_topProducts.length, (i) {
            final p = _topProducts[i];
            final pct = p.qtySold / maxQty;
            final isFirst = i == 0;
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(children: [
                SizedBox(
                  width: 22,
                  child: Text('${i + 1}',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: isFirst ? FontWeight.w800 : FontWeight.w500,
                          color: isFirst ? kPrimary : Colors.grey.shade400,
                          fontFamily: 'Poppins')),
                ),
                const SizedBox(width: 8),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Text(p.name,
                          style: TextStyle(
                              fontSize: 13,
                              fontWeight: isFirst ? FontWeight.w700 : FontWeight.w500,
                              color: const Color(0xFF1A2D3D),
                              fontFamily: 'Poppins')),
                      Text('${p.qtySold} sold',
                          style: TextStyle(fontSize: 11, color: Colors.grey.shade400,
                              fontFamily: 'Poppins')),
                    ]),
                    const SizedBox(height: 6),
                    Stack(children: [
                      Container(height: 6,
                          decoration: BoxDecoration(
                              color: Colors.grey.shade100,
                              borderRadius: BorderRadius.circular(3))),
                      FractionallySizedBox(
                        widthFactor: pct,
                        child: Container(
                          height: 6,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: isFirst
                                  ? [const Color(0xFF355872), const Color(0xFF4A90B8)]
                                  : [Colors.grey.shade300, Colors.grey.shade200],
                            ),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ]),
                  ],
                )),
                const SizedBox(width: 12),
                Text(_fmtCurrency(p.revenue),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700,
                        color: Color(0xFF1A2D3D), fontFamily: 'Poppins')),
              ]),
            );
          }),
        ),
      ),
    ]);
  }

  Widget _buildRecentTransactions() {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _sectionTitle('Recent Transactions', icon: Icons.receipt_rounded),
      const SizedBox(height: 12),
      ..._recentTransactions.map((t) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [BoxShadow(color: Colors.grey.shade200, blurRadius: 5, offset: const Offset(0, 2))],
        ),
        child: Row(children: [
          Container(
            width: 40, height: 40,
            decoration: BoxDecoration(
                color: const Color(0xFFEAF1F8), borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.receipt_long_rounded, color: kPrimary, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t.id,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700,
                    color: Color(0xFF1A2D3D), fontFamily: 'Poppins')),
            const SizedBox(height: 2),
            Text(t.items,
                style: TextStyle(fontSize: 11, color: Colors.grey.shade500,
                    fontFamily: 'Poppins'),
                maxLines: 1, overflow: TextOverflow.ellipsis),
          ])),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('₱${t.total.toStringAsFixed(2)}',
                style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800,
                    color: Color(0xFF1A2D3D), fontFamily: 'Poppins')),
            const SizedBox(height: 2),
            Text(_fmtAgo(t.createdAt),
                style: TextStyle(fontSize: 10, color: Colors.grey.shade400,
                    fontFamily: 'Poppins')),
          ]),
        ]),
      )),
    ]);
  }

  Widget _sectionTitle(String title, {required IconData icon, int? badge}) => Row(children: [
    Icon(icon, size: 18, color: kPrimary),
    const SizedBox(width: 7),
    Text(title,
        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700,
            color: Color(0xFF1A2D3D), fontFamily: 'Poppins')),
    if (badge != null) ...[
      const SizedBox(width: 8),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(
            color: Colors.red.shade600, borderRadius: BorderRadius.circular(20)),
        child: Text('$badge',
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700,
                color: Colors.white, fontFamily: 'Poppins')),
      ),
    ],
  ]);

  Widget _emptyCard(IconData icon, String title, String sub, Color bg, Color fg) =>
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(14)),
        child: Row(children: [
          Icon(icon, color: fg, size: 28),
          const SizedBox(width: 12),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700,
                    color: fg, fontFamily: 'Poppins')),
            Text(sub,
                style: TextStyle(fontSize: 11, color: fg.withOpacity(0.7),
                    fontFamily: 'Poppins')),
          ]),
        ]),
      );
}