import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'batch.dart';
import 'inventory.dart';

class InventoryProductView extends StatefulWidget {
  const InventoryProductView({super.key});

  static final List<Map<String, Object>> tabItems = [
    {'icon': Icons.inventory_2_outlined,     'label': 'Stock'},
    {'icon': Icons.event_available_outlined, 'label': 'Expiry'},
    {'icon': Icons.layers_outlined,          'label': 'Batches'},
    {'icon': Icons.history_outlined,         'label': 'Log'},
  ];

  @override State<InventoryProductView> createState() => InventoryProductViewState();
}

class InventoryProductViewState extends State<InventoryProductView>
    with AutomaticKeepAliveClientMixin, SingleTickerProviderStateMixin {
  @override bool get wantKeepAlive => true;

  late TabController tabCtrl;
  final _sb = Supabase.instance.client;

  List<Map<String, dynamic>> products = [];
  List<Map<String, dynamic>> batches  = [];
  List<ProdAdj>              log      = [];
  bool loadP = true, loadB = true, loadL = true;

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
  void initState() {
    super.initState();
    tabCtrl = TabController(length: 4, vsync: this);
    tabCtrl.addListener(() => setState(() {}));
    fetchAll();
  }

  @override void dispose() { tabCtrl.dispose(); super.dispose(); }

  // ── Fetch all — products first, then batches & log ────────────────────────
  Future<void> fetchAll() async {
    await fetchProducts();
    await Future.wait([fetchBatches(), fetchLog()]);
  }

  // ── Safe SKU lookup ───────────────────────────────────────────────────────
  String _sku(String productName) {
    try {
      final prod = products.firstWhere(
          (p) => (p['name'] as String? ?? '') == productName,
          orElse: () => <String, dynamic>{});
      return prod['sku'] as String? ?? '-';
    } catch (_) { return '-'; }
  }

  // ── Fetch products ────────────────────────────────────────────────────────
  Future<void> fetchProducts() async {
  setState(() => loadP = true);
  try {
    final rows = List<Map<String, dynamic>>.from(
      await _sb.from('products')
          .select('id, name, sku, image_url, low_stock_level, '
              'unit, categories(name), price, cost')
          .eq('status', 'active')
          .eq('owner_id', _sb.auth.currentUser!.id)
          .order('name'));

    // ── DEBUG 1: raw rows from Supabase
    debugPrint('=== RAW ROWS FROM SUPABASE ===');
    for (final r in rows) {
      debugPrint('  name=${r['name']} | sku=${r['sku']} | '
          'sku_type=${r['sku']?.runtimeType}');
    }

    final stockRows = List<Map<String, dynamic>>.from(
        await _sb.from('product_stock').select('product_id, total_qty'));
    final stockMap = {for (final s in stockRows)
      s['product_id'] as String: (s['total_qty'] as num).toInt()};

    final batchRows = List<Map<String, dynamic>>.from(
        await _sb.from('batches')
            .select('product_id, quantity, expiry_date'));
    final Map<String, Map<String, int>> bSum = {};
    final today = DateUtils.dateOnly(DateTime.now());

    for (final b in batchRows) {
      final pid = b['product_id'] as String? ?? '';
      final qty = ((b['quantity'] ?? 0) as num).toInt();
      final exp = b['expiry_date'] != null
          ? DateTime.tryParse(b['expiry_date'].toString()) : null;
      bSum.putIfAbsent(pid, () =>
          {'expired': 0, 'soon': 0, 'soonQty': 0});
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

    setState(() {
      products = rows.map((r) {
        final id    = r['id']    as String? ?? '';
        final fq    = stockMap[id] ?? 0;
        final low   = ((r['low_stock_level'] ?? 10) as num).toInt();
        final s     = bSum[id] ?? {};
        final price = ((r['price'] ?? 0) as num).toDouble();
        final cost  = ((r['cost']  ?? 0) as num).toDouble();
        final sku   = r['sku'] as String? ?? '-';

        // ── DEBUG 2: mapped product
        debugPrint('  MAPPED: name=${ r['name']} | sku=$sku');

        return <String, dynamic>{
          'id':       id,
          'name':     r['name']  as String? ?? '-',
          'sku':      sku,
          'unit':     r['unit']  as String? ?? 'pcs',
          'image_url': r['image_url'] as String?,
          'category': r['categories']?['name'] as String? ?? 'Uncategorized',
          'price':    price,
          'cost':     cost,
          'freshQty': fq,
          'low':      low,
          'isOut':    fq == 0,
          'isLow':    fq > 0 && fq <= low,
          'expiredBatches': s['expired'] ?? 0,
          'soonBatches':    s['soon']    ?? 0,
          'soonQty':        s['soonQty'] ?? 0,
        };
      }).toList();
      loadP = false;
    });

    // ── DEBUG 3: final products list
    debugPrint('=== FINAL PRODUCTS LIST ===');
    for (final p in products) {
      debugPrint('  name=${p['name']} | sku=${p['sku']}');
    }

  } catch (e) {
    debugPrint('fetchProducts ERROR: $e');
    setState(() => loadP = false);
  }
}
  // ── Fetch batches — only owner's products ─────────────────────────────────
  Future<void> fetchBatches() async {
    setState(() => loadB = true);
    try {
      final ownerProductIds =
          products.map((p) => p['id'] as String).toList();
      if (ownerProductIds.isEmpty) {
        setState(() { batches = []; loadB = false; });
        return;
      }
      final rows = List<Map<String, dynamic>>.from(
        await _sb.from('batches')
            .select('id, product_id, quantity, date_made, '
                'expiry_date, products(name, image_url)')
            .inFilter('product_id', ownerProductIds)
            .order('date_made', ascending: false));
      setState(() {
        batches = rows.map((r) => <String, dynamic>{
          'id':          r['id'],
          'productName': r['products']?['name']      as String? ?? '-',
          'imageUrl':    r['products']?['image_url'] as String?,
          'quantity':    ((r['quantity'] ?? 0) as num).toInt(),
          'dateMade':    r['date_made']   != null
              ? DateTime.tryParse(r['date_made'].toString())   : null,
          'expiryDate':  r['expiry_date'] != null
              ? DateTime.tryParse(r['expiry_date'].toString()) : null,
        }).toList();
        loadB = false;
      });
    } catch (e) { setState(() => loadB = false); }
  }

  Future<void> fetchLog() async {
    setState(() => loadL = true);
    try {
      final rows = List<Map<String, dynamic>>.from(
        await _sb.from('product_stock_adjustments')
            .select('*, products(name), profiles(full_name)')
            .eq('owner_id', _sb.auth.currentUser!.id) // ← direct filter
            .order('created_at', ascending: false)
            .limit(150));
      setState(() {
        log = rows.map(ProdAdj.from).toList();
        loadL = false;
      });
    } catch (e) { setState(() => loadL = false); }
  }

  void _snack(String msg, {bool isError = false}) {
  if (!mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    content: Text(msg, style: ts(13)),
    backgroundColor: isError ? kRed : kGreen,
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 12)));
}


