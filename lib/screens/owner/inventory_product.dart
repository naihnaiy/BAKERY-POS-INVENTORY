import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:provider/provider.dart';
import 'inventory_helper.dart';
import '../../providers/app_provider.dart';

enum _DateFilter { today, thisWeek, thisMonth, threeMonths, custom }
extension _DateFilterExt on _DateFilter {
  String get label {
    switch (this) {
      case _DateFilter.today:       return 'Today';
      case _DateFilter.thisWeek:    return 'This Week';
      case _DateFilter.thisMonth:   return 'This Month';
      case _DateFilter.threeMonths: return '3 Months';
      case _DateFilter.custom:      return 'Custom';
    }
  }
}

class InventoryProductView extends StatefulWidget {
  const InventoryProductView({super.key});

  static final List<Map<String, Object>> tabItems = [
    {'icon': Icons.inventory_2_outlined,     'label': 'Stock'},
    {'icon': Icons.event_available_outlined, 'label': 'Shelf Life'},
    {'icon': Icons.layers_outlined,          'label': 'Batches'},
    {'icon': Icons.history_outlined,         'label': 'Log'},
  ];

  static final deductReasons = [
    {'value': 'damaged',    'label': 'Damaged'},
    {'value': 'expired',    'label': 'Expired'},
    {'value': 'correction', 'label': 'Correction'},
    {'value': 'other',      'label': 'Other'},
  ];

  static final addReasons = [
    {'value': 'restock',    'label': 'Restock'},
    {'value': 'correction', 'label': 'Correction'},
    {'value': 'other',      'label': 'Other'},
  ];

  @override
  State<InventoryProductView> createState() => InventoryProductViewState();
}

