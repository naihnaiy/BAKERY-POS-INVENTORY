import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../models.dart';
import '../../providers/app_provider.dart';
import '../../main.dart';

class OwnerProductionScreen extends StatefulWidget {
  const OwnerProductionScreen({super.key});
  @override
  State<OwnerProductionScreen> createState() => _OwnerProductionScreenState();
}

class _OwnerProductionScreenState extends State<OwnerProductionScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      final app = context.read<AppProvider>();
      await app.loadProductionBatches();
      await app.loadProducts();
      await app.autoExpireOldBatches();
      // Auto-open Record Batch dialog if navigated from Products screen
      if (app.pendingProductId != null && mounted) {
        final productId = app.pendingProductId!;
        app.pendingProductId = null; 
        final product = app.products.where((p) => p.id == productId).firstOrNull;
        _showRecordDialog(context, preselectedProduct: product);
      }
    });
  }

  List<ProductionBatch> _sortedPreviousBatches(
    List<ProductionBatch> all, List<ProductionBatch> todayBatches) {
  final previous = all.where((b) => !todayBatches.contains(b)).take(20).toList();

  int sortScore(ProductionBatch b) {
    if (b.expiryDate == null) return 1; 
    final diff = DateUtils.dateOnly(b.expiryDate!)
        .difference(DateUtils.dateOnly(DateTime.now())).inDays;
    if (diff >= 2)  return 0; 
    if (diff >= 0)  return 1; 
    return 2;                 
  }

  previous.sort((a, b) => sortScore(a).compareTo(sortScore(b)));
  return previous;
}
  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final fmt = NumberFormat.currency(symbol: '₱', decimalDigits: 2);
    final dFmt = DateFormat('MMM d, yyyy  h:mm a');
    final now = DateTime.now();

    final todayBatches = app.productionBatches.where((b) =>
        b.producedAt.year == now.year &&
        b.producedAt.month == now.month &&
        b.producedAt.day == now.day).toList();
    final totalProduced = todayBatches.fold(0, (s, b) => s + b.netProduced);
    final totalCost     = todayBatches.fold(0.0, (s, b) => s + b.productionCost);
    final today = DateTime(now.year, now.month, now.day);

    final totalWaste = app.productionBatches.where((b) {
      final producedToday = b.producedAt.year == now.year &&
                            b.producedAt.month == now.month &&
                            b.producedAt.day == now.day;
      final expiresToday = b.expiryDate != null &&
          DateTime(b.expiryDate!.year, b.expiryDate!.month, b.expiryDate!.day)
              == today;
      return producedToday || expiresToday;
    }).fold(0, (s, b) => s + b.quantityWaste);
    // Batches expiring within 2 days
    final expiringSoon = app.productionBatches.where((b) {
      if (b.expiryDate == null) return false;
      final diff = b.expiryDate!.difference(DateTime.now()).inDays;
      return diff >= 0 && diff <= 2;
    }).toList();

    return Scaffold(
      backgroundColor: kBackground,
      appBar: AppBar(
        backgroundColor: kPrimary,
        title: const Text('Production Recording',
            style: TextStyle(fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              app.loadProductionBatches();
              app.loadProducts();
            },
          ),
        ],
      ),
      floatingActionButton: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // End-of-day waste recording
          FloatingActionButton.extended(
            heroTag: 'waste',
            onPressed: () => _showWasteDialog(context),
            backgroundColor: kWarning,
            icon: const Icon(Icons.delete_outline, color: Colors.white),
            label: const Text('Record Waste', style: TextStyle(color: Colors.white)),
          ),
          const SizedBox(height: 10),
          FloatingActionButton.extended(
            heroTag: 'batch',
            onPressed: () => _showRecordDialog(context),
            backgroundColor: kPrimary,
            icon: const Icon(Icons.add, color: Colors.white),
            label: const Text('Record Batch', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

          // ── KPI row ───────────────────────────────────────────────────
          Row(children: [
            Expanded(child: _KpiCard(
              label: 'Net Produced', value: '$totalProduced pcs',
              icon: Icons.local_fire_department, color: Colors.deepOrange)),
            const SizedBox(width: 12),
            Expanded(child: _KpiCard(
              label: 'Waste Today', value: '$totalWaste pcs',
              icon: Icons.delete_outline, color: kWarning)),
            const SizedBox(width: 12),
            Expanded(child: _KpiCard(
              label: 'Prod. Cost', value: fmt.format(totalCost),
              icon: Icons.attach_money, color: kPrimary)),
          ]),
          const SizedBox(height: 16),

          // ── Expiry alert banner ───────────────────────────────────────
          if (expiringSoon.isNotEmpty) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF3E0),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: kWarning.withOpacity(0.5)),
              ),
              child: Row(children: [
                const Icon(Icons.warning_amber_rounded, color: kWarning, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(
                  '${expiringSoon.length} batch${expiringSoon.length > 1 ? 'es' : ''} expiring within 2 days — sell or discard soon.',
                  style: const TextStyle(color: kWarning, fontWeight: FontWeight.w600, fontSize: 12),
                )),
              ]),
            ),
            const SizedBox(height: 16),
          ],

          // ── Today's batches ───────────────────────────────────────────
          const Text("Today's Batches",
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: kPrimary)),
          const SizedBox(height: 8),

          if (todayBatches.isEmpty)
            const Center(child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No production recorded today.',
                  style: TextStyle(color: Colors.grey)),
            ))
          else
            ...todayBatches.map((b) => _BatchCard(batch: b, fmt: fmt, dFmt: dFmt)),

         // ── Previous batches ──────────────────────────────────────────────────────────
          const SizedBox(height: 16),
          if (app.productionBatches.length > todayBatches.length) ...[
            const Text('Previous Batches',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14, color: kPrimary)),
            const SizedBox(height: 8),
            ..._sortedPreviousBatches(app.productionBatches, todayBatches)
                .map((b) => _PreviousBatchTile(batch: b, fmt: fmt, dFmt: dFmt)),
          ],

          const SizedBox(height: 100), // FAB clearance
        ]),
      ),
    );
  }

  // ── Record Batch Dialog ────────────────────────────────────────────────────
