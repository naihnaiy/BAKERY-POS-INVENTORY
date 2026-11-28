// lib/screens/owner/owner_dashboard_screen.dart — Loyverse-quality Dashboard

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../providers/app_provider.dart';
import '../../models.dart';
import '../../utils/receipt_helper.dart';
import '../../main.dart';

class OwnerDashboardScreen extends StatefulWidget {
  const OwnerDashboardScreen({super.key});
  @override
  State<OwnerDashboardScreen> createState() => _OwnerDashboardScreenState();
}

class _OwnerDashboardScreenState extends State<OwnerDashboardScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      final app = context.read<AppProvider>();
      app.loadDashboard();
      app.loadAllTransactions(filter: 'all');
    });
  }

  Future<void> _refresh() async {
    final app = context.read<AppProvider>();
    await app.loadDashboard();
    await app.loadAllTransactions(filter: 'all');
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final fmt = NumberFormat.currency(symbol: '₱', decimalDigits: 2);
    final now = DateFormat('EEEE, MMMM d, yyyy').format(DateTime.now());
    final txs = app.todayTransactions;
    final revenue = txs.fold(0.0, (s, t) => s + t.totalAmount);
    final avgOrder = txs.isEmpty ? 0.0 : revenue / txs.length;
    final isWide = MediaQuery.of(context).size.width > 800;

    // Payment split
    final Map<String, double> paySplit = {};
    for (final tx in txs) {
      paySplit[tx.paymentMethod] = (paySplit[tx.paymentMethod] ?? 0) + tx.totalAmount;
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF4F7FE),
      appBar: AppBar(
        backgroundColor: kPrimary,
        elevation: 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Dashboard', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          Text(now, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.normal, color: Colors.white70)),
        ]),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Refresh',
            onPressed: _refresh,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

            // ── Hero revenue card ───────────────────────────────────────────
            _HeroCard(revenue: revenue, txCount: txs.length, avgOrder: avgOrder, fmt: fmt),
            const SizedBox(height: 16),
            // ── KPI grid ────────────────────────────────────────────────────
            _KpiGrid(app: app, isWide: isWide, fmt: fmt, txs: txs),
            const SizedBox(height: 20),
            _TrendAndSellersCard(fmt: fmt),
            const SizedBox(height: 16),
            // ── Payment split ────────────────────────────────────────────────
            if (paySplit.isNotEmpty) ...[
              _SectionTitle('Payment Breakdown'),
              const SizedBox(height: 10),
              _PaymentSplitCard(paySplit: paySplit, revenue: revenue, fmt: fmt),
              const SizedBox(height: 20),
            ],

            // ── Best/Worst sellers ───────────────────────────────────────────
            if (app.topSellers.isNotEmpty) ...[
              _SectionTitle('Product Performance Today'),
              const SizedBox(height: 10),
              isWide
                  ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Expanded(child: _SellerCard(
                          title: '🔥 Top Sellers', icon: Icons.trending_up,
                          iconColor: Colors.deepOrange,
                          sellers: app.topSellers.take(5).toList(), isTop: true)),
                      const SizedBox(width: 12),
                      Expanded(child: _SellerCard(
                          title: '📉 Slow Movers', icon: Icons.trending_down,
                          iconColor: kError,
                          sellers: app.topSellers.reversed.take(5).toList(), isTop: false)),
                    ])
                  : Column(children: [
                      _SellerCard(title: '🔥 Top Sellers', icon: Icons.trending_up,
                          iconColor: Colors.deepOrange,
                          sellers: app.topSellers.take(5).toList(), isTop: true),
                      const SizedBox(height: 12),
                      _SellerCard(title: '📉 Slow Movers', icon: Icons.trending_down,
                          iconColor: kError,
                          sellers: app.topSellers.reversed.take(5).toList(), isTop: false),
                    ]),
              const SizedBox(height: 20),
            ],

            // ── Low stock alert ─────────────────────────────────────────────
            ..._buildLowStockAlerts(app),

            // ── Recent transactions ──────────────────────────────────────────
            _SectionTitle("Today's Transactions"),
            const SizedBox(height: 10),
            if (txs.isEmpty)
              _EmptyState(icon: Icons.receipt_long_outlined, message: 'No transactions yet today.')
            else
              ...txs.take(15).map((tx) => _TxTile(tx: tx, fmt: fmt)),
          ]),
        ),
      ),
    );
  }

  List<Widget> _buildLowStockAlerts(AppProvider app) {
    final low = app.products.where((p) => p.isLowStock || p.isOutOfStock).toList();
    if (low.isEmpty) return [];
    return [
      _SectionTitle('⚠️ Stock Alerts'),
      const SizedBox(height: 10),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: kWarning.withAlpha(80)),
           boxShadow: [
              BoxShadow(color: kWarning.withAlpha(30), blurRadius: 16, spreadRadius: 1, offset: const Offset(0, 6)),
              BoxShadow(color: Colors.black.withAlpha(8), blurRadius: 4, offset: const Offset(0, 2)),
            ],
        ),
        child: Column(
          children: low.map((p) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(children: [
              Icon(
                p.isOutOfStock ? Icons.remove_shopping_cart : Icons.warning_amber,
                color: p.isOutOfStock ? kError : kWarning, size: 18,
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(p.name, style: const TextStyle(fontSize: 13, color: kTextDark))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: p.isOutOfStock ? const Color(0xFFFFEBEE) : const Color(0xFFFFF3E0),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  p.isOutOfStock ? 'OUT' : '${p.stock} left',
                  style: TextStyle(
                    fontSize: 11, fontWeight: FontWeight.bold,
                    color: p.isOutOfStock ? kError : kWarning,
                  ),
                ),
              ),
            ]),
          )).toList(),
        ),
      ),
      const SizedBox(height: 20),
    ];
  }
}

