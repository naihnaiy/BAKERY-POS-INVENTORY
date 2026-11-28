// lib/screens/cashier/cashier_sales_screen.dart
// Cashier Today's Sales — with graphs, receipt reprint, real-time refresh

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../models.dart';
import '../../providers/app_provider.dart';
import '../../utils/receipt_helper.dart';
import '../../main.dart';

class CashierSalesScreen extends StatefulWidget {
  const CashierSalesScreen({super.key});
  @override
  State<CashierSalesScreen> createState() => _CashierSalesScreenState();
}

class _CashierSalesScreenState extends State<CashierSalesScreen>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final app = context.watch<AppProvider>();
    final fmt = NumberFormat.currency(symbol: '₱', decimalDigits: 2);
    final now = DateFormat('EEEE, MMMM d, yyyy').format(DateTime.now());
    final txs = app.todayTransactions;
    final totalSales = txs.fold(0.0, (s, t) => s + t.totalAmount);
    final topSellers = app.topSellers;

    // Payment split
    final Map<String, double> paySplit = {};
    for (final tx in txs) {
      paySplit[tx.paymentMethod] = (paySplit[tx.paymentMethod] ?? 0) + tx.totalAmount;
    }

    // Hourly sales data for bar chart (6am-10pm)
    final hourlySales = List.filled(17, 0.0); // index 0 = 6am, 16 = 10pm
    for (final tx in txs) {
      final h = tx.transactedAt.hour;
      if (h >= 6 && h <= 22) hourlySales[h - 6] += tx.totalAmount;
    }
    final maxHourly = hourlySales.fold(0.0, (a, b) => a > b ? a : b);

    return Scaffold(
      backgroundColor: kBackground,
      appBar: AppBar(
        backgroundColor: kPrimary,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text("Today's Sales", style: TextStyle(fontWeight: FontWeight.bold)),
          Text(now, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.normal)),
        ]),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: () => context.read<AppProvider>().loadAllTransactions(filter: 'today'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => context.read<AppProvider>().loadAllTransactions(filter: 'today'),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

            // ── KPI cards ────────────────────────────────────────────────
            Row(children: [
              Expanded(child: _KpiCard(icon: Icons.attach_money, label: 'Total Sales',
                  value: fmt.format(totalSales), color: kPrimary)),
              const SizedBox(width: 12),
              Expanded(child: _KpiCard(icon: Icons.receipt_long, label: 'Transactions',
                  value: '${txs.length}', color: Colors.teal)),
            ]),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: _KpiCard(icon: Icons.trending_up, label: 'Avg. Order',
                  value: txs.isEmpty ? fmt.format(0) : fmt.format(totalSales / txs.length),
                  color: Colors.indigo)),
              const SizedBox(width: 12),
              Expanded(child: _KpiCard(icon: Icons.payments_rounded, label: 'VAT Collected',
                  value: fmt.format(txs.fold(0.0, (s, t) => s + t.vatAmount)),
                  color: Colors.purple)),
            ]),
            const SizedBox(height: 20),

            // ── Hourly sales bar chart ───────────────────────────────────
            if (txs.isNotEmpty) ...[
              const _SectionTitle('Sales by Hour'),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                decoration: BoxDecoration(
                    color: Colors.white, borderRadius: BorderRadius.circular(16)),
                child: Column(children: [
                  SizedBox(
                    height: 120,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: List.generate(17, (i) {
                        final hour = i + 6;
                        final val = hourlySales[i];
                        final pct = maxHourly > 0 ? val / maxHourly : 0.0;
                        final isNow = DateTime.now().hour == hour;
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                if (val > 0)
                                  Container(
                                    height: (100 * pct).clamp(4.0, 100.0),
                                    decoration: BoxDecoration(
                                      color: isNow ? kPrimary : kAccent.withAlpha(180),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                  )
                                else
                                  Container(height: 4,
                                      decoration: BoxDecoration(
                                          color: const Color(0xFFEAF1F8),
                                          borderRadius: BorderRadius.circular(4))),
                              ],
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                  const SizedBox(height: 4),
                  // Hour labels (every 3h)
                  Row(children: List.generate(17, (i) {
                    final hour = i + 6;
                    final show = hour % 3 == 0;
                    return Expanded(
                      child: Text(
                        show ? (hour < 12 ? '${hour}a' : hour == 12 ? '12p' : '${hour - 12}p') : '',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 8, color: Colors.grey),
                      ),
                    );
                  })),
                ]),
              ),
              const SizedBox(height: 20),
            ],

            // ── Payment split ────────────────────────────────────────────
            if (paySplit.isNotEmpty) ...[
              const _SectionTitle('Payment Methods'),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                    color: Colors.white, borderRadius: BorderRadius.circular(16)),
                child: Column(
                  children: paySplit.entries.map((e) {
                    final pct = totalSales > 0 ? e.value / totalSales : 0.0;
                    final color = e.key == 'Cash' ? Colors.green
                        : e.key == 'Card' ? kPrimary : Colors.purple;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Column(children: [
                        Row(children: [
                          Container(
                            width: 10, height: 10,
                            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Text(e.key,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                          Text(fmt.format(e.value),
                              style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.bold)),
                          const SizedBox(width: 6),
                          Text('${(pct * 100).toStringAsFixed(0)}%',
                              style: const TextStyle(fontSize: 11, color: Colors.grey)),
                        ]),
                        const SizedBox(height: 5),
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
              ),
              const SizedBox(height: 20),
            ],

            // ── Best sellers ─────────────────────────────────────────────
            if (topSellers.isNotEmpty) ...[
              const _SectionTitle('🔥 Best Sellers Today'),
              const SizedBox(height: 8),
              ...topSellers.take(5).toList().asMap().entries.map((e) {
                final maxSold = topSellers.first.value.toDouble();
                final barW = maxSold > 0 ? e.value.value / maxSold : 0.0;
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                      color: Colors.white, borderRadius: BorderRadius.circular(12)),
                  child: Column(children: [
                    Row(children: [
                      Container(
                        width: 24, height: 24,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(color: kPrimary, borderRadius: BorderRadius.circular(12)),
                        child: Text('${e.key + 1}',
                            style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(child: Text(e.value.key, style: const TextStyle(fontSize: 13))),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(color: kSurface, borderRadius: BorderRadius.circular(12)),
                        child: Text('${e.value.value} pcs',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: kPrimary)),
                      ),
                    ]),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(3),
                      child: LinearProgressIndicator(
                        value: barW, minHeight: 4,
                        backgroundColor: const Color(0xFFEAF1F8),
                        valueColor: const AlwaysStoppedAnimation(kPrimary),
                      ),
                    ),
                  ]),
                );
              }),
              const SizedBox(height: 16),
            ],

            // ── Transactions list ────────────────────────────────────────
            const _SectionTitle('Transactions'),
            const SizedBox(height: 8),
            if (txs.isEmpty)
              const Center(child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('No transactions yet today.', style: TextStyle(color: Colors.grey)),
              ))
            else
              ...txs.map((tx) => _TxCard(tx: tx, fmt: fmt)),
          ]),
        ),
      ),
    );
  }
}