class InventoryProductViewState extends State<InventoryProductView>
    with AutomaticKeepAliveClientMixin, SingleTickerProviderStateMixin {
  @override
  bool get wantKeepAlive => true;

  late TabController tabCtrl;

  String _searchQuery    = '';
  String _statusFilter   = 'All status';
  String _categoryFilter = 'All categories';

  _DateFilter _logDateFilter = _DateFilter.thisMonth;
  DateTime? _logCustomStart;
  DateTime? _logCustomEnd;

  @override
  void initState() {
    super.initState();
    tabCtrl = TabController(length: 4, vsync: this);
    tabCtrl.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetchAll());
  }

  @override
  void dispose() {
    tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchAll() async {
    final p = context.read<AppProvider>();
    await p.loadProducts();
    await Future.wait([p.loadBatches(), p.loadAdjustmentLog()]);
  }

  Future<void> _fetchProducts() => context.read<AppProvider>().loadProducts();
  Future<void> _fetchBatches()  => context.read<AppProvider>().loadBatches();
  Future<void> _fetchLog()      => context.read<AppProvider>().loadAdjustmentLog();

  List<Map<String, dynamic>> _buildProductMaps(AppProvider p) {
    final today = DateUtils.dateOnly(DateTime.now());
    final Map<String, Map<String, int>> bSum = {};

    for (final b in p.batches) {
      final pid = b['product_id'] as String? ?? '';
      final qty = ((b['quantity'] ?? 0) as num).toInt();
      final exp = b['expiry_date'] != null
          ? DateTime.tryParse(b['expiry_date'].toString()) : null;
      bSum.putIfAbsent(pid, () => {'expired': 0, 'soon': 0, 'soonQty': 0});
      if (exp != null) {
        final diff = exp.difference(today).inDays;
        if (diff < 0) {
          bSum[pid]!['expired'] = bSum[pid]!['expired']! + 1;
        } else if (diff <= 1) {
          bSum[pid]!['soon']    = bSum[pid]!['soon']!    + 1;
          bSum[pid]!['soonQty'] = bSum[pid]!['soonQty']! + qty;
        }
      }
    }

    return p.products.map((prod) {
      final s = bSum[prod.id] ?? {};
      return <String, dynamic>{
        'id':             prod.id,
        'name':           prod.name,
        'sku':            prod.sku ?? '-',
        'unit':           prod.unit,
        'image_url':      prod.imageUrl,
        'category':       prod.category,
        'price':          prod.price,
        'cost':           prod.cost,
        'freshQty':       prod.stock,
        'low':            prod.lowStockThreshold ?? 10,
        'isOut':          prod.isOutOfStock,
        'isLow':          prod.isLowStock,
        'expiredBatches': s['expired'] ?? 0,
        'soonBatches':    s['soon']    ?? 0,
        'soonQty':        s['soonQty'] ?? 0,
      };
    }).toList();
  }

  List<Map<String, dynamic>> _buildBatchMaps(AppProvider p) =>
      p.batches.map((r) => <String, dynamic>{
        'id':          r['id'],
        'product_id':  r['product_id'],
        'productName': r['products']?['name']      as String? ?? '-',
        'imageUrl':    r['products']?['image_url'] as String?,
        'quantity':    ((r['quantity'] ?? 0) as num).toInt(),
        'batch_number': r['batch_number'],
        'isDisposed':  r['is_disposed'] ?? false,
        'dateMade':    r['date_made']   != null
            ? DateTime.tryParse(r['date_made'].toString())   : null,
        'expiryDate':  r['expiry_date'] != null
            ? DateTime.tryParse(r['expiry_date'].toString()) : null,
      }).toList();

  List<ProdAdj> _buildLog(AppProvider p) =>
      p.adjustmentLog.map(ProdAdj.from).toList();

  String _sku(String productName, List<Map<String, dynamic>> productMaps) {
    try {
      final prod = productMaps.firstWhere(
        (p) => (p['name'] as String? ?? '') == productName,
        orElse: () => <String, dynamic>{},
      );
      return prod['sku'] as String? ?? '-';
    } catch (_) { return '-'; }
  }

  List<Map<String, dynamic>> _filtered(List<Map<String, dynamic>> all) {
    return all.where((p) {
      final name  = (p['name']     as String? ?? '').toLowerCase();
      final cat   = (p['category'] as String? ?? '');
      final isOut = p['isOut'] as bool? ?? false;
      final isLow = p['isLow'] as bool? ?? false;
      final matchSearch = _searchQuery.isEmpty ||
          name.contains(_searchQuery.toLowerCase());
      final matchStatus = _statusFilter == 'All status'      ||
          (_statusFilter == 'Out of Stock' && isOut)          ||
          (_statusFilter == 'Low Stock'    && isLow)          ||
          (_statusFilter == 'In Stock'     && !isOut && !isLow);
      final matchCat = _categoryFilter == 'All categories' ||
          cat == _categoryFilter;
      return matchSearch && matchStatus && matchCat;
    }).toList();
  }

  List<String> _categories(List<Map<String, dynamic>> all) {
    final cats = all
        .map((p) => p['category'] as String? ?? 'Uncategorized')
        .toSet().toList()..sort();
    return ['All categories', ...cats];
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: ts(13)),
      backgroundColor: isError ? kRed : kGreen,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    ));
  }

  Future<void> _saveAdj({
    required String productId,
    required double qtyChange,
    required String reason,
    String? notes,
  }) async {
    final ok = await context.read<AppProvider>().saveStockAdjustment(
      productId: productId,
      qtyChange: qtyChange,
      reason:    reason,
      notes:     notes,
    );
    if (mounted) {
      ok ? _snack('Stock updated')
         : _snack('Failed to update stock', isError: true);
    }
  }

  List<Map<String, dynamic>> buildProductMapsForExport() =>
      _buildProductMaps(context.read<AppProvider>());

  List<Map<String, dynamic>> buildBatchMapsForExport() =>
      _buildBatchMaps(context.read<AppProvider>());

  List<ProdAdj> buildLogForExport() =>
      _buildLog(context.read<AppProvider>());

  List<Map<String, dynamic>> _filterBatches(
    List<Map<String, dynamic>> batches, {
    DateTime? start, DateTime? end,
  }) {
    if (start == null || end == null) return batches;
    final s = DateUtils.dateOnly(start);
    final e = DateUtils.dateOnly(end);
    return batches.where((b) {
      final dt = b['dateMade'] as DateTime?;
      if (dt == null) return false;
      final d = DateUtils.dateOnly(dt);
      return !d.isBefore(s) && !d.isAfter(e);
    }).toList();
  }

  List<ProdAdj> _filterLog(
    List<ProdAdj> log, {DateTime? start, DateTime? end}
  ) {
    if (start == null || end == null) return log;
    final s = DateUtils.dateOnly(start);
    final e = DateUtils.dateOnly(end);
    return log.where((a) {
      final d = DateUtils.dateOnly(a.createdAt);
      return !d.isBefore(s) && !d.isAfter(e);
    }).toList();
  }

  List<List<dynamic>> buildCsvRows(
    List<Map<String, dynamic>> products,
    List<Map<String, dynamic>> rawBatches,
    List<ProdAdj> rawLog, {
    DateTime? batchStart, DateTime? batchEnd,
    DateTime? logStart, DateTime? logEnd,
  }) {
    final batches = _filterBatches(rawBatches, start: batchStart, end: batchEnd);
    final log = _filterLog(rawLog, start: logStart, end: logEnd);
    String skuOf(String name) => _sku(name, products);

    List<dynamic> batchRow(Map<String, dynamic> b, {bool upper = false}) {
      final exp  = b['expiryDate'] as DateTime?;
      final made = b['dateMade']   as DateTime?;
      final st   = expStatus(exp);
      final name = b['productName'] as String? ?? '-';
      return [
        skuOf(name), csvSafe(name),
        made != null ? fmtDay(made) : '-',
        exp  != null ? fmtDay(exp)  : '-',
        '${b['quantity'] ?? 0} pcs',
        st == ExpStatus.expired ? (upper ? 'EXPIRED' : 'Expired')
            : st == ExpStatus.soon ? 'Expiring Soon' : 'Fresh',
      ];
    }

    return [
      ['STOCK SUMMARY'],
      ['SKU','Product Name','Category','Unit','Qty','Status',
       'Unit Price (PHP)','Cost (PHP)','Reorder Level'],
      ...products.map((p) => [
        csvSafe(p['sku']      as String? ?? '-'),
        csvSafe(p['name']     as String? ?? '-'),
        csvSafe(p['category'] as String? ?? '-'),
        csvSafe(p['unit']     as String? ?? 'pcs'),
        '${p['freshQty'] ?? 0}',
        (p['isOut'] as bool? ?? false) ? 'Out of Stock'
            : (p['isLow'] as bool? ?? false) ? 'Low Stock' : 'In Stock',
        ((p['price'] as double?) ?? 0.0).toStringAsFixed(2),
        ((p['cost']  as double?) ?? 0.0).toStringAsFixed(2),
        '${p['low'] ?? 0}',
      ]),
      [], ['SHELF LIFE MONITOR'],
      ['SKU','Product Name','Date Made','Expiry Date','Qty','Status'],
      ...() {
        final active = batches.where((b) => b['isDisposed'] != true).toList();
        active.sort((a, b) {
          int score(Map m) {
            final st = expStatus(m['expiryDate'] as DateTime?);
            if (st == ExpStatus.fresh)   return 0;
            if (st == ExpStatus.soon)    return 1;
            if (st == ExpStatus.expired) return 2;
            return 3;
          }
          return score(a).compareTo(score(b));
        });
        return active.map((b) => batchRow(b));
      }(),
      [], ['ADJUSTMENT LOG'],
      ['SKU','Product Name','Reason','Change','By','Date'],
      ...log.map((a) => [
        skuOf(a.productName), csvSafe(a.productName),
        reasonLabel(a.reason),
        '${a.qtyChange > 0 ? '+' : ''}${fmtQty(a.qtyChange)} pcs',
        (a.performedBy.isEmpty || a.performedBy == '-')
            ? 'Unknown' : csvSafe(a.performedBy),
        fmtDateTimeCsv(a.createdAt),
      ]),
    ];
  }

  pw.Document buildPdf(
    List<Map<String, dynamic>> products,
    List<Map<String, dynamic>> rawBatches,
    List<ProdAdj> rawLog, {
    DateTime? batchStart, DateTime? batchEnd,
    DateTime? logStart, DateTime? logEnd,
  }) {
    final batches = _filterBatches(rawBatches, start: batchStart, end: batchEnd);
    final log = _filterLog(rawLog, start: logStart, end: logEnd);
    final pdf = pw.Document();
    String skuOf(String name) => _sku(name, products);

    pw.TextStyle secStyle(PdfColor c) =>
        pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: c);

    pw.Widget pdfTable({
      required List<String> headers,
      required List<List<String>> data,
      required PdfColor headerColor,
    }) =>
        pw.Table.fromTextArray(
          headers: headers, data: data,
          headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold,
              color: PdfColors.white, fontSize: 8),
          headerDecoration: pw.BoxDecoration(color: headerColor),
          cellStyle: const pw.TextStyle(fontSize: 8),
          cellAlignment: pw.Alignment.centerLeft,
          headerAlignment: pw.Alignment.centerLeft,
          border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
        );

    List<String> batchRow(Map<String, dynamic> b, {bool upper = false}) {
      final exp  = b['expiryDate'] as DateTime?;
      final made = b['dateMade']   as DateTime?;
      final st   = expStatus(exp);
      final name = b['productName'] as String? ?? '-';
      return [
        skuOf(name), name,
        made != null ? fmtDay(made) : '-',
        exp  != null ? fmtDay(exp)  : '-',
        '${b['quantity'] ?? 0} pcs',
        st == ExpStatus.expired ? (upper ? 'EXPIRED' : 'Expired')
            : st == ExpStatus.soon ? 'Expiring Soon' : 'Fresh',
      ];
    }

    pdf.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(28),
      header: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text('Products Inventory Report',
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
          pw.Text('Generated: ${fmtDay(DateTime.now())}',
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
          pw.SizedBox(height: 6), pw.Divider(),
        ],
      ),
      build: (_) => [
        pw.Text('STOCK SUMMARY', style: secStyle(PdfColors.blueGrey800)),
        pw.SizedBox(height: 6),
        pdfTable(
          headers: ['SKU','Product Name','Category','Unit','Qty','Status',
                    'Price (PHP)','Cost (PHP)','Reorder Level'],
          data: products.map((p) => [
            p['sku'] as String? ?? '-', p['name'] as String? ?? '-',
            p['category'] as String? ?? '-', p['unit'] as String? ?? 'pcs',
            '${p['freshQty'] ?? 0}',
            (p['isOut'] as bool? ?? false) ? 'Out of Stock'
                : (p['isLow'] as bool? ?? false) ? 'Low Stock' : 'In Stock',
            ((p['price'] as double?) ?? 0.0).toStringAsFixed(2),
            ((p['cost']  as double?) ?? 0.0).toStringAsFixed(2),
            '${p['low'] ?? 0}',
          ]).toList(),
          headerColor: PdfColors.blueGrey800,
        ),
        pw.SizedBox(height: 16),
        pw.Text('SHELF LIFE MONITOR', style: secStyle(PdfColors.teal800)),
        pw.SizedBox(height: 6),
        pdfTable(
          headers: ['SKU','Product Name','Date Made','Expiry Date','Qty','Status'],
          data: () {
            final active = batches.where((b) => b['isDisposed'] != true).toList();
            active.sort((a, b) {
              int score(Map m) {
                final st = expStatus(m['expiryDate'] as DateTime?);
                if (st == ExpStatus.fresh)   return 0;
                if (st == ExpStatus.soon)    return 1;
                if (st == ExpStatus.expired) return 2;
                return 3;
              }
              return score(a).compareTo(score(b));
            });
            return active.map((b) => batchRow(b)).toList();
          }(),
          headerColor: PdfColors.teal800,
        ),
        pw.SizedBox(height: 16),
        pw.Text('ADJUSTMENT LOG', style: secStyle(PdfColors.purple900)),
        pw.SizedBox(height: 6),
        pdfTable(
          headers: ['SKU','Product Name','Reason','Change','By','Date'],
          data: log.map((a) => [
            skuOf(a.productName), a.productName,
            reasonLabel(a.reason),
            '${a.qtyChange > 0 ? '+' : ''}${fmtQty(a.qtyChange)} pcs',
            (a.performedBy.isEmpty || a.performedBy == '-')
                ? 'Unknown' : a.performedBy,
            fmtDateTimeCsv(a.createdAt),
          ]).toList(),
          headerColor: PdfColors.purple900,
        ),
      ],
    ));
    return pdf;
  }

  void _showBatchDetail(Map<String, dynamic> p,
      List<Map<String, dynamic>> batchMaps) {
    final productId      = p['id']   as String;
    final productName    = p['name'] as String? ?? '-';
    final productBatches = batchMaps.where(
      (b) => b['product_id'] == productId || b['productName'] == productName,
    ).toList();

    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
        child: SizedBox(width: 560, child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(color: kAccent, borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
            ),
            child: Row(children: [
              _ivImg(p['image_url'] as String?, size: 44),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(productName, style: ts(16, w: FontWeight.w700, color: Colors.white)),
                Text(p['category'] as String? ?? '-', style: ts(12, color: Colors.white70)),
              ])),
              IconButton(
                icon: const Icon(Icons.close, color: Colors.white70),
                onPressed: () => Navigator.pop(ctx),
              ),
            ]),
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 400),
            child: productBatches.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(32),
                    child: _empty(Icons.layers_outlined, 'No batches', 'No batches recorded for this product'),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(16),
                    itemCount: productBatches.length,
                    itemBuilder: (_, i) {
                      final b    = productBatches[i];
                      final exp  = b['expiryDate'] as DateTime?;
                      final made = b['dateMade']   as DateTime?;
                      final st   = expStatus(exp);
                      final qty  = b['quantity']   as int? ?? 0;
                      return _lightCard(
                        border: expFg(st).withOpacity(0.3),
                        child: Row(children: [
                          Container(
                            width: 46, height: 46,
                            decoration: BoxDecoration(color: kAccentBg, borderRadius: BorderRadius.circular(12)),
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Text(made != null ? mo[made.month] : '-', style: ts(9, w: FontWeight.w700, color: kBlue)),
                              Text(made != null ? '${made.day}' : '-', style: ts(16, w: FontWeight.w800, color: kAccent)),
                            ]),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('Batch · $qty pcs', style: ts(13, w: FontWeight.w700, color: kText)),
                            if (b['batch_number'] != null)
                                Text(b['batch_number'] as String, style: ts(10, w: FontWeight.w600, color: kBlue)),
                            if (made != null)
                              Text('Made ${fmtDay(made)}', style: ts(11, color: kSubtext)),
                          ])),
                          _chip(expText(exp), expBg(st), expFg(st)),
                        ]),
                      );
                    },
                  ),
          ),
        ])),
      ),
    );
  }

  void showAdjustDialog(Map<String, dynamic> p) {
    final qtyC   = TextEditingController();
    final notesC = TextEditingController();
    bool isAdd = false, saving = false;
    String reason = 'damaged';
    final productId   = p['id']   as String;
    final productName = p['name'] as String? ?? '-';
    final provider       = context.read<AppProvider>();
    final productBatches = _buildBatchMaps(provider)
        .where((b) =>
            (b['product_id'] as String? ?? '') == productId &&
            b['isDisposed'] != true &&
            expStatus(b['expiryDate'] as DateTime?) != ExpStatus.expired)
        .toList();
    Map<String, dynamic>? selectedBatch;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Dialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          insetPadding: EdgeInsets.symmetric(
            horizontal: MediaQuery.of(context).size.width * 0.3,
            vertical: 100,
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Header ───────────────────────────────────────────
                Row(children: [
                  Container(
                    width: 42, height: 42,
                    decoration: BoxDecoration(color: kAccentBg, borderRadius: BorderRadius.circular(12)),
                    child: const Icon(Icons.tune_rounded, color: kBlue, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Adjust Stock', style: ts(16, w: FontWeight.w700, color: kText)),
                      Text(productName, style: ts(12, color: kSubtext), overflow: TextOverflow.ellipsis),
                    ],
                  )),
                ]),
                const SizedBox(height: 14),

                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                        colors: [kAccent.withOpacity(0.85), kAccent],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(children: [
                    Text('Current Stock', style: ts(11, color: Colors.white60)),
                    Text('${fmtQty(p['freshQty'] as int? ?? 0)} units',
                        style: ts(24, w: FontWeight.w800, color: Colors.white)),
                  ]),
                ),
                const SizedBox(height: 14),
                ivAdjToggle(isAdd, (v) => setS(() {
                  isAdd  = v;
                  reason = v ? 'restock' : 'damaged';
                  if (v) selectedBatch = null; 
                })),
                const SizedBox(height: 12),
                if (!isAdd) ...[
                  Row(children: [
                    const Icon(Icons.layers_outlined, size: 14, color: kSubtext),
                    const SizedBox(width: 6),
                    Text('Batch', style: ts(12, w: FontWeight.w600, color: kSubtext)),
                    const SizedBox(width: 4),
                    Text('(optional)', style: ts(11, color: kSubtext)),
                  ]),
                  const SizedBox(height: 6),

                  if (productBatches.isEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                      decoration: BoxDecoration(
                          color: const Color(0xFFF5F5F5),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: kDivider)),
                      child: Row(children: [
                        const Icon(Icons.info_outline,
                            size: 14, color: kSubtext),
                        const SizedBox(width: 8),
                        Text('No active batches for this product',
                            style: ts(12, color: kSubtext)),
                      ]),
                    )
                  else
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: kDivider)),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          dropdownColor: Colors.white,
                          style: ts(13, color: kText),
                          icon: const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: kSubtext, size: 20),
                          value: selectedBatch?['id'] as String?,
                          hint: Text('Select a batch (optional)',
                              style: ts(13, color: kSubtext)),
                          items: [
                            DropdownMenuItem<String>(
                              value: '__none__',
                              child: Text('No specific batch',
                                  style: ts(13, color: kSubtext)),
                            ),
                            ...productBatches.map((b) {
                              final exp  = b['expiryDate'] as DateTime?;
                              final made = b['dateMade']   as DateTime?;
                              final qty  = b['quantity']   as int? ?? 0;
                              final bNum = b['batch_number'] as String?;
                              final st   = expStatus(exp);

                              final parts = <String>[
                                if (bNum != null) bNum,
                                if (made != null) 'Made ${fmtDay(made)}',
                                if (exp  != null) 'Exp ${fmtDay(exp)}',
                                '$qty pcs',
                              ];

                              return DropdownMenuItem<String>(
                                value: b['id'] as String,
                                child: Row(children: [
                                  Container(
                                    width: 8, height: 8,
                                    margin: const EdgeInsets.only(right: 8),
                                    decoration: BoxDecoration(color: expFg(st), shape: BoxShape.circle),
                                  ),
                                  Expanded(
                                    child: Text(
                                      parts.join('  \u00B7  '),
                                      style: ts(12, color: kText),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ]),
                              );
                            }),
                          ],
                          onChanged: (val) => setS(() {
                            if (val == '__none__') {
                              selectedBatch = null;
                            } else {
                              selectedBatch = productBatches.firstWhere((b) => b['id'] == val, orElse: () => <String, dynamic>{});
                              if (selectedBatch?.isEmpty == true) {
                                selectedBatch = null;
                              }
                            }
                          }),
                        ),
                      ),
                    ),

                  if (selectedBatch != null) ...[
                    const SizedBox(height: 8),
                    _selectedBatchChip(selectedBatch!),
                  ],
                  const SizedBox(height: 12),
                ],

                Text('Reason', style: ts(12, w: FontWeight.w600, color: kSubtext)),
                const SizedBox(height: 6),
                _lightDropdown(
                  reason,
                  isAdd
                      ? InventoryProductView.addReasons
                      : InventoryProductView.deductReasons,
                  (v) => setS(() => reason = v!),
                ),
                const SizedBox(height: 12),

                Text('Quantity', style: ts(12, w: FontWeight.w600, color: kSubtext)),
                const SizedBox(height: 6),
                TextField(
                    controller: qtyC,
                    style: ts(13, color: kText),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: ivDeco('e.g. 5')),
                const SizedBox(height: 12),

                Text('Notes (optional)',
                    style: ts(12, w: FontWeight.w600, color: kSubtext)),
                const SizedBox(height: 6),
                TextField(
                    controller: notesC,
                    maxLines: 2,
                    style: ts(13, color: kText),
                    decoration: ivDeco('e.g. 3 loaves found damaged')),
                const SizedBox(height: 18),

                ivAdjActions(saving, () async {
                  final qty = double.tryParse(qtyC.text.trim());
                  if (qty == null || qty <= 0) {
                    _snack('Enter a valid quantity', isError: true);
                    return;
                  }
                  setS(() => saving = true);
                  Navigator.pop(ctx);
                  final batchPrefix = selectedBatch != null
                      ? _buildBatchNotePrefix(selectedBatch!)
                      : '';
                  final userNotes = notesC.text.trim();
                  final combinedNotes = [batchPrefix, userNotes]
                      .where((s) => s.isNotEmpty)
                      .join(' \u00B7 ');

                  await _saveAdj(
                    productId: productId,
                    qtyChange: isAdd ? qty : -qty,
                    reason:    reason,
                    notes: combinedNotes.isNotEmpty ? combinedNotes : null,
                  );
                }, () => Navigator.pop(ctx)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _selectedBatchChip(Map<String, dynamic> b) {
    final exp  = b['expiryDate'] as DateTime?;
    final made = b['dateMade']   as DateTime?;
    final qty  = b['quantity']   as int? ?? 0;
    final bNum = b['batch_number'] as String?;
    final st   = expStatus(exp);
    final details = <String>[
      if (made != null) 'Made ${fmtDay(made)}',
      if (exp  != null) 'Expires ${fmtDay(exp)}',
      '$qty pcs available',
    ].join('  \u00B7  ');

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
          color: expBg(st),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: expFg(st).withOpacity(0.35))),
      child: Row(children: [
        Icon(Icons.layers_outlined, size: 14, color: expFg(st)),
        const SizedBox(width: 8),
        Expanded(child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              bNum != null ? 'Batch $bNum' : 'Selected Batch',
              style: ts(11, w: FontWeight.w700, color: expFg(st)),
            ),
            Text(details, style: ts(10, color: expFg(st).withOpacity(0.85))),
          ],
        )),
      ]),
    );
  }

  String _buildBatchNotePrefix(Map<String, dynamic> b) {
    final bNum  = b['batch_number'] as String?;
    final id    = b['id'] as String? ?? '';
    final label = bNum ??
        'Batch ${id.substring(0, id.length.clamp(0, 8)).toUpperCase()}';
    final made  = b['dateMade'] as DateTime?;
    return made != null ? '$label (${fmtDay(made)})' : label;
  }

  void showLogDetail(ProdAdj a) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Adjustment Detail', style: ts(15, w: FontWeight.w700, color: kText)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          ivDetailRow('Product', a.productName),
          ivDetailRow('Reason',  reasonLabel(a.reason)),
          ivDetailRow('Change', '${a.qtyChange > 0 ? '+' : ''}${fmtQty(a.qtyChange)} units'),
          if (a.notes != null && a.notes!.isNotEmpty)
            ivDetailRow('Notes', a.notes!),
          ivDetailRow('By',   a.performedBy),
          ivDetailRow('Date', fmtDateTime(a.createdAt)),
        ]),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: kAccent, foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('Close', style: ts(13, w: FontWeight.w600)),
          ),
        ],
      ),
    );
  }