class _HeroCard extends StatelessWidget {
  final double revenue, avgOrder;
  final int txCount;
  final NumberFormat fmt;
  const _HeroCard({required this.revenue, required this.txCount,
      required this.avgOrder, required this.fmt});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [kPrimary, kPrimaryDark],
          begin: Alignment.topLeft, end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(color: Color(0x552A4659), blurRadius: 28, spreadRadius: 2, offset: Offset(0, 10)),
          BoxShadow(color: Color(0x1A2A4659), blurRadius: 8, offset: Offset(0, 3)),
        ],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Row(children: [
          Icon(Icons.today_rounded, color: Colors.white70, size: 14),
          SizedBox(width: 4),
          Text("Today's Revenue", style: TextStyle(color: Colors.white70, fontSize: 12)),
        ]),
        const SizedBox(height: 8),
        Text(fmt.format(revenue),
            style: const TextStyle(
                color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold)),
        const SizedBox(height: 16),
        Row(children: [
          _HeroStat(label: 'Orders', value: '$txCount', icon: Icons.receipt_rounded),
          const SizedBox(width: 24),
          _HeroStat(
              label: 'Avg. Order', value: fmt.format(avgOrder), icon: Icons.bar_chart_rounded),
        ]),
      ]),
    );
  }
}

class _HeroStat extends StatelessWidget {
  final String label, value;
  final IconData icon;
  const _HeroStat({required this.label, required this.value, required this.icon});

  @override
  Widget build(BuildContext context) => Row(children: [
        Container(
          padding: const EdgeInsets.all(6),
          decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(8)),
          child: Icon(icon, color: Colors.white, size: 16),
        ),
        const SizedBox(width: 8),
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(value,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 15)),
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 10)),
        ]),
      ]);
}
// ─── Trend + Best Sellers Split Card ─────────────────────────────────────────

class _TrendAndSellersCard extends StatefulWidget {
  final NumberFormat fmt;
  const _TrendAndSellersCard({required this.fmt});

  @override
  State<_TrendAndSellersCard> createState() => _TrendAndSellersCardState();
}

class _TrendAndSellersCardState extends State<_TrendAndSellersCard> {
  String _selected = 'Today';
  final _options = ['Today', '7D', '30D'];

  List<BakeryTransaction> _filterTxs(AppProvider app) {
    final now = DateTime.now();
    return app.allTransactions.where((tx) {
      if (_selected == 'Today') {
        return tx.transactedAt.year == now.year &&
            tx.transactedAt.month == now.month &&
            tx.transactedAt.day == now.day;
      }
      final days = _selected == '7D' ? 7 : 30;
      return tx.transactedAt.isAfter(now.subtract(Duration(days: days)));
    }).toList();
  }