void _showRecordDialog(BuildContext context, {Product? preselectedProduct}) {
    final app = context.read<AppProvider>();
    Product? selectedProduct = preselectedProduct;
    final producedCtrl = TextEditingController();
    final costCtrl     = TextEditingController();
    DateTime? expiryDate;
    bool processing = false;
    String batchType = 'fresh';
  
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Record Production Batch',
              style: TextStyle(color: kPrimary, fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [

                // Product picker
                DropdownButtonFormField<Product>(
                  value: selectedProduct,
                  decoration: const InputDecoration(
                      labelText: 'Select Product', isDense: true),
                  items: app.products.map((p) => DropdownMenuItem(
                    value: p,
                    child: Row(children: [
                      Text(p.displayIcon,
                          style: const TextStyle(fontSize: 18)),
                      const SizedBox(width: 8),
                      Text(p.name),
                    ]),
                  )).toList(),
                  onChanged: (v) => setS(() {
                    selectedProduct = v;
                    if (v != null) {
                      costCtrl.text = (v.cost *
                          (int.tryParse(producedCtrl.text) ?? 0))
                          .toStringAsFixed(2);
                    }
                  }),
                ),
                const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: GestureDetector(
                    onTap: () => setS(() => batchType = 'fresh'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: batchType == 'fresh' ? kPrimary : kSurface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: kPrimary),
                      ),
                      alignment: Alignment.center,
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(Icons.local_fire_department,
                            size: 16,
                            color: batchType == 'fresh' ? Colors.white : kPrimary),
                        const SizedBox(width: 6),
                        Text('Fresh Batch',
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: batchType == 'fresh' ? Colors.white : kPrimary)),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: GestureDetector(
                    onTap: () => setS(() => batchType = 'leftover'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(
                        color: batchType == 'leftover' ? kWarning : kSurface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: kWarning),
                      ),
                      alignment: Alignment.center,
                      child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Icon(Icons.history,
                            size: 16,
                            color: batchType == 'leftover' ? Colors.white : kWarning),
                        const SizedBox(width: 6),
                        Text('Leftover',
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: batchType == 'leftover' ? Colors.white : kWarning)),
                      ]),
                    ),
                  ),
                ),
              ]),
                const SizedBox(height: 12),  
                TextField(
                  controller: producedCtrl,
                  keyboardType: TextInputType.number,
                  onChanged: (v) {
                    if (selectedProduct != null) {
                      setS(() {
                        costCtrl.text =
                            (selectedProduct!.cost * (int.tryParse(v) ?? 0))
                                .toStringAsFixed(2);
                      });
                    }
                  },
                  decoration: const InputDecoration(
                      labelText: 'Quantity Produced', isDense: true),
                ),
                const SizedBox(height: 12),

                TextField(
                  controller: costCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                      labelText: 'Total Production Cost (₱)', isDense: true),
                ),
                const SizedBox(height: 14),

                // Expiry date picker
                GestureDetector(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate:
                          DateTime.now().add(const Duration(days: 1)),
                      firstDate: DateTime.now(),
                      lastDate:
                          DateTime.now().add(const Duration(days: 365)),
                      helpText: 'Select batch expiry date',
                      builder: (context, child) => Theme(
                        data: Theme.of(context).copyWith(
                          colorScheme: const ColorScheme.light(
                              primary: kPrimary),
                        ),
                        child: child!,
                      ),
                    );
                    if (picked != null) setS(() => expiryDate = picked);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 14),
                    decoration: BoxDecoration(
                      border: Border.all(
                          color: expiryDate == null
                              ? Colors.grey.shade400
                              : kPrimary),
                      borderRadius: BorderRadius.circular(8),
                      color: expiryDate == null
                          ? Colors.transparent
                          : kSurface,
                    ),
                    child: Row(children: [
                      Icon(Icons.calendar_today_outlined,
                          size: 18,
                          color: expiryDate == null ? Colors.grey : kPrimary),
                      const SizedBox(width: 10),
                      Text(
                        expiryDate == null
                            ? 'Set expiry date (optional)'
                            : 'Expires: ${DateFormat('MMM d, yyyy').format(expiryDate!)}',
                        style: TextStyle(
                          fontSize: 14,
                          color: expiryDate == null
                              ? Colors.grey.shade600
                              : kPrimary,
                          fontWeight: expiryDate == null
                              ? FontWeight.normal
                              : FontWeight.w600,
                        ),
                      ),
                      const Spacer(),
                      if (expiryDate != null)
                        GestureDetector(
                          onTap: () => setS(() => expiryDate = null),
                          child: const Icon(Icons.close,
                              size: 16, color: Colors.grey),
                        ),
                    ]),
                  ),
                ),

                if (expiryDate != null) ...[
                  const SizedBox(height: 6),
                  _ExpiryBadge(date: expiryDate!),
                ],

                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                      color: kSurface,
                      borderRadius: BorderRadius.circular(8)),
                  child: const Text(
                    'Net quantity will be added to stock.\n'
                    'Record waste at end of day once you count leftovers.',
                    style: TextStyle(fontSize: 11, color: kPrimary),
                  ),
                ),
              ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            ElevatedButton(
              onPressed: (selectedProduct != null && !processing)
                  ? () async {
                      setS(() => processing = true);
                      await app.recordProduction(
                        productId: selectedProduct!.id,
                        productName: selectedProduct!.name,
                        qtyProduced: int.tryParse(producedCtrl.text) ?? 0,
                        qtyWaste: 0, // waste recorded separately
                        productionCost: double.tryParse(costCtrl.text) ?? 0,
                        expiryDate: expiryDate,
                        batchType: batchType, 
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                    }
                  : null,
              child: processing
                  ? const SizedBox(
                      width: 18, height: 18,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2))
                  : const Text('Record Batch'),
            ),
          ],
        ),
      ),
    );
  }

  // ── End-of-day Waste Dialog ───────────────────────────────────────────────
  void _showWasteDialog(BuildContext context) {
    final app = context.read<AppProvider>();
    final todayBatches = app.productionBatches.where((b) {
      final today = DateTime.now();
      return b.producedAt.year == today.year &&
             b.producedAt.month == today.month &&
             b.producedAt.day == today.day;
    }).toList();

    // Map: batchId → waste controller
    final wasteControllers = {
      for (final b in todayBatches)
        b.id: TextEditingController(text: b.quantityWaste.toString()),
    };
    bool processing = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => AlertDialog(
          title: const Text('Record End-of-Day Waste',
              style: TextStyle(color: kWarning, fontWeight: FontWeight.bold)),
          content: SizedBox(
            width: 360,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                      color: const Color(0xFFFFF3E0),
                      borderRadius: BorderRadius.circular(8)),
                  child: const Text(
                    '📦 Count unsold items from each batch.\n'
                    '   Waste = Produced − Sold − Leftover',
                    style: TextStyle(fontSize: 11, color: kWarning),
                  ),
                ),
                const SizedBox(height: 12),
                if (todayBatches.isEmpty)
                  const Text('No batches recorded today.',
                      style: TextStyle(color: Colors.grey))
                else
                  ...todayBatches.map((b) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Row(children: [
                      Text(b.productName.length > 16
                          ? '${b.productName.substring(0, 14)}…'
                          : b.productName,
                          style: const TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w600)),
                      const Spacer(),
                      Text('${b.quantityProduced} produced  →',
                          style: const TextStyle(
                              fontSize: 11, color: Colors.grey)),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 72,
                        child: TextField(
                          controller: wasteControllers[b.id],
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Waste',
                            isDense: true,
                            prefixIcon: Icon(Icons.delete_outline,
                                size: 14, color: kWarning),
                          ),
                        ),
                      ),
                    ]),
                  )),
              ]),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: kWarning),
              onPressed: processing
                  ? null
                  : () async {
                      setS(() => processing = true);
                      for (final b in todayBatches) {
                        final waste = int.tryParse(
                                wasteControllers[b.id]?.text ?? '0') ??
                            0;
                        await app.updateBatchWaste(
                            batchId: b.id, waste: waste);
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
              child: processing
                  ? const SizedBox(
                      width: 18, height: 18,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2))
                  : const Text('Save Waste',
                      style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Batch Card ────────────────────────────────────────────────────────────────
class _BatchCard extends StatelessWidget {
  final dynamic batch;
  final NumberFormat fmt;
  final DateFormat dFmt;
  const _BatchCard(
      {required this.batch, required this.fmt, required this.dFmt});

  @override
  Widget build(BuildContext context) {
    final b = batch;
    final bool hasExpiry = b.expiryDate != null;
    final int daysLeft = hasExpiry
        ? b.expiryDate!.difference(DateTime.now()).inDays
        : 999;
    final bool expiringSoon = hasExpiry && daysLeft <= 2;

        return Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: expiringSoon ? kWarning.withOpacity(0.6) : Colors.transparent,
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                  color: expiringSoon
                      ? kWarning.withAlpha(50)
                      : Colors.black.withAlpha(18),
                  blurRadius: 16,
                  spreadRadius: 1,
                  offset: const Offset(0, 6)),
              BoxShadow(
                  color: Colors.black.withAlpha(10),
                  blurRadius: 4,
                  offset: const Offset(0, 2)),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.bakery_dining, color: kPrimary, size: 20),
            const SizedBox(width: 8),
            Expanded(
                child: Text(b.productName,
                    style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: kPrimary))),
          ]),
          const SizedBox(height: 6),
          // Tags wrap onto extra lines on narrow screens instead of overflowing.
          Wrap(spacing: 0, runSpacing: 6, children: [
            if (b.batchNumber != null) ...[
                Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: kSurface,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: kPrimary.withOpacity(0.3)),
                  ),
                  child: Text(b.batchNumber!,
                      style: const TextStyle(
                          fontSize: 10, fontWeight: FontWeight.w700, color: kPrimary)),
                ),
              ],
             Builder(builder: (_) {
                final age = b.ageStatus;
                final ageColor = age == 'fresh' ? kSuccess
                    : age == 'day-old' ? kWarning
                    : kError;
                final ageIcon = age == 'fresh' ? Icons.local_fire_department
                    : age == 'day-old' ? Icons.schedule
                    : Icons.history;
                final ageLabel = age == 'fresh' ? 'Fresh Today'
                    : age == 'day-old' ? 'Day Old'
                    : 'Leftover';
                return Container(
                  margin: const EdgeInsets.only(right: 6),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: ageColor.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: ageColor.withOpacity(0.4)),
                  ),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(ageIcon, size: 11, color: ageColor),
                    const SizedBox(width: 4),
                    Text(ageLabel, style: TextStyle(
                        fontSize: 10, fontWeight: FontWeight.bold, color: ageColor)),
                  ]),
                );
              }), 
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                  color: kSurface,
                  borderRadius: BorderRadius.circular(12)),
              child: Text('Net: +${b.netProduced} pcs',
                  style: const TextStyle(
                      color: kPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 12)),
            ),
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 12, runSpacing: 6, children: [
            _BatchStat('Produced', '${b.quantityProduced}', Colors.green),
            _BatchStat('Waste', '${b.quantityWaste}', kError),
            _BatchStat('Cost', fmt.format(b.productionCost), kPrimary),
          ]),
          const SizedBox(height: 8),

          if (hasExpiry) ...[
            _ExpiryBadge(date: b.expiryDate!),
            if (daysLeft < 0 && b.quantityWaste >= b.quantityProduced)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Row(children: [
                  const Icon(Icons.auto_delete, size: 13, color: kError),
                  const SizedBox(width: 4),
                  const Text('Auto-expired — marked as waste',
                      style: TextStyle(fontSize: 11, color: kError, fontWeight: FontWeight.w600)),
                ]),
              ),
          ],

          const SizedBox(height: 6),
          Text('${b.recordedBy} · ${dFmt.format(b.producedAt)}',
              style: const TextStyle(fontSize: 11, color: Colors.grey)),
        ]),
      ),
    );
  }
}