// ─── KPI Card ─────────────────────────────────────────────────────────────────
class _KpiCard extends StatelessWidget {
  final IconData icon;
  final String label, value;
  final Color color;
  const _KpiCard({required this.icon, required this.label, required this.value, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [BoxShadow(color: color.withAlpha(31), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 8),
          Text(value, style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: color)),
          Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
        ]),
      );
}

// ─── Transaction Card ─────────────────────────────────────────────────────────
class _TxCard extends StatelessWidget {
  final BakeryTransaction tx;
  final NumberFormat fmt;
  const _TxCard({required this.tx, required this.fmt});

  static const _methodColors = {
    'Cash': Color(0xFF66BB6A), 'Card': Color(0xFF355872), 'GCash': Color(0xFF7E57C2),
  };

  @override
  Widget build(BuildContext context) {
    final color = _methodColors[tx.paymentMethod] ?? kPrimary;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [BoxShadow(color: Color(0x0F000000), blurRadius: 6, offset: Offset(0, 2))],
      ),
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        childrenPadding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        collapsedShape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        leading: Container(
          width: 40, height: 40,
          decoration: BoxDecoration(color: color.withAlpha(25), borderRadius: BorderRadius.circular(10)),
          child: Icon(Icons.receipt_rounded, color: color, size: 20),
        ),
        title: Text(fmt.format(tx.totalAmount),
            style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 15)),
        subtitle: Text(
          '${tx.items.length} item(s) · ${tx.paymentMethod} · ${DateFormat('h:mm a').format(tx.transactedAt)}',
          style: const TextStyle(fontSize: 11, color: Colors.grey),
        ),
        children: [
          Container(
            margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: kSurface, borderRadius: BorderRadius.circular(10)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              // Items
              ...tx.items.map((item) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 3),
                child: Row(children: [
                  const Icon(Icons.circle, size: 5, color: kAccent),
                  const SizedBox(width: 8),
                  Expanded(child: Text('${item.productName} ×${item.quantity}',
                      style: const TextStyle(fontSize: 12, color: kTextDark))),
                  Text(fmt.format(item.subtotal),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kTextDark)),
                ]),
              )),
              const Divider(height: 16, color: Color(0xFFD6E3ED)),
              if (tx.discountAmount > 0) ...[
                _Row('Subtotal:', fmt.format(tx.subtotalAmount)),
                _Row('Discount:', '- ${fmt.format(tx.discountAmount)}', color: Colors.green),
              ],
              _Row('VAT 12%:', fmt.format(tx.vatAmount)),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                    color: color.withAlpha(20), borderRadius: BorderRadius.circular(8)),
                child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  Text('TOTAL', style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 14)),
                  Text(fmt.format(tx.totalAmount),
                      style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 14)),
                ]),
              ),
              if (tx.paymentMethod == 'Cash') ...[
                const SizedBox(height: 6),
                _Row('Cash Received:', fmt.format(tx.amountPaid)),
                _Row('Change:', fmt.format(tx.changeAmount), color: Colors.green),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.receipt_long, color: kPrimary, size: 16),
                  label: const Text('View Receipt', style: TextStyle(color: kPrimary, fontWeight: FontWeight.w600)),
                  onPressed: () => showReceiptDialog(context, tx),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: kPrimary),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                ),
              ),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _Row(String label, String val, {Color? color}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(label, style: const TextStyle(fontSize: 12, color: kTextMid)),
          Text(val, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color ?? kTextDark)),
        ]),
      );
}

class _SectionTitle extends StatelessWidget {
  final String text;
  const _SectionTitle(this.text);
  @override
  Widget build(BuildContext context) => Text(text,
      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: kTextDark));
}