void _confirmDispose(Map<String, dynamic> b) {
  showDialog<void>(
    context: context,
    builder: (_) => AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      title: Row(children: [
        const Icon(Icons.delete_sweep_outlined, color: kRed),
        const SizedBox(width: 8),
        Text('Mark as Disposed', style: ts(15, w: FontWeight.w700)),
      ]),
      content: Text(
        'Mark "${b['productName']}" batch (${b['quantity']} pcs) as disposed?\n\n'
        'This will deduct ${b['quantity']} pcs from stock.',
        style: ts(13, color: kSubtext),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('Cancel', style: ts(13, color: kSubtext)),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: kRed, foregroundColor: Colors.white,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          icon: const Icon(Icons.delete_sweep_outlined, size: 16),
          label: Text('Dispose', style: ts(13)),
          onPressed: () async {
            Navigator.pop(context);
            await _disposeBatch(b);
          },
        ),
      ],
    ),
  );
}

  Future<void> _disposeBatch(Map<String, dynamic> b) async {
    final app = context.read<AppProvider>();
    try {
      await app.supabase
          .from('production_records')
          .update({'is_disposed': true})
          .eq('id', b['id'] as String);

      await app.saveStockAdjustment(
        productId: b['product_id'] as String,
        qtyChange: -(b['quantity'] as int).toDouble(),
        reason: 'disposed',
         notes: 'Batch ${b['batch_number'] ?? b['id']} disposed',
      );

      await _fetchBatches();
      _snack('Batch marked as disposed');
    } catch (e) {
      _snack('Failed to dispose batch', isError: true);
    }
  }
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return Consumer<AppProvider>(
      builder: (context, provider, _) {
        final productMaps = _buildProductMaps(provider);
        final batchMaps   = _buildBatchMaps(provider);
        final logItems    = _buildLog(provider);
        return TabBarView(controller: tabCtrl, children: [
          _stockTab(provider, productMaps, batchMaps),
          _expiryTab(provider, batchMaps),
          _batchesTab(provider, batchMaps),
          _logTab(provider, logItems),
        ]);
      },
    );
  }

  Widget _stockTab(AppProvider provider,
      List<Map<String, dynamic>> products,
      List<Map<String, dynamic>> batchMaps) {
    if (provider.isLoading && products.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: kAccent));
    }
    if (products.isEmpty) {
      return ivEmpty(Icons.inventory_2_outlined, 'No products', 'Add products first');
    }

    final inStock  = products.where((p) =>
        !(p['isOut'] as bool? ?? false) && !(p['isLow'] as bool? ?? false)).length;
    final lowStock = products.where((p) =>  (p['isLow'] as bool? ?? false)).length;
    final outStock = products.where((p) =>  (p['isOut'] as bool? ?? false)).length;

    final filtered = _filtered(products)
      ..sort((a, b) {
        int rank(Map p) => (p['isOut'] as bool? ?? false) ? 0
            : (p['isLow'] as bool? ?? false) ? 1 : 2;
        return rank(a).compareTo(rank(b));
      });

    return RefreshIndicator(
      color: kAccent, backgroundColor: Colors.white,
      onRefresh: _fetchProducts,
      child: CustomScrollView(slivers: [
        SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Row(children: [
            _statCard('Total products', '${products.length}', 'all active',
                kBlue, kAccentBg, Icons.inventory_2_outlined),
            const SizedBox(width: 8),
            _statCard('In stock', '$inStock', 'healthy levels',
                kGreen, kGreenBg, Icons.check_circle_outline),
            const SizedBox(width: 8),
            _statCard('Low stock', '$lowStock', 'needs restock',
                kOrange, kOrangeBg, Icons.warning_amber_outlined),
            const SizedBox(width: 8),
            _statCard('Out of stock', '$outStock', 'action needed',
                kRed, kRedBg, Icons.remove_circle_outline),
          ]),
        )),
        SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Row(children: [
            Expanded(
              flex: 3,
              child: SizedBox(
                height: 40,
                child: TextField(
                  style: ts(13, color: kText),
                  onChanged: (v) => setState(() => _searchQuery = v),
                  decoration: InputDecoration(
                    hintText: 'Search products...',
                    hintStyle: ts(13, color: kSubtext),
                    prefixIcon: const Icon(Icons.search_rounded,
                        color: kSubtext, size: 18),
                    filled: true, fillColor: Colors.white,
                    contentPadding: EdgeInsets.zero,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: kDivider)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: kDivider)),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: kAccent, width: 1.5)),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _filterDropdown(
              value: _statusFilter,
              items: const ['All status', 'In Stock', 'Low Stock', 'Out of Stock'],
              icon: Icons.filter_list_rounded,
              onChanged: (v) => setState(() => _statusFilter = v!),
            ),
            const SizedBox(width: 8),
            _filterDropdown(
              value: _categoryFilter,
              items: _categories(products),
              icon: Icons.category_outlined,
              onChanged: (v) => setState(() => _categoryFilter = v!),
            ),
          ]),
        )),
        filtered.isEmpty
            ? SliverFillRemaining(
                child: ivEmpty(Icons.search_off_rounded,
                    'No results', 'Try adjusting your filters'))
            : SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                sliver: SliverGrid(
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 260,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                    childAspectRatio: 0.75,
                  ),
                  delegate: SliverChildBuilderDelegate(
                    (_, i) => _stockCard(filtered[i], batchMaps),
                    childCount: filtered.length,
                  ),
                ),
              ),
      ]),
    );
  }

  Widget _stockCard(Map<String, dynamic> p,
      List<Map<String, dynamic>> batchMaps) {
    final isOut          = p['isOut']          as bool?   ?? false;
    final isLow          = p['isLow']          as bool?   ?? false;
    final freshQty       = p['freshQty']       as int?    ?? 0;
    final expiredBatches = p['expiredBatches'] as int?    ?? 0;
    final soonBatches    = p['soonBatches']    as int?    ?? 0;
    final price          = p['price']          as double? ?? 0.0;
    final hasImage       = (p['image_url'] as String?)?.isNotEmpty ?? false;
    final sfg  = isOut ? kRed : isLow ? kOrange : kGreen;
    final slbl = isOut ? 'Out of stock' : isLow ? 'Low: $freshQty left' : null;
    final accentColor = expiredBatches > 0 ? kRed
        : soonBatches > 0 ? kOrange
        : isOut ? kRed : isLow ? kOrange : kGreen;

    return GestureDetector(
      onTap: () => _showBatchDetail(p, batchMaps),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: kDivider),
            boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.06),
                blurRadius: 6, offset: const Offset(0, 2))],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(height: 4, color: accentColor),
              AspectRatio(
                  aspectRatio: 1.2,
                  child: Stack(fit: StackFit.expand, children: [
                    hasImage
                        ? Image.network(p['image_url'] as String, fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => _imagePlaceholder())
                        : _imagePlaceholder(),
                    if (slbl != null)
                      Positioned(bottom: 0, left: 0, right: 0,
                        child: Container(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          color: sfg.withOpacity(0.88),
                          child: Text(slbl, textAlign: TextAlign.center,
                              style: ts(8, w: FontWeight.w700, color: Colors.white)),
                        ),
                      ),
                  ]),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(p['name'] as String? ?? '-',
                        style: ts(13, w: FontWeight.w700, color: kText),
                        maxLines: 1, overflow: TextOverflow.ellipsis),
                    const SizedBox(height: 2),
                    Text('\u20B1${price.toStringAsFixed(2)}', style: ts(12, w: FontWeight.w600, color: kAccent)),
                    const SizedBox(height: 6),
                    Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                      Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('Stock', style: ts(12, color: kSubtext)),
                        Text('$freshQty pcs', style: ts(12, w: FontWeight.w800, color: sfg)),
                      ]),
                      GestureDetector(
                        onTap: () => showAdjustDialog(p),
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                          decoration: BoxDecoration(color: kAccent, borderRadius: BorderRadius.circular(6)),
                          child: const Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(Icons.add_rounded, color: Colors.white, size: 24),
                          ]),
                        ),
                      ),
                    ]),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

