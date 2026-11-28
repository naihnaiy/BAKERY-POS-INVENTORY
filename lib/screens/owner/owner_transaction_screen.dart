// lib/screens/owner/owner_transactions_screen.dart
// Owner Transactions — graphs, receipt viewing, period filters

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../models.dart';
import '../../providers/app_provider.dart';
import '../../utils/receipt_helper.dart';

const kPrimary      = Color(0xFF355872);
const kPrimaryDark  = Color(0xFF2A4659);
const kPrimaryLight = Color(0xFFA9C1D3);
const kSurface      = Color(0xFFEAF1F8);
const kBackground   = Color(0xFFFFFFFF);
const kAccent       = Color(0xFF4A90B8);
const kCardBg       = Color(0xFFFAFBFF);
const kTextDark     = Color(0xFF334155);
const kTextMid      = Color(0xFF64748B);
const kSuccess      = Color(0xFF66BB6A);
const kWarning      = Color(0xFFFFB74D);
const kError        = Color(0xFFEF5350);

class OwnerTransactionsScreen extends StatefulWidget {
  const OwnerTransactionsScreen({super.key});
  @override
  State<OwnerTransactionsScreen> createState() => _OwnerTransactionsScreenState();
}

class _OwnerTransactionsScreenState extends State<OwnerTransactionsScreen> {
  String _filter = 'today';
  String _searchQuery = '';
  final _searchController = TextEditingController();
  static const _filters = [
    ('today', 'Today'),
    ('week', 'This Week'),
    ('month', 'This Month'),
    ('year', 'This Year'),
    ('all', 'All Time'),
  ];

  @override
  void initState() {
    super.initState();
    Future.microtask(
        () => context.read<AppProvider>().loadAllTransactions(filter: _filter));
  }
  @override
  void dispose() {
    _searchController.dispose(); 
    super.dispose();
  }
  void _setFilter(String f) {
    setState(() => _filter = f);
    context.read<AppProvider>().loadAllTransactions(filter: f);
  }
  List<BakeryTransaction> _getFiltered(List<BakeryTransaction> txs) {
    if (_searchQuery.isEmpty) return txs;
    final q = _searchQuery.toLowerCase();
    return txs.where((tx) {
    final t = tx.transactedAt;
    final txNum = 'tx-${t.year}${t.month.toString().padLeft(2,'0')}${t.day.toString().padLeft(2,'0')}-${t.hour.toString().padLeft(2,'0')}${t.minute.toString().padLeft(2,'0')}';

    return txNum.contains(q) ||
      tx.cashierName.toLowerCase().contains(q) ||
      tx.paymentMethod.toLowerCase().contains(q) ||
      tx.totalAmount.toString().contains(q) ||
      tx.items.any((i) => i.productName.toLowerCase().contains(q));
  }).toList();
  }
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final fmt = NumberFormat.currency(symbol: '₱', decimalDigits: 2);
    final txs = _getFiltered(app.allTransactions);
    final revenue = txs.fold(0.0, (s, t) => s + t.totalAmount);
    final avg = txs.isEmpty ? 0.0 : revenue / txs.length;
    final vatTotal = txs.fold(0.0, (s, t) => s + t.vatAmount);

    // Payment split
    final Map<String, double> paySplit = {};
    for (final tx in txs) {
      paySplit[tx.paymentMethod] = (paySplit[tx.paymentMethod] ?? 0) + tx.totalAmount;
    }

    // Hourly chart (for today) or daily chart (for week/month)
    final showHourly = _filter == 'today';
    final chartData = showHourly ? _buildHourlyData(txs) : _buildDailyData(txs, _filter);
    final chartMax = chartData.fold(0.0, (a, b) => a > b.value ? a : b.value);