  List<MapEntry<String, double>> _buildRevenue(List<BakeryTransaction> txs) {
    final now = DateTime.now();
    final Map<String, double> map = {};

    if (_selected == 'Today') {
      for (int h = 0; h <= now.hour; h++) {
        map['${h.toString().padLeft(2, '0')}h'] = 0.0;
      }
      for (final tx in txs) {
        final key = '${tx.transactedAt.hour.toString().padLeft(2, '0')}h';
        if (map.containsKey(key)) map[key] = (map[key] ?? 0) + tx.totalAmount;
      }
    } else {
      final days = _selected == '7D' ? 7 : 30;
      for (int i = days - 1; i >= 0; i--) {
        final d = now.subtract(Duration(days: i));
        map[DateFormat('MM/dd').format(d)] = 0.0;
      }
      for (final tx in txs) {
        final key = DateFormat('MM/dd').format(tx.transactedAt);
        if (map.containsKey(key)) map[key] = (map[key] ?? 0) + tx.totalAmount;
      }
    }
    return map.entries.toList();
  }

  List<MapEntry<String, int>> _buildTopSellers(List<BakeryTransaction> txs) {
    final Map<String, int> counts = {};
    for (final tx in txs) {
      for (final item in tx.items) {
        counts[item.productName] =
            (counts[item.productName] ?? 0) + item.quantity;
      }
    }
    final sorted = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return sorted.take(5).toList();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final filteredTxs = _filterTxs(app);
    final revenueData = _buildRevenue(filteredTxs);
    final topSellers = _buildTopSellers(filteredTxs);
    final totalRevenue = filteredTxs.fold(0.0, (s, t) => s + t.totalAmount);
    final maxRevenue = revenueData.fold(0.0, (m, e) => e.value > m ? e.value : m);
    final maxQty = topSellers.isEmpty ? 1 : topSellers.first.value;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: kPrimary.withAlpha(30), blurRadius: 20, spreadRadius: 1, offset: const Offset(0, 7)),
          BoxShadow(color: Colors.black.withAlpha(10), blurRadius: 5, offset: const Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [

          // ── Shared header + toggle ────────────────────────────────────────
          Row(children: [
            const Expanded(
              child: Text('Performance',
                  style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 14,
                      color: kTextDark)),
            ),
            Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF4F7FE),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: _options.map((opt) {
                  final active = opt == _selected;
                  return GestureDetector(
                    onTap: () => setState(() => _selected = opt),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: active ? kPrimary : Colors.transparent,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(opt,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: active ? Colors.white : Colors.grey,
                          )),
                    ),
                  );
                }).toList(),
              ),
            ),
          ]),

          const SizedBox(height: 16),
          const Divider(height: 1, color: Color(0xFFEAF1F8)),
          const SizedBox(height: 16),

          // ── Split layout ──────────────────────────────────────────────────
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [

              // ── LEFT: Revenue area chart ──────────────────────────────────
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      const Icon(Icons.show_chart_rounded,
                          color: kPrimary, size: 13),
                      const SizedBox(width: 4),
                      const Text('Revenue',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: kTextDark)),
                    ]),
                    const SizedBox(height: 2),
                    Text(widget.fmt.format(totalRevenue),
                        style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: kPrimary)),
                    const SizedBox(height: 10),

                    // Area chart
                    SizedBox(
                      height: 110,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _AreaChartPainter(
                          data: revenueData,
                          maxValue: maxRevenue,
                          lineColor: const Color.fromARGB(255, 160, 36, 129),
                          fillColor: const Color.fromARGB(255, 192, 61, 166).withAlpha(40),
                        ),
                      ),
                    ),

                    // X-axis labels
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            revenueData.isNotEmpty
                                ? revenueData.first.key
                                : '',
                            style: const TextStyle(
                                fontSize: 7, color: Colors.grey),
                          ),
                          if (revenueData.length > 2)
                            Text(
                              revenueData[revenueData.length ~/ 2].key,
                              style: const TextStyle(
                                  fontSize: 7, color: Colors.grey),
                            ),
                          Text(
                            revenueData.isNotEmpty
                                ? revenueData.last.key
                                : '',
                            style: TextStyle(
                              fontSize: 7,
                              color: kPrimary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // ── Divider ───────────────────────────────────────────────────
              Container(
                width: 1,
                height: 160,
                margin: const EdgeInsets.symmetric(horizontal: 12),
                color: const Color(0xFFEAF1F8),
              ),

              // ── RIGHT: Best sellers horizontal bar chart ──────────────────
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(children: [
                      const Icon(Icons.local_fire_department_rounded,
                          color: Colors.deepOrange, size: 13),
                      const SizedBox(width: 4),
                      const Text('Best Sellers',
                          style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: kTextDark)),
                    ]),
                    const SizedBox(height: 12),

                    if (topSellers.isEmpty)
                      const Padding(
                        padding: EdgeInsets.only(top: 20),
                        child: Text('No sales yet',
                            style: TextStyle(
                                color: Colors.grey, fontSize: 12)),
                      )
                    else
                      ...topSellers.asMap().entries.map((entry) {
                        final rank = entry.key + 1;
                        final item = entry.value;
                        final barFrac =
                            maxQty > 0 ? item.value / maxQty : 0.0;
                        final isFirst = rank == 1;
                        final barColor =
                            isFirst ? Colors.deepOrange : kPrimary;

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(children: [
                                Expanded(
                                  child: Text(item.key,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: kTextDark,
                                        fontWeight: isFirst
                                            ? FontWeight.bold
                                            : FontWeight.normal,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: barColor.withAlpha(22),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text('${item.value}',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                        color: barColor,
                                      )),
                                ),
                              ]),
                              const SizedBox(height: 4),

                              // Horizontal bar
                              LayoutBuilder(
                                builder: (context, constraints) {
                                  return Stack(children: [
                                    Container(
                                      height: 6,
                                      width: constraints.maxWidth,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEAF1F8),
                                        borderRadius:
                                            BorderRadius.circular(3),
                                      ),
                                    ),
                                    AnimatedContainer(
                                      duration: const Duration(
                                          milliseconds: 400),
                                      curve: Curves.easeOut,
                                      height: 6,
                                      width: constraints.maxWidth * barFrac,
                                      decoration: BoxDecoration(
                                        color: barColor,
                                        borderRadius:
                                            BorderRadius.circular(3),
                                      ),
                                    ),
                                  ]);
                                },
                              ),
                            ],
                          ),
                        );
                      }),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AreaChartPainter extends CustomPainter {
  final List<MapEntry<String, double>> data;
  final double maxValue;
  final Color lineColor;
  final Color fillColor;

  const _AreaChartPainter({
    required this.data,
    required this.maxValue,
    required this.lineColor,
    required this.fillColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (data.isEmpty) return;

    final n = data.length;
    final max = maxValue > 0 ? maxValue : 1;
    const topPad = 8.0;
    const botPad = 4.0;
    final chartH = size.height - topPad - botPad;

    final points = List.generate(n, (i) {
      final x = n == 1 ? size.width / 2 : (i / (n - 1)) * size.width;
      final y = topPad + chartH - (data[i].value / max) * chartH;
      return Offset(x, y);
    });

    final gridPaint = Paint()
      ..color = const Color(0xFFEEF2FF)
      ..strokeWidth = 0.5;
    for (int i = 1; i <= 3; i++) {
      final y = topPad + (chartH / 3) * i;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), gridPaint);
    }

    Path buildSmoothPath() {
      final path = Path();
      path.moveTo(points.first.dx, points.first.dy);
      for (int i = 0; i < points.length - 1; i++) {
        final cp1 = Offset(
          points[i].dx + (points[i + 1].dx - points[i].dx) * 0.5,
          points[i].dy,
        );
        final cp2 = Offset(
          points[i].dx + (points[i + 1].dx - points[i].dx) * 0.5,
          points[i + 1].dy,
        );
        path.cubicTo(
            cp1.dx, cp1.dy, cp2.dx, cp2.dy,
            points[i + 1].dx, points[i + 1].dy);
      }
      return path;
    }

    final fillPath = Path()
      ..moveTo(points.first.dx, size.height)
      ..lineTo(points.first.dx, points.first.dy);
    final smoothPath = buildSmoothPath();
    fillPath.addPath(smoothPath, Offset.zero);
    fillPath
      ..lineTo(points.last.dx, size.height)
      ..close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..color = fillColor
        ..style = PaintingStyle.fill,
    );

    canvas.drawPath(
      buildSmoothPath(),
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    // Dot on latest point
    canvas.drawCircle(points.last, 4, Paint()..color = lineColor);
    canvas.drawCircle(points.last, 2, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_AreaChartPainter old) =>
      old.data != data || old.maxValue != maxValue;
}