// ── Previous Batch Tile ───────────────────────────────────────────────────────
class _PreviousBatchTile extends StatelessWidget {
  final dynamic batch;
  final NumberFormat fmt;
  final DateFormat dFmt;
  const _PreviousBatchTile(
      {required this.batch, required this.fmt, required this.dFmt});
 
  @override
  Widget build(BuildContext context) {
    final b = batch;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: const Icon(Icons.history, color: kPrimary),
      title: Text(b.productName),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Batch number
          if (b.batchNumber != null)
            Text(b.batchNumber!,
                style: const TextStyle(
                    fontSize: 10,
                    color: Colors.grey,
                    fontWeight: FontWeight.w600)),
          Text('${dFmt.format(b.producedAt)} · by ${b.recordedBy}'),
          const SizedBox(height: 3),
          Builder(builder: (_) {
            final age      = b.ageStatus;
            final ageColor = age == 'fresh' ? kSuccess
                : age == 'day-old' ? kWarning : kError;
            final ageLabel = age == 'fresh' ? 'Fresh Today'
                : age == 'day-old' ? 'Day Old' : 'Leftover';
            return Text(ageLabel,
                style: TextStyle(
                    fontSize: 10,
                    color: ageColor,
                    fontWeight: FontWeight.bold));
          }),
          if (b.expiryDate != null)
            _ExpiryBadge(date: b.expiryDate!, compact: true),
        ],
      ),
      isThreeLine: true,
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text('+${b.netProduced} pcs',
              style: const TextStyle(
                  color: kSuccess, fontWeight: FontWeight.bold)),
          Text('${b.quantityWaste} waste',
              style: const TextStyle(color: kError, fontSize: 11)),
        ],
      ),
    );
  }
}