Widget _expiryTab(AppProvider provider, List<Map<String, dynamic>> batchMaps) {
  if (provider.loadingBatches && batchMaps.isEmpty) {
    return const Center(child: CircularProgressIndicator(color: kAccent));
  }
  final activeBatches = batchMaps.where((b) => b['isDisposed'] != true).toList();
  final expired = activeBatches.where((b) =>
      expStatus(b['expiryDate'] as DateTime?) == ExpStatus.expired).toList();
  final soon  = activeBatches.where((b) =>
      expStatus(b['expiryDate'] as DateTime?) == ExpStatus.soon).toList();
  final fresh = activeBatches.where((b) =>
      expStatus(b['expiryDate'] as DateTime?) == ExpStatus.fresh).toList();
  final noExpiry = activeBatches.where((b) =>
      expStatus(b['expiryDate'] as DateTime?) == ExpStatus.none).toList();

  if (activeBatches.isEmpty) {
    return ivEmpty(Icons.breakfast_dining_outlined, 'All fresh!', 'No active batches to monitor');
  }
  return RefreshIndicator(
    color: kAccent, backgroundColor: Colors.white,
    onRefresh: _fetchBatches,
    child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 24), children: [
      if (expired.isNotEmpty) ...[
        _sectionHeader('Throw Out Now', expired.length, kRed),
        ...expired.map(_expiryCard), const SizedBox(height: 4),
      ],
      if (soon.isNotEmpty) ...[
        _sectionHeader('Sell These First', soon.length, kOrange),
        ...soon.map(_expiryCard), const SizedBox(height: 4),
      ],
      if (fresh.isNotEmpty) ...[
        _sectionHeader('Fresh', fresh.length, kGreen),
        ...fresh.map(_expiryCard), const SizedBox(height: 4),
      ],
      if (noExpiry.isNotEmpty) ...[
        _sectionHeader('No Expiry Set', noExpiry.length, kSubtext),
        ...noExpiry.map(_expiryCard),
      ],
    ]),
  );
}

  Widget _batchesTab(AppProvider provider, List<Map<String, dynamic>> batchMaps) {
    if (provider.loadingBatches && batchMaps.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: kAccent));
    }
    if (batchMaps.isEmpty) {
      return ivEmpty(Icons.layers_outlined, 'No batches yet', 'Add batches from Stock tab');
    }
    return RefreshIndicator(
      color: kAccent, backgroundColor: Colors.white,
      onRefresh: _fetchBatches,
      child: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        itemCount: batchMaps.length,
        itemBuilder: (_, i) => _batchCard(batchMaps[i]),
      ),
    );
  }

  Widget _logTab(AppProvider provider, List<ProdAdj> logItems) {
    if (provider.loadingLog && logItems.isEmpty) {
      return const Center(child: CircularProgressIndicator(color: kAccent));
    }
    final now   = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime start;
    DateTime end = today;

    switch (_logDateFilter) {
      case _DateFilter.today:
        start = today;
      case _DateFilter.thisWeek:
        start = today.subtract(Duration(days: today.weekday - 1));
      case _DateFilter.thisMonth:
        start = DateTime(now.year, now.month, 1);
      case _DateFilter.threeMonths:
        start = DateTime(now.year, now.month - 2, 1);
      case _DateFilter.custom:
        start = _logCustomStart ?? today;
        end   = _logCustomEnd   ?? today;
    }

    final filtered = logItems.where((a) {
      final d = DateTime(a.createdAt.year, a.createdAt.month, a.createdAt.day);
      return !d.isBefore(start) && !d.isAfter(end);
    }).toList();

    return RefreshIndicator(
      color: kAccent, backgroundColor: Colors.white,
      onRefresh: _fetchLog,
      child: CustomScrollView(slivers: [
        SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: logDateFilterChips(
            selected:    LogDateFilter.values[_logDateFilter.index],
            customStart: _logCustomStart,
            customEnd:   _logCustomEnd,
            accentColor: kAccent,
            onChanged:   (f) => setState(() => _logDateFilter = _DateFilter.values[f.index]),
            onCustomTap: _showLogCustomRangePicker,
          ),
        )),
        SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: kDivider)),
            child: Row(children: [
              const Icon(Icons.history_outlined, size: 15, color: kSubtext),
              const SizedBox(width: 8),
              Expanded(child: Text(_logDateFilter.label, style: ts(12, color: kSubtext))),
              Text('${filtered.length} entries', style: ts(13, w: FontWeight.w700, color: kAccent)),
            ]),
          ),
        )),
        filtered.isEmpty
            ? SliverFillRemaining(
                child: ivEmpty(Icons.history_outlined,
                    'No entries found', 'Try adjusting your date filter'))
            : SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, i) => _logRow(filtered[i]),
                    childCount: filtered.length,
                  ),
                ),
              ),
      ]),
    );
  }

  Widget _ivImg(String? url, {double size = 40}) {
    if (url != null && url.isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.network(url, width: size, height: size, fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _imgFallback(size)),
      );
    }
    return _imgFallback(size);
  }

  Widget _imgFallback(double size) => Container(
    width: size, height: size,
    decoration: BoxDecoration(color: kAccentBg, borderRadius: BorderRadius.circular(8)),
    child: Icon(Icons.inventory_2_outlined, color: kBlue, size: size * 0.5),
  );

  Widget _imagePlaceholder() => Container(
    color: kAccentBg,
    child: const Center(child: Icon(Icons.bakery_dining_outlined, color: kBlue, size: 32)),
  );

  Widget _empty(IconData icon, String title, String sub) =>
      Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 64, height: 64,
          decoration: const BoxDecoration(color: kAccentBg, shape: BoxShape.circle),
          child: Icon(icon, color: kBlue, size: 28)),
        const SizedBox(height: 14),
        Text(title, style: ts(15, w: FontWeight.w700, color: kText)),
        const SizedBox(height: 4),
        Text(sub, style: ts(13, color: kSubtext), textAlign: TextAlign.center),
      ]));

  Widget _sectionHeader(String title, int count, Color color) => Padding(
    padding: const EdgeInsets.only(bottom: 8, top: 4),
    child: Row(children: [
      Container(width: 3, height: 16,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2))),
      const SizedBox(width: 8),
      Text(title, style: ts(13, w: FontWeight.w700, color: color)),
      const SizedBox(width: 6),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: color.withOpacity(0.15),
            borderRadius: BorderRadius.circular(20)),
        child: Text('$count', style: ts(11, w: FontWeight.w700, color: color)),
      ),
    ]),
  );