// ─── KPI Grid ─────────────────────────────────────────────────────────────────
class _KpiGrid extends StatelessWidget {
  final AppProvider app;
  final bool isWide;
  final NumberFormat fmt;
  final List<BakeryTransaction> txs;
  const _KpiGrid({required this.app, required this.isWide, required this.fmt, required this.txs});

  @override
  Widget build(BuildContext context) {
    final vatTotal = txs.fold(0.0, (s, t) => s + t.vatAmount);
    return GridView.count(
      crossAxisCount: isWide ? 4 : 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      crossAxisSpacing: 12, mainAxisSpacing: 12, childAspectRatio: 1.3,
      children: [
        _KpiCard(label: 'Products', value: '${app.products.length}',
            icon: Icons.inventory_2_rounded, color: Colors.teal),
        _KpiCard(label: 'Low Stock', value: '${app.stats.lowStockCount}',
            icon: Icons.warning_amber_rounded,
            color: app.stats.lowStockCount > 0 ? kError : kSuccess),
        _KpiCard(label: 'VAT Collected', value: fmt.format(vatTotal),
            icon: Icons.account_balance_rounded, color: Colors.purple),
        _KpiCard(label: 'Produced Today', value: '${app.stats.producedToday}',
            icon: Icons.local_fire_department_rounded, color: Colors.deepOrange),
      ],
    );
  }
}