// ── Expiry Badge ──────────────────────────────────────────────────────────────
class _ExpiryBadge extends StatelessWidget {
  final DateTime date;
  final bool compact;
  const _ExpiryBadge({required this.date, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final today = DateUtils.dateOnly(DateTime.now());
    final expiry = DateUtils.dateOnly(date);
    final days = expiry.difference(today).inDays;
    final expired = days < 0;
    final soon    = !expired && days <= 2;

    final Color bg = expired
        ? const Color(0xFFFFEBEE)
        : soon
            ? const Color(0xFFFFF3E0)
            : const Color(0xFFE8F5E9);
    final Color fg = expired ? kError : soon ? kWarning : kSuccess;
    final IconData icon = expired
        ? Icons.error_outline
        : soon
            ? Icons.warning_amber_outlined
            : Icons.check_circle_outline;
    final String label = expired
        ? 'Expired ${days.abs()}d ago'
        : days == 0
            ? 'Expires today!'
            : 'Expires in ${days}d · ${DateFormat('MMM d').format(date)}';

    return Container(
      padding: EdgeInsets.symmetric(
          horizontal: compact ? 6 : 8, vertical: compact ? 2 : 4),
      decoration: BoxDecoration(
          color: bg, borderRadius: BorderRadius.circular(6)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: compact ? 11 : 13, color: fg),
        const SizedBox(width: 4),
        Text(label,
            style: TextStyle(
                fontSize: compact ? 10 : 11,
                color: fg,
                fontWeight: FontWeight.w600)),
      ]),
    );
  }
}

// ── KPI Card ──────────────────────────────────────────────────────────────────
class _KpiCard extends StatelessWidget {
  final String label, value;
  final IconData icon;
  final Color color;
  const _KpiCard(
      {required this.label,
      required this.value,
      required this.icon,
      required this.color});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(color: color.withAlpha(60), blurRadius: 16, spreadRadius: 1, offset: const Offset(0, 6)),
            BoxShadow(color: Colors.black.withAlpha(15), blurRadius: 6, offset: const Offset(0, 2)),
          ],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color, size: 22),
          const SizedBox(height: 6),
          // Shrink long values (e.g. ₱12,345.00) instead of wrapping on phones.
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value,
                maxLines: 1,
                style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: color)),
          ),
          Text(label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10, color: Colors.grey)),
        ]),
      );
}

// ── Batch Stat ────────────────────────────────────────────────────────────────
class _BatchStat extends StatelessWidget {
  final String label, value;
  final Color color;
  const _BatchStat(this.label, this.value, this.color);

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label,
            style: const TextStyle(fontSize: 10, color: Colors.grey)),
        Text(value,
            style: TextStyle(
                fontWeight: FontWeight.bold, color: color, fontSize: 13)),
      ]);
}