    return Scaffold(
      backgroundColor: kSurface,
      appBar: AppBar(
        backgroundColor: kPrimaryDark,
        elevation: 0,
        title: const Text('Transactions',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 20)),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: Colors.white),
            onPressed: () => app.loadAllTransactions(filter: _filter),
          ),
        ],
      ),
      body: Column(children: [
        // ── Gradient header ─────────────────────────────────────────────
        Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft, end: Alignment.bottomRight,
              colors: [kPrimaryDark, kPrimary],
            ),
          ),
          child: Column(children: [
            // KPIs
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
              child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                _SumItem(icon: Icons.payments_rounded, label: 'Revenue', value: fmt.format(revenue)),
                _SumDivider(),
                _SumItem(icon: Icons.receipt_long_rounded, label: 'Orders', value: '${txs.length}'),
                _SumDivider(),
                _SumItem(icon: Icons.bar_chart_rounded, label: 'Avg. Order', value: fmt.format(avg)),
                _SumDivider(),
                _SumItem(icon: Icons.account_balance_rounded, label: 'VAT', value: fmt.format(vatTotal)),
              ]),
            ),

            // Filter chips
            Container(
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.only(
                    topLeft: Radius.circular(20), topRight: Radius.circular(20)),
              ),
              
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('FILTER BY PERIOD',
                    style: TextStyle(color: kTextMid, fontSize: 10, fontWeight: FontWeight.w700, letterSpacing: 1)),
                const SizedBox(height: 10),
                // Wrap (not a horizontal scroll) so every period is visible
                // on phones — mouse-drag scrolling doesn't work on Flutter web.
                Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _filters.map((f) {
                      final sel = _filter == f.$1;
                      return Padding(
                        padding: EdgeInsets.zero,
                        child: GestureDetector(
                          onTap: () => _setFilter(f.$1),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            decoration: BoxDecoration(
                              color: sel ? kPrimary : kSurface,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: sel ? kPrimary : kPrimaryLight, width: 1.5),
                              boxShadow: sel ? [BoxShadow(color: kPrimary.withAlpha(77), blurRadius: 8, offset: const Offset(0, 3))] : [],
                            ),
                            child: Text(f.$2,
                                style: TextStyle(
                                    color: sel ? Colors.white : kPrimaryDark,
                                    fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                                    fontSize: 13)),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                const SizedBox(height: 10),
              ]),
            ),
          ]),
        ),
     // ── Body ────────────────────────────────────────────────────────
        Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    // ── Sales chart ──────────────────────────────────────────
                    _ChartCard(
                      title: showHourly ? 'Sales by Hour' : 'Sales by Day',
                      data: chartData,
                      maxVal: chartMax,
                      fmt: fmt,
                      showHourly: showHourly,
                    ),
                    const SizedBox(height: 16),

                    // ── Payment split ────────────────────────────────────────
                    if (paySplit.isNotEmpty) ...[
                      _PaySplitCard(paySplit: paySplit, revenue: revenue, fmt: fmt),
                      const SizedBox(height: 16),
                    ],

                    // ── Search bar (always visible) ──────────────────────────
                    TextField(
                      controller: _searchController,  
                      onChanged: (v) => setState(() => _searchQuery = v),
                      decoration: InputDecoration(
                        hintText: 'Search by transaction number, cashier, and etc...',
                        hintStyle: const TextStyle(fontSize: 12, color: kTextMid),
                        prefixIcon: const Icon(Icons.search_rounded, color: kPrimary, size: 18),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded, size: 16, color: kTextMid),
                                 onPressed: () { _searchController.clear();  setState(() => _searchQuery = '');},
                              )
                            : null,
                        filled: true,
                        fillColor: kSurface,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: kPrimaryLight, width: 1),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: kPrimaryLight, width: 1),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: kPrimary, width: 1.5),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // ── Transactions (empty or list) ─────────────────────────
                    if (txs.isEmpty)
                      Center(
                        heightFactor: 3,
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.receipt_long_outlined, size: 64, color: kPrimaryLight),
                          const SizedBox(height: 12),
                          Text(
                            _searchQuery.isNotEmpty ? 'No results found.' : 'No transactions found.',
                            style: const TextStyle(color: kTextMid, fontSize: 15, fontWeight: FontWeight.w500),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            _searchQuery.isNotEmpty ? 'Try a different search.' : 'Try a different period.',
                            style: const TextStyle(color: kPrimaryLight, fontSize: 12),
                          ),
                        ]),
                      )
                    else ...[
                      Text('${txs.length} transaction${txs.length == 1 ? '' : 's'}',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: kTextDark)),
                      const SizedBox(height: 8),
                      ...txs.map((tx) => _TxCard(tx: tx, fmt: fmt)),
                    ],

                  ]),
                ),
              ),
      ]),
    );
  }

  List<_ChartPoint> _buildHourlyData(List<BakeryTransaction> txs) {
    final data = List.filled(17, 0.0);
    for (final tx in txs) {
      final h = tx.transactedAt.hour;
      if (h >= 6 && h <= 22) data[h - 6] += tx.totalAmount;
    }
    return List.generate(17, (i) {
      final h = i + 6;
      final label = h < 12 ? '${h}a' : h == 12 ? '12p' : '${h - 12}p';
      return _ChartPoint(label: label, value: data[i], isNow: DateTime.now().hour == h);
    });
  }

  List<_ChartPoint> _buildDailyData(List<BakeryTransaction> txs, String filter) {
    final Map<String, double> daily = {};
    final dFmt = filter == 'month' ? DateFormat('d') : DateFormat('E');
    for (final tx in txs) {
      final key = dFmt.format(tx.transactedAt);
      daily[key] = (daily[key] ?? 0) + tx.totalAmount;
    }
    return daily.entries.map((e) => _ChartPoint(label: e.key, value: e.value)).toList();
  }
}