class _KpiCard extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color color;
  const _KpiCard({required this.label, required this.value, required this.icon, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(color: color.withAlpha(45), blurRadius: 18, spreadRadius: 1, offset: const Offset(0, 6)),
            BoxShadow(color: Colors.black.withAlpha(10), blurRadius: 4, offset: const Offset(0, 2)),
          ],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
                color: color.withAlpha(22), borderRadius: BorderRadius.circular(10)),
            child: Icon(icon, color: color, size: 20),
          ),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(value,
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
            Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
          ]),
        ]),
      );
}

// ─── Payment Split Card ───────────────────────────────────────────────────────
class _PaymentSplitCard extends StatelessWidget {
  final Map<String, double> paySplit;
  final double revenue;
  final NumberFormat fmt;
  const _PaymentSplitCard({required this.paySplit, required this.revenue, required this.fmt});

  static const _methodColors = {
    'Cash':  Color(0xFF66BB6A),
    'Card':  Color(0xFF355872),
    'GCash': Color(0xFF7E57C2),
  };
  static const _methodIcons = {
    'Cash':  Icons.payments_rounded,
    'Card':  Icons.credit_card_rounded,
    'GCash': Icons.qr_code_rounded,
  };

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(color: Colors.black.withAlpha(18), blurRadius: 16, spreadRadius: 1, offset: const Offset(0, 6)),
          BoxShadow(color: Colors.black.withAlpha(8), blurRadius: 4, offset: const Offset(0, 2)),
        ]),
      child: Column(
        children: paySplit.entries.map((e) {
          final pct = revenue > 0 ? e.value / revenue : 0.0;
          final color = _methodColors[e.key] ?? kPrimary;
          final icon = _methodIcons[e.key] ?? Icons.payment;
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(children: [
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                      color: color.withAlpha(25), borderRadius: BorderRadius.circular(8)),
                  child: Icon(icon, color: color, size: 16),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(e.key,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: kTextDark))),
                Text(fmt.format(e.value),
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: color)),
                const SizedBox(width: 8),
                Text('${(pct * 100).toStringAsFixed(1)}%',
                    style: const TextStyle(fontSize: 11, color: Colors.grey)),
              ]),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: pct, minHeight: 6,
                  backgroundColor: const Color(0xFFEAF1F8),
                  valueColor: AlwaysStoppedAnimation(color),
                ),
              ),
            ]),
          );
        }).toList(),
      ),
    );
  }
}