Widget _expiryCard(Map<String, dynamic> b) {
  final exp  = b['expiryDate'] as DateTime?;
  final made = b['dateMade']   as DateTime?;
  final st   = expStatus(exp);
  final qty  = b['quantity']   as int? ?? 0;
  final isExpired = st == ExpStatus.expired;

  return _lightCard(
    border: expFg(st).withOpacity(0.25),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          _ivImg(b['imageUrl'] as String?, size: 44),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(b['productName'] as String? ?? '-', style: ts(13, w: FontWeight.w700, color: kText)),
            if (b['batch_number'] != null) ...[
              const SizedBox(height: 1),
              Text(b['batch_number'] as String, style: ts(10, w: FontWeight.w600, color: kSubtext)),
            ],
            if (made != null) ...[
              const SizedBox(height: 2),
              Text('Baked ${fmtDay(made)}', style: ts(11, color: kSubtext)),
            ],
          ])),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('$qty pcs', style: ts(13, w: FontWeight.w800, color: kText)),
            const SizedBox(height: 4),
            _chip(expText(exp), expBg(st), expFg(st)),
          ]),
        ]),
        if (isExpired) ...[
          const SizedBox(height: 10),
          const Divider(height: 1, color: Color(0xFFFFE0E0)),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            GestureDetector(
              onTap: () => _confirmDispose(b),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: kRedBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: kRed.withOpacity(0.4)),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.delete_sweep_outlined, size: 13, color: kRed),
                  const SizedBox(width: 5),
                  Text('Mark as Disposed', style: ts(11, w: FontWeight.w700, color: kRed)),
                ]),
              ),
            ),
          ]),
        ],
      ],
    ),
  );
}
  Widget _batchCard(Map<String, dynamic> b) {
    final exp       = b['expiryDate'] as DateTime?;
    final made      = b['dateMade']   as DateTime?;
    final st        = expStatus(exp);
    final qty       = b['quantity']   as int? ?? 0;
    final isExpired = st == ExpStatus.expired;
    return Opacity(
      opacity: isExpired ? 0.55 : 1.0,
      child: _lightCard(
        border: isExpired ? kRed.withOpacity(0.25)
            : st == ExpStatus.soon ? kOrange.withOpacity(0.25) : null,
        child: Row(children: [
          Container(width: 46, height: 46,
            decoration: BoxDecoration(
                color: isExpired ? const Color(0xFFEEF0F3) : kAccentBg,
                borderRadius: BorderRadius.circular(12)),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(made != null ? mo[made.month] : '-', style: ts(9, w: FontWeight.w700, color: isExpired ? kSubtext : kBlue)),
              Text(made != null ? '${made.day}' : '-', style: ts(16, w: FontWeight.w800, color: isExpired ? kSubtext : kAccent)),
            ]),
          ),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(b['productName'] as String? ?? '-',
                  style: ts(13, w: FontWeight.w700, color: kText),
                  maxLines: 1, overflow: TextOverflow.ellipsis)),
              if (b['batch_number'] != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: kAccentBg,
                    borderRadius: BorderRadius.circular(5),
                  ),
                  child: Text(b['batch_number'] as String,
                      style: ts(9, w: FontWeight.w700, color: kBlue)),
                ),
              ],
              if (isExpired) ...[
                const SizedBox(width: 6),
                _chip('EXPIRED', kRedBg, kRed),
              ],
            ]),
            if (made != null) ...[
              const SizedBox(height: 2),
              Text('Made ${fmtDay(made)}', style: ts(11, color: kSubtext)),
            ],
          ])),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('$qty pcs', style: ts(13, w: FontWeight.w800, color: kText)),
            const SizedBox(height: 4),
            _chip(expText(exp), expBg(st), expFg(st)),
          ]),
        ]),
      ),
    );
  }

  Widget _logRow(ProdAdj a) {
    final isAdd = a.qtyChange > 0;
    final fg = isAdd ? kGreen : kRed;
    final bg = isAdd ? kGreenBg : kRedBg;
    return _lightCard(child: InkWell(
      onTap: () => showLogDetail(a),
      borderRadius: BorderRadius.circular(12),
      child: Row(children: [
        Container(width: 38, height: 38,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
          child: Icon(isAdd ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded, color: fg, size: 17,),
        ),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(a.productName, style: ts(13, w: FontWeight.w700, color: kText)),
          const SizedBox(height: 3),
          Row(children: [
            _chip(reasonLabel(a.reason), kAccentBg, kBlue),
            const SizedBox(width: 6),
            Flexible(child: Text(a.performedBy, style: ts(10, color: kSubtext), overflow: TextOverflow.ellipsis)),
          ]),
          if (a.notes != null && a.notes!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(a.notes!, style: ts(11, color: kSubtext), maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ])),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${isAdd ? '+' : ''}${fmtQty(a.qtyChange)}', style: ts(15, w: FontWeight.w800, color: fg)),
          const SizedBox(height: 2),
          Text(fmtDateTime(a.createdAt), style: ts(9, color: kSubtext)),
        ]),
      ]),
    ));
  }

  Widget _filterDropdown({
    required String value,
    required List<String> items,
    required IconData icon,
    required ValueChanged<String?> onChanged,
  }) =>
      Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: kDivider)),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: value, dropdownColor: Colors.white, style: ts(12, color: kText),
            icon: const Icon(Icons.keyboard_arrow_down_rounded, color: kSubtext, size: 16),
            isDense: true,
            items: items.map((s) => DropdownMenuItem(
                value: s,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(icon, size: 14, color: kSubtext),
                  const SizedBox(width: 4),
                  Text(s, style: ts(12, color: kText)),
                ]))).toList(),
            onChanged: onChanged,
          ),
        ),
      );

  Widget _statCard(String label, String value, String sub,
      Color fg, Color bg, IconData icon) =>
      Expanded(child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: kDivider)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: ts(10, color: kSubtext)),
          const SizedBox(height: 4),
          Text(value, style: ts(22, w: FontWeight.w800, color: fg)),
          const SizedBox(height: 2),
          Text(sub, style: ts(9, color: kSubtext)),
        ]),
      ));

  Widget _lightCard({required Widget child, Color? border}) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border ?? kDivider)),
    child: child,
  );

  Widget _chip(String label, Color bg, Color fg) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(5)),
    child: Text(label, style: ts(9, w: FontWeight.w600, color: fg)),
  );

  Widget _lightDropdown(String value, List<Map<String, String>> items,
      ValueChanged<String?> onChanged) =>
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: kDivider)),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: value, dropdownColor: Colors.white, style: ts(13, color: kText),
            icon: const Icon(Icons.keyboard_arrow_down_rounded, color: kSubtext, size: 20),
            items: items.map((r) => DropdownMenuItem<String>(
                value: r['value'],
                child: Text(r['label']!, style: ts(13, color: kText)))).toList(),
            onChanged: onChanged,
          ),
        ),
      );

  Future<void> _showLogCustomRangePicker() async {
    final result = await showLogCustomRangePicker(
      context,
      initialStart: _logCustomStart,
      initialEnd:   _logCustomEnd,
      accentColor:  kAccent,
    );
    if (result != null) {
      setState(() {
        _logCustomStart = result.start;
        _logCustomEnd   = result.end;
        _logDateFilter  = _DateFilter.custom;
      });
    }
  }
}