Future<void> saveAdj({
  required String productId,
  required String productName,
  required double qtyChange,
  required String reason,
  String? notes,
}) async {
  try {
    await _sb.from('product_stock_adjustments').insert({
      'product_id':   productId,
      'performed_by': _sb.auth.currentUser!.id,
      'owner_id':     _sb.auth.currentUser!.id,
      'reason':       reason,
      'qty_change':   qtyChange,
      if (notes != null && notes.isNotEmpty) 'notes': notes,
    });
    await fetchAll();
    if (mounted) _snack('Stock updated');
  } catch (e) {
    if (mounted) _snack('Failed: $e', isError: true);
  }
}
  // ── Export CSV ────────────────────────────────────────────────────────────
  List<List<dynamic>> buildCsvRows() {
    debugPrint('=== PRODUCTS FOR EXPORT ===');
    for (final p in products) {
      debugPrint('Name: ${p['name']} | SKU: ${p['sku']}');
    }
    return [
      // ── STOCK SUMMARY
      ['STOCK SUMMARY'],
      ['SKU', 'Product Name', 'Category', 'Unit', 'Qty',
        'Status', 'Unit Price (PHP)', 'Cost (PHP)', 'Reorder Level'],
      ...products.map((p) => [
        csvSafe(p['sku']      as String? ?? '-'),
        csvSafe(p['name']     as String? ?? '-'),
        csvSafe(p['category'] as String? ?? '-'),
        csvSafe(p['unit']     as String? ?? 'pcs'),
        '${p['freshQty'] ?? 0}',
        (p['isOut'] as bool? ?? false)
            ? 'Out of Stock'
            : (p['isLow'] as bool? ?? false) ? 'Low Stock' : 'In Stock',
        ((p['price'] as double?) ?? 0.0).toStringAsFixed(2),
        ((p['cost']  as double?) ?? 0.0).toStringAsFixed(2),
        '${p['low'] ?? 0}',
      ]),
      [],
      // ── EXPIRY MONITOR
      ['EXPIRY MONITOR'],
      ['SKU', 'Product Name', 'Date Made', 'Expiry Date', 'Qty', 'Status'],
      ...batches.map((b) {
        final exp  = b['expiryDate'] as DateTime?;
        final made = b['dateMade']   as DateTime?;
        final st   = expStatus(exp);
        final name = b['productName'] as String? ?? '-';
        return [
          _sku(name),
          csvSafe(name),
          made != null ? fmtDay(made) : '-',
          exp  != null ? fmtDay(exp)  : '-',
          '${b['quantity'] ?? 0} pcs',
          st == ExpStatus.expired ? 'EXPIRED'
              : st == ExpStatus.soon ? 'Expiring Soon' : 'Fresh',
        ];
      }),
      [],
      // ── BATCH HISTORY
      ['BATCH HISTORY'],
      ['SKU', 'Product Name', 'Date Made', 'Expiry Date', 'Qty', 'Status'],
      ...batches.map((b) {
        final exp  = b['expiryDate'] as DateTime?;
        final made = b['dateMade']   as DateTime?;
        final st   = expStatus(exp);
        final name = b['productName'] as String? ?? '-';
        return [
          _sku(name),
          csvSafe(name),
          made != null ? fmtDay(made) : '-',
          exp  != null ? fmtDay(exp)  : '-',
          '${b['quantity'] ?? 0} pcs',
          st == ExpStatus.expired ? 'Expired'
              : st == ExpStatus.soon ? 'Expiring Soon' : 'Fresh',
        ];
      }),
      [],
      // ── ADJUSTMENT LOG
      ['ADJUSTMENT LOG'],
      ['SKU', 'Product Name', 'Reason', 'Change', 'By', 'Date'],
      ...log.map((a) => [
        _sku(a.productName),
        csvSafe(a.productName),
        reasonLabel(a.reason),
        '${a.qtyChange > 0 ? '+' : ''}${fmtQty(a.qtyChange)} pcs',
        (a.performedBy.isEmpty || a.performedBy == '-')
            ? 'Unknown' : csvSafe(a.performedBy),
        fmtDateTimeCsv(a.createdAt),
      ]),
    ];
  }

  // ── Export PDF ────────────────────────────────────────────────────────────
  pw.Document buildPdf() {
    final pdf = pw.Document();

    pw.TextStyle sectionStyle(PdfColor color) => pw.TextStyle(
        fontSize: 13, fontWeight: pw.FontWeight.bold, color: color);

    pw.Widget pdfTable({
      required List<String> headers,
      required List<List<String>> data,
      required PdfColor headerColor,
    }) =>
        pw.Table.fromTextArray(
          headers: headers,
          data: data,
          headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white, fontSize: 8),
          headerDecoration: pw.BoxDecoration(color: headerColor),
          cellStyle: const pw.TextStyle(fontSize: 8),
          cellAlignment: pw.Alignment.centerLeft,
          headerAlignment: pw.Alignment.centerLeft,
          border: pw.TableBorder.all(
              color: PdfColors.grey300, width: 0.5),
          cellPadding: const pw.EdgeInsets.symmetric(
              horizontal: 4, vertical: 4),
          oddRowDecoration: const pw.BoxDecoration(
              color: PdfColors.grey100),
        );

    pdf.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(28),
      header: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
        pw.Text('Products Inventory Report',
            style: pw.TextStyle(
                fontSize: 18, fontWeight: pw.FontWeight.bold)),
        pw.Text('Generated: ${fmtDay(DateTime.now())}',
            style: const pw.TextStyle(
                fontSize: 10, color: PdfColors.grey600)),
        pw.SizedBox(height: 6),
        pw.Divider(),
      ]),
      build: (_) => [
        // ── Stock Summary
        pw.Text('STOCK SUMMARY',
            style: sectionStyle(PdfColors.blueGrey800)),
        pw.SizedBox(height: 6),
        pdfTable(
          headers: ['SKU', 'Product Name', 'Category', 'Unit',
            'Qty', 'Status', 'Price (PHP)', 'Cost (PHP)',
            'Reorder Level'],
          data: products.map((p) => [
            p['sku']      as String? ?? '-',
            p['name']     as String? ?? '-',
            p['category'] as String? ?? '-',
            p['unit']     as String? ?? 'pcs',
            '${p['freshQty'] ?? 0}',
            (p['isOut'] as bool? ?? false)
                ? 'Out of Stock'
                : (p['isLow'] as bool? ?? false)
                    ? 'Low Stock' : 'In Stock',
            ((p['price'] as double?) ?? 0.0).toStringAsFixed(2),
            ((p['cost']  as double?) ?? 0.0).toStringAsFixed(2),
            '${p['low'] ?? 0}',
          ]).toList(),
          headerColor: PdfColors.blueGrey800,
        ),
        pw.SizedBox(height: 16),

        // ── Expiry Monitor
        pw.Text('EXPIRY MONITOR',
            style: sectionStyle(PdfColors.orange900)),
        pw.SizedBox(height: 6),
        pdfTable(
          headers: ['SKU', 'Product Name', 'Date Made',
            'Expiry Date', 'Qty', 'Status'],
          data: batches.map((b) {
            final exp  = b['expiryDate'] as DateTime?;
            final made = b['dateMade']   as DateTime?;
            final st   = expStatus(exp);
            final name = b['productName'] as String? ?? '-';
            return [
              _sku(name),
              name,
              made != null ? fmtDay(made) : '-',
              exp  != null ? fmtDay(exp)  : '-',
              '${b['quantity'] ?? 0} pcs',
              st == ExpStatus.expired ? 'EXPIRED'
                  : st == ExpStatus.soon ? 'Expiring Soon' : 'Fresh',
            ];
          }).toList(),
          headerColor: PdfColors.orange900,
        ),
        pw.SizedBox(height: 16),

        // ── Batch History
        pw.Text('BATCH HISTORY',
            style: sectionStyle(PdfColors.teal900)),
        pw.SizedBox(height: 6),
        pdfTable(
          headers: ['SKU', 'Product Name', 'Date Made',
            'Expiry Date', 'Qty', 'Status'],
          data: batches.map((b) {
            final exp  = b['expiryDate'] as DateTime?;
            final made = b['dateMade']   as DateTime?;
            final st   = expStatus(exp);
            final name = b['productName'] as String? ?? '-';
            return [
              _sku(name),
              name,
              made != null ? fmtDay(made) : '-',
              exp  != null ? fmtDay(exp)  : '-',
              '${b['quantity'] ?? 0} pcs',
              st == ExpStatus.expired ? 'Expired'
                  : st == ExpStatus.soon ? 'Expiring Soon' : 'Fresh',
            ];
          }).toList(),
          headerColor: PdfColors.teal900,
        ),
        pw.SizedBox(height: 16),

        // ── Adjustment Log
        pw.Text('ADJUSTMENT LOG',
            style: sectionStyle(PdfColors.purple900)),
        pw.SizedBox(height: 6),
        pdfTable(
          headers: ['SKU', 'Product Name', 'Reason',
            'Change', 'By', 'Date'],
          data: log.map((a) => [
            _sku(a.productName),
            a.productName,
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

  // ── Adjust Dialog ─────────────────────────────────────────────────────────
  void showAdjustDialog(Map<String, dynamic> p) {
    final qtyC   = TextEditingController();
    final notesC = TextEditingController();
    bool isAdd = false, saving = false;
    String reason = 'damaged';

    showDialog<void>(context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Dialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20)),
          insetPadding: const EdgeInsets.symmetric(
              horizontal: 20, vertical: 60),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Row(children: [
                Container(width: 42, height: 42,
                  decoration: BoxDecoration(color: kBlueBg,
                      borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.tune_rounded,
                      color: kBlue, size: 20)),
                const SizedBox(width: 12),
                Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('Adjust Stock',
                      style: ts(16, w: FontWeight.w700, color: kText)),
                  Text(p['name'] as String? ?? '-',
                      style: ts(12, color: kSubtext),
                      overflow: TextOverflow.ellipsis),
                ])),
              ]),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [Color(0xFF2A6B90), kPrimary],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(12)),
                child: Column(children: [
                  Text('Current Stock',
                      style: ts(11, color: Colors.white60)),
                  Text('${fmtQty(p['freshQty'] as int? ?? 0)} units',
                      style: ts(24, w: FontWeight.w800,
                          color: Colors.white)),
                ])),
              const SizedBox(height: 14),
              ivAdjToggle(isAdd, (v) => setS(() {
                isAdd  = v;
                reason = v ? 'restock' : 'damaged';
              })),
              const SizedBox(height: 12),
              Text('Reason',
                  style: ts(12, w: FontWeight.w600, color: kSubtext)),
              const SizedBox(height: 6),
              ivReasonDropdown(reason,
                  isAdd ? addReasons : deductReasons,
                  (v) => setS(() => reason = v!)),
              const SizedBox(height: 12),
              Text('Quantity',
                  style: ts(12, w: FontWeight.w600, color: kSubtext)),
              const SizedBox(height: 6),
              TextField(
                  controller: qtyC,
                  style: ts(13, color: kText),
                  keyboardType: const TextInputType.numberWithOptions(
                      decimal: true),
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
                await saveAdj(
                  productId:   p['id']   as String,
                  productName: p['name'] as String? ?? '-',
                  qtyChange:   isAdd ? qty : -qty,
                  reason:      reason,
                  notes:       notesC.text.trim(),
                );
              }, () => Navigator.pop(ctx)),
            ])))));
  }

  void showLogDetail(ProdAdj a) {
    showDialog<void>(context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16)),
        title: Text('Adjustment Detail',
            style: ts(15, w: FontWeight.w700, color: kText)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          ivDetailRow('Product',  a.productName),
          ivDetailRow('Reason',   reasonLabel(a.reason)),
          ivDetailRow('Change',
              '${a.qtyChange > 0 ? '+' : ''}${fmtQty(a.qtyChange)} units'),
          if (a.notes != null && a.notes!.isNotEmpty)
            ivDetailRow('Notes', a.notes!),
          ivDetailRow('By',   a.performedBy),
          ivDetailRow('Date', fmtDateTime(a.createdAt)),
        ]),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx),
            style: ElevatedButton.styleFrom(
                backgroundColor: kPrimary,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10))),
            child: Text('Close',
                style: ts(13, w: FontWeight.w600))),
        ]));
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return TabBarView(controller: tabCtrl,
        children: [
          _stockTab(),
          _expiryTab(),
          _batchesTab(),
          _logTab(),
        ]);
  }

  Widget _stockTab() {
    if (loadP) return const Center(
        child: CircularProgressIndicator(color: kPrimary));
    if (products.isEmpty) return ivEmpty(
        Icons.inventory_2_outlined, 'No products', 'Add products first');
    final sorted = [...products]..sort((a, b) {
      int r(Map p) =>
          (p['isOut'] as bool? ?? false) ? 0
          : (p['isLow'] as bool? ?? false) ? 1 : 2;
      return r(a).compareTo(r(b));
    });
    return RefreshIndicator(color: kPrimary, onRefresh: fetchProducts,
      child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 130),
          itemCount: sorted.length,
          itemBuilder: (_, i) => _stockCard(sorted[i])));
  }

  Widget _stockCard(Map<String, dynamic> p) {
    final isOut          = p['isOut']          as bool? ?? false;
    final isLow          = p['isLow']          as bool? ?? false;
    final freshQty       = p['freshQty']       as int?  ?? 0;
    final expiredBatches = p['expiredBatches'] as int?  ?? 0;
    final soonBatches    = p['soonBatches']    as int?  ?? 0;
    final soonQty        = p['soonQty']        as int?  ?? 0;
    final sfg  = isOut ? kRed    : isLow ? kOrange  : kGreen;
    final sbg  = isOut ? kRedBg  : isLow ? kOrangeBg : kGreenBg;
    final slbl = isOut ? 'Out of Stock'
        : isLow ? 'Low Stock' : 'In Stock';
    Color? border;
    if (expiredBatches > 0)   border = kRed.withOpacity(0.3);
    else if (soonBatches > 0) border = kOrange.withOpacity(0.3);
    else if (isOut || isLow)  border = sfg.withOpacity(0.2);

    return ivCard(border: border,
      onTap: () => Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(builder: (_) => BatchScreen(
            productId:       p['id']       as String,
            productName:     p['name']     as String? ?? '-',
            productCategory: p['category'] as String? ?? '-')))
          .then((_) => fetchAll()),
      child: Row(children: [
        ivImg(p['image_url'] as String?, size: 52),
        const SizedBox(width: 12),
        Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(p['name'] as String? ?? '-',
              style: ts(13, w: FontWeight.w700, color: kText)),
          const SizedBox(height: 2),
          Text(p['category'] as String? ?? '-',
              style: ts(11, color: kSubtext)),
          const SizedBox(height: 7),
          Wrap(spacing: 5, runSpacing: 4, children: [
            ivChip(slbl, sbg, sfg),
            ivChip('$freshQty pcs', kBlueBg, kBlue),
            if (soonBatches > 0)
              ivChip('$soonQty expiring', kOrangeBg, kOrange),
            if (expiredBatches > 0)
              ivChip('$expiredBatches expired', kRedBg, kRed),
          ]),
        ])),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () => showAdjustDialog(p),
          behavior: HitTestBehavior.opaque,
          child: Container(width: 36, height: 36,
            decoration: BoxDecoration(color: kBlueBg,
                borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.tune_rounded,
                color: kBlue, size: 18))),
      ]));
  }

  Widget _expiryTab() {
    if (loadB) return const Center(
        child: CircularProgressIndicator(color: kPrimary));
    final expired = batches.where((b) =>
        expStatus(b['expiryDate'] as DateTime?) ==
            ExpStatus.expired).toList();
    final soon = batches.where((b) =>
        expStatus(b['expiryDate'] as DateTime?) ==
            ExpStatus.soon).toList();
    final fresh = batches.where((b) =>
        expStatus(b['expiryDate'] as DateTime?) ==
            ExpStatus.fresh).toList();
    if (expired.isEmpty && soon.isEmpty && fresh.isEmpty)
      return ivEmpty(Icons.event_available_outlined,
          'No batches yet', 'Add batches from Stock tab');
    return RefreshIndicator(color: kPrimary, onRefresh: fetchBatches,
      child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 130),
          children: [
        if (expired.isNotEmpty) ...[
          ivSectionHeader('', 'Throw Out Now', expired.length, kRed),
          ...expired.map(_expiryCard),
          const SizedBox(height: 4),
        ],
        if (soon.isNotEmpty) ...[
          ivSectionHeader('', 'Sell These First', soon.length, kOrange),
          ...soon.map(_expiryCard),
          const SizedBox(height: 4),
        ],
        if (fresh.isNotEmpty) ...[
          ivSectionHeader('', 'Fresh', fresh.length, kGreen),
          ...fresh.map(_expiryCard),
        ],
      ]));
  }

  Widget _expiryCard(Map<String, dynamic> b) {
    final exp  = b['expiryDate'] as DateTime?;
    final made = b['dateMade']   as DateTime?;
    final st   = expStatus(exp);
    final qty  = b['quantity'] as int? ?? 0;
    return ivCard(border: expFg(st).withOpacity(0.2),
      child: Row(children: [
        ivImg(b['imageUrl'] as String?, size: 44),
        const SizedBox(width: 12),
        Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(b['productName'] as String? ?? '-',
              style: ts(13, w: FontWeight.w700, color: kText)),
          if (made != null) ...[
            const SizedBox(height: 2),
            Text('Baked ${fmtDay(made)}',
                style: ts(11, color: kSubtext)),
          ],
        ])),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('$qty pcs',
              style: ts(13, w: FontWeight.w800, color: kText)),
          const SizedBox(height: 4),
          ivChip(expText(exp), expBg(st), expFg(st)),
        ]),
      ]));
  }

  Widget _batchesTab() {
    if (loadB) return const Center(
        child: CircularProgressIndicator(color: kPrimary));
    if (batches.isEmpty) return ivEmpty(Icons.layers_outlined,
        'No batches yet', 'Add batches from Stock tab');
    return RefreshIndicator(color: kPrimary, onRefresh: fetchBatches,
      child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 130),
          itemCount: batches.length,
          itemBuilder: (_, i) => _batchCard(batches[i])));
  }

  Widget _batchCard(Map<String, dynamic> b) {
    final exp       = b['expiryDate'] as DateTime?;
    final made      = b['dateMade']   as DateTime?;
    final st        = expStatus(exp);
    final qty       = b['quantity']   as int? ?? 0;
    final isExpired = st == ExpStatus.expired;
    return Opacity(opacity: isExpired ? 0.6 : 1.0,
      child: ivCard(
        border: st == ExpStatus.expired ? kRed.withOpacity(0.2)
            : st == ExpStatus.soon ? kOrange.withOpacity(0.2) : null,
        child: Row(children: [
          Container(width: 46, height: 46,
            decoration: BoxDecoration(
                color: isExpired
                    ? const Color(0xFFF0F1F3) : kBlueBg,
                borderRadius: BorderRadius.circular(12)),
            child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
              Text(made != null ? mo[made.month] : '-',
                  style: ts(9, w: FontWeight.w700,
                      color: isExpired ? kSubtext : kBlue)),
              Text(made != null ? '${made.day}' : '-',
                  style: ts(16, w: FontWeight.w800,
                      color: isExpired ? kSubtext : kPrimary)),
            ])),
          const SizedBox(width: 12),
          Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Row(children: [
              Expanded(child: Text(
                  b['productName'] as String? ?? '-',
                  style: ts(13, w: FontWeight.w700, color: kText),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis)),
              if (isExpired) ...[
                const SizedBox(width: 6),
                ivChip('EXPIRED', kRedBg, kRed),
              ],
            ]),
            if (made != null) ...[
              const SizedBox(height: 2),
              Text('Made ${fmtDay(made)}',
                  style: ts(11, color: kSubtext)),
            ],
          ])),
          Column(crossAxisAlignment: CrossAxisAlignment.end,
              children: [
            Text('$qty pcs',
                style: ts(13, w: FontWeight.w800, color: kText)),
            const SizedBox(height: 4),
            ivChip(expText(exp), expBg(st), expFg(st)),
          ]),
        ])));
  }

  Widget _logTab() {
    if (loadL) return const Center(
        child: CircularProgressIndicator(color: kPrimary));
    if (log.isEmpty) return ivEmpty(Icons.history_outlined,
        'No adjustments yet', 'Stock changes will appear here');
    return RefreshIndicator(color: kPrimary, onRefresh: fetchLog,
      child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 130),
          itemCount: log.length,
          itemBuilder: (_, i) => _logRow(log[i])));
  }

  Widget _logRow(ProdAdj a) {
    final isAdd = a.qtyChange > 0;
    final fg = isAdd ? kGreen : kRed;
    final bg = isAdd ? kGreenBg : kRedBg;
    return ivCard(onTap: () => showLogDetail(a),
      child: Row(children: [
        Container(width: 38, height: 38,
          decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
          child: Icon(
              isAdd ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded,
              color: fg, size: 17)),
        const SizedBox(width: 12),
        Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(a.productName,
              style: ts(13, w: FontWeight.w700, color: kText)),
          const SizedBox(height: 3),
          Row(children: [
            ivChip(reasonLabel(a.reason), kBlueBg, kBlue),
            const SizedBox(width: 6),
            Flexible(child: Text(a.performedBy,
                style: ts(10, color: kSubtext),
                overflow: TextOverflow.ellipsis)),
          ]),
          if (a.notes != null && a.notes!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(a.notes!, style: ts(11, color: kSubtext),
                maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
        ])),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text('${isAdd ? '+' : ''}${fmtQty(a.qtyChange)}',
              style: ts(15, w: FontWeight.w800, color: fg)),
          const SizedBox(height: 2),
          Text(fmtDateTime(a.createdAt),
              style: ts(9, color: kSubtext)),
        ]),
      ]));
  }
}