class _ChartPoint {
  final String label;
  final double value;
  final bool isNow;
  const _ChartPoint({required this.label, required this.value, this.isNow = false});
}

// ─── Chart Card ───────────────────────────────────────────────────────────────
class _ChartCard extends StatelessWidget {
  final String title;
  final List<_ChartPoint> data;
  final double maxVal;
  final NumberFormat fmt;
  final bool showHourly;
  const _ChartCard({required this.title, required this.data, required this.maxVal, required this.fmt, required this.showHourly});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: kTextDark)),
        const SizedBox(height: 12),
        SizedBox(
          height: 130,
          child: data.isEmpty
              ? const Center(child: Text('No data', style: TextStyle(color: Colors.grey)))
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: data.map((p) {
                    final pct = maxVal > 0 ? p.value / maxVal : 0.0;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                          if (p.value > 0)
                            Tooltip(
                              message: fmt.format(p.value),
                              child: Container(
                                height: (110 * pct).clamp(4.0, 110.0),
                                decoration: BoxDecoration(
                                  color: p.isNow ? kPrimary : kAccent.withAlpha(180),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                            )
                          else
                            Container(height: 4,
                                decoration: BoxDecoration(
                                    color: const Color(0xFFEAF1F8),
                                    borderRadius: BorderRadius.circular(4))),
                        ]),
                      ),
                    );
                  }).toList(),
                ),
        ),
        const SizedBox(height: 4),
        // Labels (only show some to avoid overlap)
        Row(children: data.asMap().entries.map((e) {
          final show = showHourly ? (e.key % 3 == 0) : true;
          return Expanded(
            child: Text(
              show ? e.value.label : '',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 8,
                color: e.value.isNow ? kPrimary : Colors.grey,
                fontWeight: e.value.isNow ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          );
        }).toList()),
        if (maxVal > 0) ...[
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            Text('Peak: ${fmt.format(maxVal)}',
                style: const TextStyle(fontSize: 11, color: Colors.grey)),
            Container(
              width: 10, height: 10,
              decoration: BoxDecoration(color: kPrimary, borderRadius: BorderRadius.circular(2)),
            ),
            const Text('Current hour', style: TextStyle(fontSize: 10, color: Colors.grey)),
          ]),
        ],
      ]),
    );
  }
}