class _SellerCard extends StatelessWidget {
  final String title;
  final List<MapEntry<String, int>> sellers;
  final bool isTop;
  final IconData icon;
  final Color iconColor;
  const _SellerCard({required this.title, required this.sellers,
      required this.isTop, required this.icon, required this.iconColor});

  @override
  Widget build(BuildContext context) {
    final max = sellers.isEmpty ? 1 : sellers.first.value.toDouble();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(color: Colors.black.withAlpha(18), blurRadius: 16, spreadRadius: 1, offset: const Offset(0, 6)),
            BoxShadow(color: Colors.black.withAlpha(8), blurRadius: 4, offset: const Offset(0, 2)),
          ]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(icon, color: iconColor, size: 18),
          const SizedBox(width: 6),
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: kTextDark)),
        ]),
        const SizedBox(height: 12),
        if (sellers.isEmpty)
          const Text('No data yet', style: TextStyle(color: Colors.grey, fontSize: 12))
        else
          ...sellers.asMap().entries.map((entry) {
            final rank = entry.key + 1;
            final item = entry.value;
            final barWidth = max > 0 ? item.value / max : 0.0;
            final barColor = isTop ? kPrimary : kError;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Container(
                    width: 20, height: 20,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                        color: isTop ? kPrimary : kError,
                        borderRadius: BorderRadius.circular(10)),
                    child: Text('$rank',
                        style: const TextStyle(color: Colors.white, fontSize: 10,
                            fontWeight: FontWeight.bold)),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(item.key,
                      style: const TextStyle(fontSize: 12, color: kTextDark),
                      maxLines: 1, overflow: TextOverflow.ellipsis)),
                  Text('${item.value} pcs',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold,
                          color: isTop ? kPrimary : kError)),
                ]),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: barWidth, minHeight: 4,
                    backgroundColor: const Color(0xFFEAF1F8),
                    valueColor: AlwaysStoppedAnimation(barColor),
                  ),
                ),
              ]),
            );
          }),
      ]),
    );
  }
}

// ─── Transaction Tile ─────────────────────────────────────────────────────────
class _TxTile extends StatelessWidget {
  final BakeryTransaction tx;
  final NumberFormat fmt;
  const _TxTile({required this.tx, required this.fmt});

  static const _methodColors = {
    'Cash':  Color(0xFF66BB6A),
    'Card':  Color(0xFF355872),
    'GCash': Color(0xFF7E57C2),
  };

  @override
  Widget build(BuildContext context) {
    final color = _methodColors[tx.paymentMethod] ?? kPrimary;
    final t = tx.transactedAt;
    final txNum = 'TX-${t.year}${t.month.toString().padLeft(2,'0')}${t.day.toString().padLeft(2,'0')}-${t.hour.toString().padLeft(2,'0')}${t.minute.toString().padLeft(2,'0')}';

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12),side: BorderSide(color: Colors.black.withAlpha(10))),
      elevation: 0,
      shadowColor: Colors.transparent,
      child: ListTile(
        leading: Container(
          width: 42, height: 42,
          decoration: BoxDecoration(
              color: color.withAlpha(22), borderRadius: BorderRadius.circular(10)),
          child: Icon(Icons.receipt_rounded, color: color, size: 20),
        ),
        title: Row(children: [
          Text(fmt.format(tx.totalAmount),
              style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 15)),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFEAF1F8),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(txNum,
                style: const TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w600,
                  color: kTextMid,
                  letterSpacing: 0.5,
                )),
          ),
        ]),
        subtitle: Text(
            '${tx.cashierName}  ·  ${tx.items.length} item(s)  ·  ${tx.paymentMethod}',
            style: const TextStyle(fontSize: 11, color: Colors.grey)),
        trailing: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(DateFormat('h:mm a').format(tx.transactedAt),
              style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.w500)),
          GestureDetector(
            onTap: () => showReceiptDialog(context, tx),
            child: const Text('Reprint',
                style: TextStyle(fontSize: 10, color: kPrimary, fontWeight: FontWeight.bold)),
          ),
        ]),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);
  @override
  Widget build(BuildContext context) => Text(text,
      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: kTextDark));
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String message;
  const _EmptyState({required this.icon, required this.message});
  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(children: [
            Icon(icon, size: 48, color: kAccent),
            const SizedBox(height: 8),
            Text(message, style: const TextStyle(color: Colors.grey)),
          ]),
        ),
      );
}
