import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'inventory.dart';

class InventoryMaterialView extends StatefulWidget {
  const InventoryMaterialView({super.key});
  static final List<Map<String, Object>> tabItems = [
    {'icon': Icons.inventory_2_outlined,     'label': 'Stock'},
    {'icon': Icons.event_available_outlined, 'label': 'Expiry'},
    {'icon': Icons.shopping_cart_outlined,   'label': 'Purchases'},
    {'icon': Icons.history_outlined,         'label': 'Log'},
  ];

  @override State<InventoryMaterialView> createState() =>
      InventoryMaterialViewState();
}

class InventoryMaterialViewState extends State<InventoryMaterialView>
    with AutomaticKeepAliveClientMixin, SingleTickerProviderStateMixin {
  @override bool get wantKeepAlive => true;

  late TabController tabCtrl;
  final _sb = Supabase.instance.client;

  List<Map<String, dynamic>> materials = [];
  List<Map<String, dynamic>> purchases = [];
  List<MatAdj>               log       = [];
  bool loadM = true, loadP = true, loadL = true;

  static final deductTypes = [
    {'value': 'usage',      'label': 'Used in baking'},
    {'value': 'damaged',    'label': 'Damaged'},
    {'value': 'expired',    'label': 'Expired'},
    {'value': 'correction', 'label': 'Correction'},
  ];
  static final addTypes = [
    {'value': 'purchase',   'label': 'Purchase'},
    {'value': 'correction', 'label': 'Correction'},
  ];

  @override
  void initState() {
    super.initState();
    tabCtrl = TabController(length: 4, vsync: this);
    tabCtrl.addListener(() => setState(() {}));
    fetchAll();
  }

  @override void dispose() { tabCtrl.dispose(); super.dispose(); }

  // ── Fetch all — materials first, then purchases & log ─────────────────────
  Future<void> fetchAll() async {
    await fetchMaterials();
    await Future.wait([fetchPurchases(), fetchLog()]);
  }

  // ── Fetch materials ───────────────────────────────────────────────────────
  Future<void> fetchMaterials() async {
  print('🔵 fetchMaterials CALLED'); // <-- ADD THIS
  setState(() => loadM = true);
  print('Current user: ${_sb.auth.currentUser?.id}'); // <-- ADD THIS
  try {
    final rows = List<Map<String, dynamic>>.from(
       await _sb.from('raw_materials')
        .select('id, name, sku, unit, stock_qty, low_stock_level, '
             'is_low_stock, is_active, owner_id')
          .eq('is_active', true)
          .eq('owner_id', _sb.auth.currentUser!.id)
          .order('name'));
    print('🟡 ROWS RETURNED: ${rows.length}'); // <-- ADD THIS
    for (final r in rows) {
      print('  name=${r['name']} | sku=${r['sku']}');
    }

    setState(() {
      materials = rows.map((r) => <String, dynamic>{
        'id':              r['id'],
        'name':            r['name'] as String? ?? '-',
        'sku':             r['sku']  as String? ?? '-',
        'unit':            r['unit'] as String? ?? 'pcs',
        'stock_qty':       ((r['stock_qty']      ?? 0) as num).toDouble(),
        'low_stock_level': ((r['low_stock_level'] ?? 0) as num).toDouble(),
        'isLow':           r['is_low_stock'] == true,
        'isOut':           ((r['stock_qty'] ?? 0) as num).toDouble() == 0,
      }).toList();
      loadM = false;
    });
    print('✅ materials list length: ${materials.length}'); // <-- ADD THIS
  } catch (e) {
    print('❌ fetchMaterials error: $e'); // <-- ADD THIS
    setState(() => loadM = false);
  }
}
  // ── Fetch purchases — only owner's materials ──────────────────────────────
  Future<void> fetchPurchases() async {
    setState(() => loadP = true);
    try {
      final ownerMaterialIds =
          materials.map((m) => m['id'] as String).toList();
      if (ownerMaterialIds.isEmpty) {
        setState(() { purchases = []; loadP = false; });
        return;
      }
      final rows = List<Map<String, dynamic>>.from(
        await _sb.from('raw_material')
            .select('id, raw_material_id, qty, unit_cost, total_cost, '
                'purchased_at, expiry_date, date_delivered, notes, '
                'raw_materials(name, unit), suppliers(name)')
            .inFilter('raw_material_id', ownerMaterialIds)
            .order('purchased_at', ascending: false)
            .limit(150));
      setState(() {
        purchases = rows.map((r) => <String, dynamic>{
          'id':            r['id'],
          'materialId':    r['raw_material_id'],
          'materialName':  r['raw_materials']?['name'] as String? ?? '-',
          'unit':          r['raw_materials']?['unit'] as String? ?? '',
          'supplierName':  r['suppliers']?['name']     as String? ?? '-',
          'qty':           ((r['qty']        ?? 0) as num).toDouble(),
          'unitCost':      ((r['unit_cost']  ?? 0) as num).toDouble(),
          'totalCost':     ((r['total_cost'] ?? 0) as num).toDouble(),
          'purchasedAt':   r['purchased_at']   != null
              ? DateTime.tryParse(r['purchased_at'].toString())   : null,
          'expiryDate':    r['expiry_date']    != null
              ? DateTime.tryParse(r['expiry_date'].toString())    : null,
          'dateDelivered': r['date_delivered'] != null
              ? DateTime.tryParse(r['date_delivered'].toString()) : null,
          'notes':         r['notes'],
        }).toList();
        loadP = false;
      });
    } catch (e) {
      debugPrint('fetchPurchases error: $e');
      setState(() => loadP = false);
    }
  }

  // ── Fetch log — only owner's materials ────────────────────────────────────
  Future<void> fetchLog() async {
    setState(() => loadL = true);
    try {
      final ownerMaterialIds =
          materials.map((m) => m['id'] as String).toList();
      if (ownerMaterialIds.isEmpty) {
        setState(() { log = []; loadL = false; });
        return;
      }
      final rows = List<Map<String, dynamic>>.from(
        await _sb.from('material_stock_movements')
            .select('*, raw_materials(name), profiles(full_name)')
            .inFilter('raw_material_id', ownerMaterialIds)
            .order('created_at', ascending: false)
            .limit(150));
      setState(() {
        log = rows.map(MatAdj.from).toList();
        loadL = false;
      });
    } catch (e) {
      debugPrint('fetchLog error: $e');
      setState(() => loadL = false);
    }
  }

  // ── Helper: get SKU from material name ────────────────────────────────────
  String _sku(String materialName) {
    try {
      final mat = materials.firstWhere(
          (m) => (m['name'] as String? ?? '') == materialName,
          orElse: () => <String, dynamic>{});
      return mat['sku'] as String? ?? '-';
    } catch (_) { return '-'; }
  }

  Future<void> saveAdj({
    required String materialId,
    required String materialName,
    required double qtyChange,
    required String movementType,
    String? notes,
  }) async {
    try {
      await _sb.from('material_stock_movements').insert({
        'raw_material_id': materialId,
        'performed_by':    _sb.auth.currentUser!.id,
        'movement_type':   movementType,
        'qty_change':      qtyChange,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
      });
      await fetchAll();
      if (mounted) _snack('Material stock updated');
    } catch (e) {
      if (mounted) _snack('Failed: $e', isError: true);
    }
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: ts(13)),
      backgroundColor: isError ? kRed : kGreen,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12)));
  }

  // ── Export CSV ────────────────────────────────────────────────────────────
  List<List<dynamic>> buildCsvRows() {
    return [
      // ── STOCK
      ['RAW MATERIAL STOCK'],
      ['SKU', 'Material', 'Unit', 'Qty', 'Status',
         'Reorder Level'],
      ...materials.map((m) => [
        csvSafe(m['sku']  as String? ?? '-'),
        csvSafe(m['name'] as String? ?? '-'),
        m['unit'] as String? ?? 'pcs',
        fmtQty(m['stock_qty'] as double? ?? 0),
        (m['isOut'] as bool? ?? false)
            ? 'Out of Stock'
            : (m['isLow'] as bool? ?? false) ? 'Low Stock' : 'In Stock',
        fmtQty(m['low_stock_level'] as double? ?? 0),
      ]),
      [],
      // ── EXPIRY
      ['EXPIRY MONITOR'],
      ['SKU', 'Material', 'Supplier', 'Qty',
        'Purchased', 'Expiry Date', 'Status'],
      ...purchases.where((p) => p['expiryDate'] != null).map((p) {
        final exp = p['expiryDate'] as DateTime?;
        final st  = expStatus(exp);
        final matName = p['materialName'] as String? ?? '-';
        return [
          _sku(matName),
          csvSafe(matName),
          csvSafe(p['supplierName'] as String? ?? '-'),
          '${fmtQty(p['qty'] as double? ?? 0)} ${p['unit'] ?? ''}',
          p['purchasedAt'] != null
              ? fmtDay(p['purchasedAt'] as DateTime) : '-',
          exp != null ? fmtDay(exp) : '-',
          st == ExpStatus.expired ? 'EXPIRED'
              : st == ExpStatus.soon ? 'Expiring Soon' : 'Fresh',
        ];
      }),
      [],
      // ── PURCHASES
      ['PURCHASE HISTORY'],
      ['SKU', 'Material', 'Supplier', 'Qty',
        'Unit Cost (PHP)', 'Total (PHP)', 'Purchased', 'Expiry'],
      ...purchases.map((p) {
        final matName = p['materialName'] as String? ?? '-';
        return [
          _sku(matName),
          csvSafe(matName),
          csvSafe(p['supplierName'] as String? ?? '-'),
          '${fmtQty(p['qty'] as double? ?? 0)} ${p['unit'] ?? ''}',
          ((p['unitCost']  as double?) ?? 0.0).toStringAsFixed(2),
          ((p['totalCost'] as double?) ?? 0.0).toStringAsFixed(2),
          p['purchasedAt'] != null
              ? fmtDay(p['purchasedAt'] as DateTime) : '-',
          p['expiryDate']  != null
              ? fmtDay(p['expiryDate']  as DateTime) : '-',
        ];
      }),
      [],
      // ── LOG
      ['STOCK MOVEMENT LOG'],
      ['SKU', 'Material', 'Movement Type', 'Change', 'By', 'Date'],
      ...log.map((a) => [
        _sku(a.materialName),
        csvSafe(a.materialName),
        a.movementType,
        '${a.qtyChange > 0 ? '+' : ''}${fmtQty(a.qtyChange)}',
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
        pw.Text('Raw Materials Inventory Report',
            style: pw.TextStyle(
                fontSize: 18, fontWeight: pw.FontWeight.bold)),
        pw.Text('Generated: ${fmtDay(DateTime.now())}',
            style: const pw.TextStyle(
                fontSize: 10, color: PdfColors.grey600)),
        pw.SizedBox(height: 6),
        pw.Divider(),
      ]),
      build: (_) => [
        // ── Stock
        pw.Text('RAW MATERIAL STOCK',
            style: sectionStyle(PdfColors.green900)),
        pw.SizedBox(height: 6),
        pdfTable(
          headers: ['SKU', 'Material', 'Unit', 'Qty',
            'Status','Reorder Level'],
          data: materials.map((m) => [
            m['sku']  as String? ?? '-',
            m['name'] as String? ?? '-',
            m['unit'] as String? ?? 'pcs',
            fmtQty(m['stock_qty']       as double? ?? 0),
            (m['isOut'] as bool? ?? false)
                ? 'Out of Stock'
                : (m['isLow'] as bool? ?? false)
                    ? 'Low Stock' : 'In Stock',
            fmtQty(m['low_stock_level'] as double? ?? 0),
          ]).toList(),
          headerColor: PdfColors.green900,
        ),
        pw.SizedBox(height: 16),

        // ── Expiry
        pw.Text('EXPIRY MONITOR',
            style: sectionStyle(PdfColors.orange900)),
        pw.SizedBox(height: 6),
        pdfTable(
          headers: ['SKU', 'Material', 'Supplier',
            'Qty', 'Purchased', 'Expiry', 'Status'],
          data: purchases
              .where((p) => p['expiryDate'] != null)
              .map((p) {
            final exp     = p['expiryDate'] as DateTime?;
            final st      = expStatus(exp);
            final matName = p['materialName'] as String? ?? '-';
            return [
              _sku(matName),
              matName,
              p['supplierName'] as String? ?? '-',
              '${fmtQty(p['qty'] as double? ?? 0)} ${p['unit'] ?? ''}',
              p['purchasedAt'] != null
                  ? fmtDay(p['purchasedAt'] as DateTime) : '-',
              exp != null ? fmtDay(exp) : '-',
              st == ExpStatus.expired ? 'EXPIRED'
                  : st == ExpStatus.soon ? 'Expiring Soon' : 'Fresh',
            ];
          }).toList(),
          headerColor: PdfColors.orange900,
        ),
        pw.SizedBox(height: 16),

        // ── Purchases
        pw.Text('PURCHASE HISTORY',
            style: sectionStyle(PdfColors.blue900)),
        pw.SizedBox(height: 6),
        pdfTable(
          headers: ['SKU', 'Material', 'Supplier', 'Qty',
            'Unit Cost (PHP)', 'Total (PHP)', 'Purchased', 'Expiry'],
          data: purchases.map((p) {
            final matName = p['materialName'] as String? ?? '-';
            return [
              _sku(matName),
              matName,
              p['supplierName'] as String? ?? '-',
              '${fmtQty(p['qty'] as double? ?? 0)} ${p['unit'] ?? ''}',
              ((p['unitCost']  as double?) ?? 0.0).toStringAsFixed(2),
              ((p['totalCost'] as double?) ?? 0.0).toStringAsFixed(2),
              p['purchasedAt'] != null
                  ? fmtDay(p['purchasedAt'] as DateTime) : '-',
              p['expiryDate']  != null
                  ? fmtDay(p['expiryDate']  as DateTime) : '-',
            ];
          }).toList(),
          headerColor: PdfColors.blue900,
        ),
        pw.SizedBox(height: 16),

        // ── Log
        pw.Text('STOCK MOVEMENT LOG',
            style: sectionStyle(PdfColors.purple900)),
        pw.SizedBox(height: 6),
        pdfTable(
          headers: ['SKU', 'Material', 'Movement Type',
            'Change', 'By', 'Date'],
          data: log.map((a) => [
            _sku(a.materialName),
            a.materialName,
            a.movementType,
            '${a.qtyChange > 0 ? '+' : ''}${fmtQty(a.qtyChange)}',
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
  void showAdjustDialog(Map<String, dynamic> m) {
    final qtyC   = TextEditingController();
    final notesC = TextEditingController();
    bool isAdd = false, saving = false;
    String movType = 'usage';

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
                  decoration: BoxDecoration(
                      color: const Color(0xFFE8F5E9),
                      borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.science_outlined,
                      color: kGreen, size: 20)),
                const SizedBox(width: 12),
                Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('Adjust Material',
                      style: ts(16, w: FontWeight.w700, color: kText)),
                  Text(m['name'] as String? ?? '-',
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
                      colors: [Color(0xFF1B7E4B), Color(0xFF2E7D32)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(12)),
                child: Column(children: [
                  Text('Current Stock',
                      style: ts(11, color: Colors.white60)),
                  Text(
                      '${fmtQty(m['stock_qty'] as double? ?? 0)} '
                      '${m['unit'] ?? ''}',
                      style: ts(24, w: FontWeight.w800,
                          color: Colors.white)),
                ])),
              const SizedBox(height: 14),
              ivAdjToggle(isAdd, (v) => setS(() {
                isAdd   = v;
                movType = v ? 'purchase' : 'usage';
              })),
              const SizedBox(height: 12),
              Text('Type',
                  style: ts(12, w: FontWeight.w600, color: kSubtext)),
              const SizedBox(height: 6),
              ivReasonDropdown(movType,
                  isAdd ? addTypes : deductTypes,
                  (v) => setS(() => movType = v!)),
              const SizedBox(height: 12),
              Text('Quantity (${m['unit'] ?? ''})',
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
                  decoration: ivDeco('e.g. Used for 100 pandesal')),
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
                  materialId:   m['id']   as String,
                  materialName: m['name'] as String? ?? '-',
                  qtyChange:    isAdd ? qty : -qty,
                  movementType: movType,
                  notes:        notesC.text.trim(),
                );
              }, () => Navigator.pop(ctx)),
            ])))));
  }

  void showLogDetail(MatAdj a) {
    showDialog<void>(context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16)),
        title: Text('Movement Detail',
            style: ts(15, w: FontWeight.w700, color: kText)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          ivDetailRow('SKU',      _sku(a.materialName)),
          ivDetailRow('Material', a.materialName),
          ivDetailRow('Type',     a.movementType),
          ivDetailRow('Change',
              '${a.qtyChange > 0 ? '+' : ''}${fmtQty(a.qtyChange)}'),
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
          _purchasesTab(),
          _logTab(),
        ]);
  }

  Widget _stockTab() {
    if (loadM) return const Center(
        child: CircularProgressIndicator(color: kGreen));
    if (materials.isEmpty) return ivEmpty(Icons.science_outlined,
        'No raw materials', 'Add materials first');
    final sorted = [...materials]..sort((a, b) {
      int r(Map m) =>
          (m['isOut'] as bool? ?? false) ? 0
          : (m['isLow'] as bool? ?? false) ? 1 : 2;
      return r(a).compareTo(r(b));
    });
    return RefreshIndicator(color: kGreen, onRefresh: fetchMaterials,
      child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 130),
          itemCount: sorted.length,
          itemBuilder: (_, i) => _stockCard(sorted[i])));
  }

  Widget _stockCard(Map<String, dynamic> m) {
    final isOut = m['isOut'] as bool? ?? false;
    final isLow = m['isLow'] as bool? ?? false;
    final qty   = m['stock_qty'] as double? ?? 0;
    final sfg   = isOut ? kRed    : isLow ? kOrange   : kGreen;
    final sbg   = isOut ? kRedBg  : isLow ? kOrangeBg : kGreenBg;
    final slbl  = isOut ? 'Out of Stock'
        : isLow ? 'Low Stock' : 'In Stock';
    return ivCard(
      border: isOut || isLow ? sfg.withOpacity(0.2) : null,
      child: Row(children: [
        Container(width: 52, height: 52,
          decoration: BoxDecoration(
              color: const Color(0xFFE8F5E9),
              borderRadius: BorderRadius.circular(12)),
          child: const Icon(Icons.science_outlined,
              color: kGreen, size: 24)),
        const SizedBox(width: 12),
        Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(m['name'] as String? ?? '-',
                style: ts(13, w: FontWeight.w700, color: kText))),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                  color: kBlueBg,
                  borderRadius: BorderRadius.circular(6)),
              child: Text(m['sku'] as String? ?? '-',
                  style: ts(9, w: FontWeight.w600, color: kBlue))),
          ]),
          const SizedBox(height: 2),
          Text('${fmtQty(qty)} ${m['unit'] ?? ''}',
            style: ts(11, color: kSubtext)),
          const SizedBox(height: 7),
          Wrap(spacing: 5, runSpacing: 4, children: [
            ivChip(slbl, sbg, sfg),
            ivChip('${fmtQty(qty)} ${m['unit'] ?? ''}',
                const Color(0xFFE8F5E9), kGreen),
          ]),
        ])),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () => showAdjustDialog(m),
          behavior: HitTestBehavior.opaque,
          child: Container(width: 36, height: 36,
            decoration: BoxDecoration(
                color: const Color(0xFFE8F5E9),
                borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.tune_rounded,
                color: kGreen, size: 18))),
      ]));
  }

  Widget _expiryTab() {
    if (loadP) return const Center(
        child: CircularProgressIndicator(color: kGreen));
    final withExp =
        purchases.where((p) => p['expiryDate'] != null).toList();
    final expired = withExp.where((p) =>
        expStatus(p['expiryDate'] as DateTime?) ==
            ExpStatus.expired).toList();
    final soon = withExp.where((p) =>
        expStatus(p['expiryDate'] as DateTime?) ==
            ExpStatus.soon).toList();
    final fresh = withExp.where((p) =>
        expStatus(p['expiryDate'] as DateTime?) ==
            ExpStatus.fresh).toList();
    if (withExp.isEmpty)
      return ivEmpty(Icons.event_available_outlined,
          'No expiry dates set',
          'Add expiry dates when recording purchases');
    return RefreshIndicator(color: kGreen, onRefresh: fetchPurchases,
      child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 130),
          children: [
        if (expired.isNotEmpty) ...[
          ivSectionHeader('', 'Throw Out Now', expired.length, kRed),
          ...expired.map(_expiryCard),
          const SizedBox(height: 4),
        ],
        if (soon.isNotEmpty) ...[
          ivSectionHeader('', 'Use These First', soon.length, kOrange),
          ...soon.map(_expiryCard),
          const SizedBox(height: 4),
        ],
        if (fresh.isNotEmpty) ...[
          ivSectionHeader('', 'Still Good', fresh.length, kGreen),
          ...fresh.map(_expiryCard),
        ],
      ]));
  }

  Widget _expiryCard(Map<String, dynamic> p) {
    final exp       = p['expiryDate']  as DateTime?;
    final purchased = p['purchasedAt'] as DateTime?;
    final st        = expStatus(exp);
    return ivCard(border: expFg(st).withOpacity(0.2),
      child: Row(children: [
        Container(width: 44, height: 44,
          decoration: BoxDecoration(
              color: const Color(0xFFE8F5E9),
              borderRadius: BorderRadius.circular(10)),
          child: const Icon(Icons.science_outlined,
              color: kGreen, size: 20)),
        const SizedBox(width: 12),
        Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(p['materialName'] as String? ?? '-',
              style: ts(13, w: FontWeight.w700, color: kText)),
          const SizedBox(height: 2),
          Text('From: ${p['supplierName'] ?? '-'}',
              style: ts(11, color: kSubtext)),
          if (purchased != null)
            Text('Purchased: ${fmtDay(purchased)}',
                style: ts(11, color: kSubtext)),
        ])),
        Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Text(
              '${fmtQty(p['qty'] as double? ?? 0)} ${p['unit'] ?? ''}',
              style: ts(13, w: FontWeight.w800, color: kText)),
          const SizedBox(height: 4),
          ivChip(expText(exp), expBg(st), expFg(st)),
        ]),
      ]));
  }

  Widget _purchasesTab() {
    if (loadP) return const Center(
        child: CircularProgressIndicator(color: kGreen));
    if (purchases.isEmpty) return ivEmpty(
        Icons.shopping_cart_outlined,
        'No purchases yet',
        'Record material purchases from Suppliers');
    return RefreshIndicator(color: kGreen, onRefresh: fetchPurchases,
      child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 130),
          itemCount: purchases.length,
          itemBuilder: (_, i) => _purchaseCard(purchases[i])));
  }

  Widget _purchaseCard(Map<String, dynamic> p) {
    final purchased = p['purchasedAt'] as DateTime?;
    final exp       = p['expiryDate']  as DateTime?;
    final st        = expStatus(exp);
    return ivCard(
      border: exp != null ? expFg(st).withOpacity(0.15) : null,
      child: Row(children: [
        Container(width: 46, height: 46,
          decoration: BoxDecoration(
              color: const Color(0xFFE8F5E9),
              borderRadius: BorderRadius.circular(12)),
          child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
            Text(purchased != null ? mo[purchased.month] : '-',
                style: ts(9, w: FontWeight.w700, color: kGreen)),
            Text(purchased != null ? '${purchased.day}' : '-',
                style: ts(16, w: FontWeight.w800, color: kGreen)),
          ])),
        const SizedBox(width: 12),
        Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(p['materialName'] as String? ?? '-',
              style: ts(13, w: FontWeight.w700, color: kText),
              maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 2),
          Text('${fmtQty(p['qty'] as double? ?? 0)} '
              '${p['unit'] ?? ''} · ${p['supplierName'] ?? '-'}',
              style: ts(11, color: kSubtext)),
          const SizedBox(height: 5),
          Wrap(spacing: 5, runSpacing: 3, children: [
            ivChip(
                'PHP ${((p['totalCost'] as double?) ?? 0.0)
                    .toStringAsFixed(2)}',
                kBlueBg, kBlue),
            if (exp != null)
              ivChip(expText(exp), expBg(st), expFg(st)),
          ]),
        ])),
      ]));
  }

  Widget _logTab() {
    if (loadL) return const Center(
        child: CircularProgressIndicator(color: kGreen));
    if (log.isEmpty) return ivEmpty(Icons.history_outlined,
        'No movements yet',
        'Material stock changes will appear here');
    return RefreshIndicator(color: kGreen, onRefresh: fetchLog,
      child: ListView.builder(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 130),
          itemCount: log.length,
          itemBuilder: (_, i) => _logRow(log[i])));
  }

  Widget _logRow(MatAdj a) {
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
          Row(children: [
            Expanded(child: Text(a.materialName,
                style: ts(13, w: FontWeight.w700, color: kText))),
            Container(
              padding: const EdgeInsets.symmetric(
                  horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                  color: kBlueBg,
                  borderRadius: BorderRadius.circular(6)),
              child: Text(_sku(a.materialName),
                  style: ts(9, w: FontWeight.w600, color: kBlue))),
          ]),
          const SizedBox(height: 3),
          Row(children: [
            ivChip(a.movementType, kBlueBg, kBlue),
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