// ─── Payment Split Card ───────────────────────────────────────────────────────
class _PaySplitCard extends StatelessWidget {
  final Map<String, double> paySplit;
  final double revenue;
  final NumberFormat fmt;
  const _PaySplitCard({required this.paySplit, required this.revenue, required this.fmt});

  static const _colors = {'Cash': Color(0xFF66BB6A), 'Card': Color(0xFF355872), 'GCash': Color(0xFF7E57C2)};

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Payment Breakdown',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: kTextDark)),
          const SizedBox(height: 12),
          ...paySplit.entries.map((e) {
            final pct = revenue > 0 ? e.value / revenue : 0.0;
            final color = _colors[e.key] ?? kPrimary;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Column(children: [
                Row(children: [
                  Container(width: 12, height: 12, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
                  const SizedBox(width: 8),
                  Expanded(child: Text(e.key, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600))),
                  Text(fmt.format(e.value), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: color)),
                  const SizedBox(width: 8),
                  Text('${(pct * 100).toStringAsFixed(1)}%', style: const TextStyle(fontSize: 11, color: Colors.grey)),
                ]),
                const SizedBox(height: 5),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(value: pct, minHeight: 6,
                      backgroundColor: const Color(0xFFEAF1F8), valueColor: AlwaysStoppedAnimation(color)),
                ),
              ]),
            );
          }),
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
    final t = tx.transactedAt;
    final txNum = 'TX-${t.year}${t.month.toString().padLeft(2,'0')}${t.day.toString().padLeft(2,'0')}-${t.hour.toString().padLeft(2,'0')}${t.minute.toString().padLeft(2,'0')}';
    final dFmt = DateFormat('MMM d, yyyy  h:mm a');
    final color = _methodColors[tx.paymentMethod] ?? kPrimary;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: kCardBg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: kPrimaryLight.withAlpha(128), width: 1),
        boxShadow: [BoxShadow(color: kPrimary.withAlpha(18), blurRadius: 10, offset: const Offset(0, 4))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          childrenPadding: EdgeInsets.zero,
          collapsedBackgroundColor: Colors.transparent,
          backgroundColor: Colors.transparent,
          leading: Container(
            width: 42, height: 42,
            decoration: BoxDecoration(
                color: color.withAlpha(25), borderRadius: BorderRadius.circular(10),
                border: Border.all(color: kPrimaryLight, width: 1)),
            child: Icon(Icons.receipt_rounded, color: color, size: 20),
          ),
         title: Row(
              children: [
                Text(fmt.format(tx.totalAmount),
                    style: TextStyle(fontWeight: FontWeight.w800, color: color, fontSize: 16)),
                const SizedBox(width: 8),
                const Spacer(),
                Flexible(flex: 3, child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: kSurface,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: kPrimaryLight, width: 1),
                  ),
                  child: Text(
                    txNum,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: kTextMid,
                      letterSpacing: 0.5,
                    ),
                  ),
                )),
              ],
            ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                const Icon(Icons.person_outline_rounded, size: 11, color: kTextMid),
                const SizedBox(width: 3),
                Text(tx.cashierName,
                    style: const TextStyle(fontSize: 11, color: kTextDark, fontWeight: FontWeight.w600)),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(color: color.withAlpha(38), borderRadius: BorderRadius.circular(4)),
                  child: Text(tx.paymentMethod,
                      style: TextStyle(fontSize: 10, color: color, fontWeight: FontWeight.w700)),
                ),
              ]),
              const SizedBox(height: 2),
              Row(children: [
                const Icon(Icons.access_time_rounded, size: 11, color: kTextMid),
                const SizedBox(width: 3),
                Text(dFmt.format(tx.transactedAt),
                    style: const TextStyle(fontSize: 11, color: kTextMid)),
              ]),
            ]),
          ),
          children: [
            Container(
              margin: const EdgeInsets.fromLTRB(14, 0, 14, 14),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                  color: kSurface, borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: kPrimaryLight.withAlpha(153))),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                // Items
                _InfoRow('Transaction:', txNum, valueColor: kPrimary),
                const SizedBox(height: 4),
                const Row(children: [
                  Icon(Icons.shopping_bag_outlined, size: 13, color: kPrimary),
                  SizedBox(width: 5),
                  Text('ITEMS', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: kPrimary, letterSpacing: 0.8)),
                ]),
                const SizedBox(height: 8),
                ...tx.items.map((item) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(children: [
                    Container(width: 5, height: 5, margin: const EdgeInsets.only(right: 8),
                        decoration: const BoxDecoration(color: kAccent, shape: BoxShape.circle)),
                    Expanded(child: Text('${item.productName}  ×${item.quantity}',
                        style: const TextStyle(fontSize: 13, color: kTextDark, fontWeight: FontWeight.w500))),
                    Text(fmt.format(item.subtotal),
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: kTextDark)),
                  ]),
                )),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 10),
                  child: Divider(color: kPrimaryLight, height: 1),
                ),
                if (tx.discountAmount > 0) ...[
                  _InfoRow('Subtotal:', fmt.format(tx.subtotalAmount)),
                  _InfoRow('Discount${tx.discountCode != null ? " (${tx.discountCode})" : ""}:',
                      '- ${fmt.format(tx.discountAmount)}', valueColor: kSuccess),
                ],
                _InfoRow('VAT 12%:', fmt.format(tx.vatAmount)),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                      color: color.withAlpha(20), borderRadius: BorderRadius.circular(8)),
                  child: _InfoRow('TOTAL:', fmt.format(tx.totalAmount),
                      bold: true, valueColor: color, labelColor: color, fontSize: 14),
                ),
                const SizedBox(height: 6),
                if (tx.paymentMethod == 'Cash') ...[
                  _InfoRow('Cash Paid:', fmt.format(tx.amountPaid)),
                  _InfoRow('Change:', fmt.format(tx.changeAmount)),
                ],
                if (tx.cardLast4 != null)
                  _InfoRow('Card:', '••••  ••••  ••••  ${tx.cardLast4}', valueColor: kAccent),
                const SizedBox(height: 12),

                // ── Receipt button ───────────────────────────────────────
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.receipt_long_rounded, color: kPrimary, size: 16),
                    label: const Text('View / Print Receipt',
                        style: TextStyle(color: kPrimaryDark, fontSize: 13, fontWeight: FontWeight.w600)),
                    onPressed: () => showReceiptDialog(context, tx),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: kPrimary, width: 1.5),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _InfoRow(String label, String val, {bool bold = false, Color? valueColor, Color? labelColor, double fontSize = 12}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(label, style: TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.w500, fontSize: fontSize, color: labelColor ?? kTextMid)),
          Text(val, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600, fontSize: fontSize, color: valueColor ?? kTextDark)),
        ]),
      );
}

// ─── Helpers ─────────────────────────────────────────────────────────────────
class _SumDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) => Container(width: 1, height: 40, color: Colors.white.withAlpha(77));
}

class _SumItem extends StatelessWidget {
  final String label, value;
  final IconData icon;
  const _SumItem({required this.label, required this.value, required this.icon});

  @override
  // Expanded + FittedBox: the 4 stats share the row equally and long peso
  // values shrink to fit on phones instead of overflowing.
  Widget build(BuildContext context) => Expanded(child: Column(children: [
        Icon(icon, color: Colors.white70, size: 16),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(value, maxLines: 1,
              style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w800)),
        ),
        Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white70, fontSize: 10)),
      ]));
}
