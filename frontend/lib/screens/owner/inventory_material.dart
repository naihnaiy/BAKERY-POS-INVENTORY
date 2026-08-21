import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'owner_inventory.dart';
import 'inventory_helper.dart';

const _kAccent   = Color(0xFF4A90D9);

class InventoryMaterialView extends StatefulWidget {
  const InventoryMaterialView({super.key});
  static final List<Map<String, Object>> tabItems = [
    {'icon': Icons.inventory_2_outlined,     'label': 'Stock'},
    {'icon': Icons.event_available_outlined, 'label': 'Shelf Life'},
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
  List<MatAdj>               log       = [];
  bool loadM = true, loadL = true;


  String _searchQuery    = '';
  String _statusFilter   = 'All status';
  String _categoryFilter = 'All categories';

  LogDateFilter _logDateFilter = LogDateFilter.thisMonth;
  DateTime?     _logCustomStart;
  DateTime?     _logCustomEnd;

  static final deductTypes = [
    {'value': 'consumed',   'label': 'Used in baking'},
    {'value': 'damaged',    'label': 'Damaged'},
    {'value': 'expired',    'label': 'Expired'},
    {'value': 'adjustment', 'label': 'Correction'},
  ];
  static final addTypes = [
    {'value': 'purchase',   'label': 'Purchase'},
    {'value': 'adjustment', 'label': 'Correction'},
  ];

  @override
  void initState() {
    super.initState();
    tabCtrl = TabController(length: 3, vsync: this);
    tabCtrl.addListener(() => setState(() {}));
    fetchAll();
  }

  @override void dispose() { tabCtrl.dispose(); super.dispose(); }

  Future<void> fetchAll() async {
    await fetchMaterials();
    await fetchLog();
  }

  Future<void> fetchMaterials() async {
    setState(() => loadM = true);
    try {
      final rows = List<Map<String, dynamic>>.from(
       await _sb.from('raw_materials')
          .select('id, name, unit, stock_qty, low_stock_level, '
              'is_low_stock, is_active, owner_id, expiry_date, '
              'material_categories(name)')
            .eq('is_active', true)
            .eq('owner_id', _sb.auth.currentUser!.id)
            .order('name'));
      if (!mounted) return; 
      setState(() {
        materials = rows.map((r) => <String, dynamic>{
          'id':              r['id'],
          'name':            r['name'] as String? ?? '-',
          'unit':            r['unit'] as String? ?? 'pcs',
          'category':        r['material_categories']?['name'] as String? ?? 'Uncategorized',
          'stock_qty':       ((r['stock_qty']      ?? 0) as num).toDouble(),
          'low_stock_level': ((r['low_stock_level'] ?? 0) as num).toDouble(),
          'isLow':           r['is_low_stock'] == true,
          'isOut':           ((r['stock_qty'] ?? 0) as num).toDouble() == 0,
          'expiryDate': r['expiry_date'] != null
              ? DateTime.tryParse(r['expiry_date'].toString()) : null,
        }).toList();
        loadM = false;
      });
    } catch (e) {
      debugPrint('fetchMaterials error: $e');
      setState(() => loadM = false);
    }
  }

  Future<void> fetchLog() async {
    setState(() => loadL = true);
    try {
      final ownerMaterialIds = materials.map((m) => m['id'] as String).toList();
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
      if (!mounted) return; 
      setState(() {
        log = rows.map(MatAdj.from).toList();
        loadL = false;
      });
    } catch (e) {
      debugPrint('fetchLog error: $e');
      setState(() => loadL = false);
    }
  }

  // ── Filter helpers ────────────────────────────────────────────────────────
  List<Map<String, dynamic>> _filteredMaterials() {
    return materials.where((m) {
      final name     = (m['name']     as String? ?? '').toLowerCase();
      final category = (m['category'] as String? ?? '');
      final isOut    = m['isOut'] as bool? ?? false;
      final isLow    = m['isLow'] as bool? ?? false;
      final matchSearch = _searchQuery.isEmpty ||
          name.contains(_searchQuery.toLowerCase());
      final matchStatus = _statusFilter == 'All status'      ||
          (_statusFilter == 'Out of Stock' && isOut)          ||
          (_statusFilter == 'Low Stock'    && isLow)          ||
          (_statusFilter == 'In Stock'     && !isOut && !isLow);
      final matchCat = _categoryFilter == 'All categories' ||
          category == _categoryFilter;
      return matchSearch && matchStatus && matchCat;
    }).toList();
  }

  List<String> _categories() {
    final cats = materials
        .map((m) => m['category'] as String? ?? 'Uncategorized')
        .toSet().toList()..sort();
    return ['All categories', ...cats];
  }

  List<MatAdj> _filterLog(
    List<MatAdj> log, {DateTime? start, DateTime? end}
    ) {
      if (start == null || end == null) return log;
      final s = DateUtils.dateOnly(start);
      final e = DateUtils.dateOnly(end);
      return log.where((a) {
        final d = DateUtils.dateOnly(a.createdAt);
        return !d.isBefore(s) && !d.isAfter(e);
      }).toList();
    }
  // ── Save adjustment ───────────────────────────────────────────────────────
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
      debugPrint('saveAdj error: $e');
      if (mounted) _snack('Failed: $e', isError: true);
    }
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

  // ── Filter dropdown ───────────────────────────────────────────────────────
  Widget _filterDropdown({
    required String value,
    required List<String> items,
    required IconData icon,
    required ValueChanged<String?> onChanged,
  }) =>
      Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: kBorder)),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            value: value,
            dropdownColor: Colors.white,
            style: ts(12, color: kText),
            icon: const Icon(Icons.keyboard_arrow_down_rounded,
                color: kSubtext, size: 16),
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

  // ── Export CSV ────────────────────────────────────────────────────────────
  List<List<dynamic>> buildCsvRows({
  DateTime? logStart, DateTime? logEnd,
  }) {
    final filteredLog = _filterLog(log, start: logStart, end: logEnd);
    return [
      ['RAW MATERIAL STOCK'],
      ['Material', 'Category', 'Unit', 'Qty', 'Status', 'Reorder Level'],
      ...materials.map((m) => [
        csvSafe(m['name']     as String? ?? '-'),
        csvSafe(m['category'] as String? ?? '-'),
        m['unit'] as String? ?? 'pcs',
        fmtQty(m['stock_qty'] as double? ?? 0),
        (m['isOut'] as bool? ?? false)
            ? 'Out of Stock'
            : (m['isLow'] as bool? ?? false) ? 'Low Stock' : 'In Stock',
        fmtQty(m['low_stock_level'] as double? ?? 0),
      ]),
      [],
      ['SHELF LIFE MONITOR'],
      ['Material', 'Qty', 'Expiry Date', 'Status'],
      ...materials.where((p) => p['expiryDate'] != null).map((p) {
        final exp = p['expiryDate'] as DateTime?;
        final st  = expStatus(exp);
        return [
          csvSafe(p['name'] as String? ?? '-'),
          '${fmtQty(p['qty'] as double? ?? 0)} ${p['unit'] ?? ''}',
          exp != null ? fmtDay(exp) : '-',
          st == ExpStatus.expired ? 'EXPIRED'
              : st == ExpStatus.soon ? 'Expiring Soon' : 'Fresh',
        ];
      }),
      [],
      ['STOCK MOVEMENT LOG'],
      ['Material', 'Movement Type', 'Change', 'By', 'Date'],
      ...filteredLog.map((a) => [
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
 pw.Document buildPdf({
      DateTime? logStart, DateTime? logEnd,
    }) {
      final filteredLog = _filterLog(log, start: logStart, end: logEnd);
      final pdf = pw.Document();
    pw.TextStyle sectionStyle(PdfColor color) => pw.TextStyle(
        fontSize: 13, fontWeight: pw.FontWeight.bold, color: color);

    pw.Widget pdfTable({
      required List<String> headers,
      required List<List<String>> data,
      required PdfColor headerColor,
    }) =>
        pw.Table.fromTextArray(
          headers: headers, data: data,
          headerStyle: pw.TextStyle(
              fontWeight: pw.FontWeight.bold,
              color: PdfColors.white, fontSize: 8),
          headerDecoration: pw.BoxDecoration(color: headerColor),
          cellStyle: const pw.TextStyle(fontSize: 8),
          cellAlignment: pw.Alignment.centerLeft,
          headerAlignment: pw.Alignment.centerLeft,
          border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
          cellPadding: const pw.EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
        );

    pdf.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(28),
      header: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('Raw Materials Inventory Report',
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold)),
        pw.Text('Generated: ${fmtDay(DateTime.now())}',
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600)),
        pw.SizedBox(height: 6), pw.Divider(),
      ]),
      build: (_) => [
        pw.Text('RAW MATERIAL STOCK', style: sectionStyle(PdfColors.green900)),
        pw.SizedBox(height: 6),
        pdfTable(
          headers: ['Material', 'Category', 'Unit', 'Qty', 'Status', 'Reorder Level'],
          data: materials.map((m) => [
            m['name']     as String? ?? '-',
            m['category'] as String? ?? '-',
            m['unit']     as String? ?? 'pcs',
            fmtQty(m['stock_qty']       as double? ?? 0),
            (m['isOut'] as bool? ?? false) ? 'Out of Stock'
                : (m['isLow'] as bool? ?? false) ? 'Low Stock' : 'In Stock',
            fmtQty(m['low_stock_level'] as double? ?? 0),
          ]).toList(),
          headerColor: PdfColors.green900,
        ),
        pw.SizedBox(height: 16),
        pw.Text('SHELF LIFE MONITOR', style: sectionStyle(PdfColors.orange900)),
        pw.SizedBox(height: 6),
        pdfTable(
          headers: ['Material', 'Qty', 'Expiry', 'Status'],
          data: materials.where((p) => p['expiryDate'] != null).map((p) {
            final exp = p['expiryDate'] as DateTime?;
            final st  = expStatus(exp);
            return [
              p['name'] as String? ?? '-',
              '${fmtQty(p['qty'] as double? ?? 0)} ${p['unit'] ?? ''}',
              exp != null ? fmtDay(exp) : '-',
              st == ExpStatus.expired ? 'EXPIRED'
                  : st == ExpStatus.soon ? 'Expiring Soon' : 'Fresh',
            ];
          }).toList(),
          headerColor: PdfColors.orange900,
        ),
        pw.SizedBox(height: 16),
        pw.Text('STOCK MOVEMENT LOG', style: sectionStyle(PdfColors.purple900)),
        pw.SizedBox(height: 6),
        pdfTable(
          headers: ['Material', 'Movement Type', 'Change', 'By', 'Date'],
          data: filteredLog.map((a) => [
            a.materialName, a.movementType,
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
    String movType = 'consumed';

    showDialog<void>(context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Dialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          insetPadding: EdgeInsets.symmetric(horizontal: MediaQuery.of(context).size.width * 0.3, vertical: 100,),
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
                  child: const Icon(Icons.science_outlined, color: kGreen, size: 20)),
                const SizedBox(width: 12),
                Expanded(child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Adjust Material', style: ts(16, w: FontWeight.w700, color: kText)),
                  Text(m['name'] as String? ?? '-',
                      style: ts(12, color: kSubtext),
                      overflow: TextOverflow.ellipsis),
                ])),
              ]),
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                   gradient: LinearGradient(
                      colors: [_kAccent.withOpacity(0.85), _kAccent],
                      begin: Alignment.topLeft, end: Alignment.bottomRight),
                  borderRadius: BorderRadius.circular(12)),
                child: Column(children: [
                  Text('Current Stock', style: ts(11, color: Colors.white60)),
                  Text(
                      '${fmtQty(m['stock_qty'] as double? ?? 0)} ${m['unit'] ?? ''}',
                      style: ts(24, w: FontWeight.w800, color: Colors.white)),
                ])),
              const SizedBox(height: 14),
              // AFTER
              Row(children: [
                Expanded(child: GestureDetector(
                  onTap: () => setS(() { isAdd = false; movType = 'consumed'; }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: !isAdd ? kRedBg : Colors.white,
                      borderRadius: const BorderRadius.horizontal(left: Radius.circular(10)),
                      border: Border.all(color: !isAdd ? kRed : kBorder, width: 1.5),
                    ),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.remove_rounded, color: !isAdd ? kRed : kSubtext, size: 16),
                      const SizedBox(width: 6),
                      Text('Deduct', style: ts(13, w: FontWeight.w600,
                          color: !isAdd ? kRed : kSubtext)),
                    ]),
                  ),
                )),
                Expanded(child: GestureDetector(
                  onTap: () => setS(() { isAdd = true; movType = 'purchase'; }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: isAdd ? kGreenBg : Colors.white,
                      borderRadius: const BorderRadius.horizontal(right: Radius.circular(10)),
                      border: Border.all(color: isAdd ? kGreen : kBorder, width: 1.5),
                    ),
                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.add_rounded, color: isAdd ? kGreen : kSubtext, size: 16),
                      const SizedBox(width: 6),
                      Text('Add', style: ts(13, w: FontWeight.w600,
                          color: isAdd ? kGreen : kSubtext)),
                    ]),
                  ),
                )),
              ]),
              const SizedBox(height: 12),
              Text('Type', style: ts(12, w: FontWeight.w600, color: kSubtext)),
              const SizedBox(height: 6),
              KeyedSubtree(
                key: ValueKey(isAdd),
                child: ivReasonDropdown(
                  movType,
                  isAdd ? addTypes : deductTypes,
                  (v) => setS(() => movType = v!),
                ),
              ),
              const SizedBox(height: 12),
              Text('Quantity (${m['unit'] ?? ''})',
                  style: ts(12, w: FontWeight.w600, color: kSubtext)),
              const SizedBox(height: 6),
              TextField(
                  controller: qtyC,
                  style: ts(13, color: kText),
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: ivDeco('e.g. 5')),
              const SizedBox(height: 12),
              Text('Notes (optional)', style: ts(12, w: FontWeight.w600, color: kSubtext)),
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

  // ── Log Detail Dialog ─────────────────────────────────────────────────────
  void showLogDetail(MatAdj a) {
    showDialog<void>(context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Movement Detail', style: ts(15, w: FontWeight.w700, color: kText)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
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
                backgroundColor: kPrimary, foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            child: Text('Close', style: ts(13, w: FontWeight.w600))),
        ]));
  }

  void _confirmDisposeMaterial(Map<String, dynamic> m) {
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
          'Dispose "${m['name']}" (${fmtQty(m['stock_qty'] as double? ?? 0)} ${m['unit'] ?? ''})?\n\n'
          'This will deduct the remaining stock and log it.',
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
              await _disposeMaterial(m);
            },
          ),
        ],
      ),
    );
  }

  Future<void> _disposeMaterial(Map<String, dynamic> m) async {
    final qty = m['stock_qty'] as double? ?? 0;
    if (qty <= 0) {
      _snack('No stock to dispose', isError: true);
      return;
    }
    try {
      await saveAdj(
        materialId:   m['id'] as String,
        materialName: m['name'] as String? ?? '-',
        qtyChange:    -qty,
        movementType: 'expired',
        notes:        'Disposed — expired material',
      );
      _snack('Material marked as disposed');
    } catch (e) {
      _snack('Failed to dispose material', isError: true);
    }
  }
  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return TabBarView(controller: tabCtrl, children: [
      _stockTab(),
      _expiryTab(),
      _logTab(),
    ]);
  }

  // ── Stock tab ─────────────────────────────────────────────────────────────
  Widget _stockTab() {
    if (loadM) return const Center(child: CircularProgressIndicator(color: kGreen));
    if (materials.isEmpty) return ivEmpty(Icons.science_outlined,
        'No raw materials', 'Add materials first');

    final filtered = _filteredMaterials()..sort((a, b) {
      int r(Map m) => (m['isOut'] as bool? ?? false) ? 0
          : (m['isLow'] as bool? ?? false) ? 1 : 2;
      return r(a).compareTo(r(b));
    });

    final inStock  = materials.where((m) =>
        !(m['isOut'] as bool? ?? false) && !(m['isLow'] as bool? ?? false)).length;
    final lowStock = materials.where((m) =>  (m['isLow'] as bool? ?? false)).length;
    final outStock = materials.where((m) =>  (m['isOut'] as bool? ?? false)).length;

    return RefreshIndicator(
      color: kAccent,
      onRefresh: fetchMaterials,
      child: CustomScrollView(slivers: [
        SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Row(children: [
            _statCard('Total', '${materials.length}', 'materials', kBlue, kBlueBg),
            const SizedBox(width: 8),
            _statCard('In Stock', '$inStock', 'healthy', kGreen, kGreenBg),
            const SizedBox(width: 8),
            _statCard('Low Stock', '$lowStock', 'needs restock', kOrange, kOrangeBg),
            const SizedBox(width: 8),
            _statCard('Out', '$outStock', 'action needed', kRed, kRedBg),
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
                    hintText: 'Search materials...',
                    hintStyle: ts(13, color: kSubtext),
                    prefixIcon: const Icon(Icons.search_rounded, color: kSubtext, size: 18),
                    filled: true, fillColor: Colors.white,
                    contentPadding: EdgeInsets.zero,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: kBorder)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: kBorder)),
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
              items: _categories(),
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
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (_, i) => _stockCard(filtered[i]),
                    childCount: filtered.length,
                  ),
                ),
              ),
      ]),
    );
  }

  Widget _statCard(String label, String value, String sub, Color fg, Color bg) =>
      Expanded(child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: kBorder)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: ts(10, color: kSubtext)),
          const SizedBox(height: 4),
          Text(value, style: ts(22, w: FontWeight.w800, color: fg)),
          const SizedBox(height: 2),
          Text(sub, style: ts(9, color: kSubtext)),
        ]),
      ));

  Widget _stockCard(Map<String, dynamic> m) {
    final isOut = m['isOut'] as bool? ?? false;
    final isLow = m['isLow'] as bool? ?? false;
    final qty   = m['stock_qty'] as double? ?? 0;
    final sfg   = isOut ? kRed   : isLow ? kOrange   : kGreen;
    final sbg   = isOut ? kRedBg : isLow ? kOrangeBg : kGreenBg;
    final slbl  = isOut ? 'Out of Stock' : isLow ? 'Low Stock' : 'In Stock';
    return ivCard(
      border: isOut || isLow ? sfg.withOpacity(0.2) : null,
      child: Row(children: [
        Container(width: 52, height: 52,
          decoration: BoxDecoration(
              color: const Color(0xFFE8F5E9),
              borderRadius: BorderRadius.circular(12)),
          child: const Icon(Icons.science_outlined, color: kGreen, size: 24)),
        const SizedBox(width: 12),
        Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(m['name'] as String? ?? '-',
              style: ts(13, w: FontWeight.w700, color: kText)),
          const SizedBox(height: 2),
          Text(m['category'] as String? ?? '-', style: ts(11, color: kSubtext)),
          const SizedBox(height: 7),
          Row(children: [
            ivChip(slbl, sbg, sfg),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                  color: const Color(0xFFE8F5E9),
                  borderRadius: BorderRadius.circular(8)),
              child: Text(
                '${fmtQty(qty)} ${m['unit'] ?? ''}',
                style: ts(13, w: FontWeight.w800, color: kGreen),
              ),
            ),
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
            child: const Icon(Icons.tune_rounded, color: kGreen, size: 18))),
      ]));
  }

  // ── Expiry tab ────────────────────────────────────────────────────────────
  Widget _expiryTab() {
    if (loadM) return const Center(child: CircularProgressIndicator(color: kGreen));
    final withExp = materials.where((m) => m['expiryDate'] != null).toList();
    final expired = withExp.where((m) =>
        expStatus(m['expiryDate'] as DateTime?) == ExpStatus.expired).toList();
    final soon = withExp.where((m) =>
        expStatus(m['expiryDate'] as DateTime?) == ExpStatus.soon).toList();
    final fresh = withExp.where((m) =>
        expStatus(m['expiryDate'] as DateTime?) == ExpStatus.fresh).toList();
    if (withExp.isEmpty) return ivEmpty(Icons.event_available_outlined,
        'No expiry dates set', 'Add expiry dates to your materials');
    return RefreshIndicator(color: kGreen, onRefresh: fetchMaterials,
      child: ListView(padding: const EdgeInsets.fromLTRB(16, 14, 16, 24), children: [
        if (expired.isNotEmpty) ...[
          ivSectionHeader('', 'Throw Out Now', expired.length, kRed),
          ...expired.map(_expiryCard), const SizedBox(height: 4),
        ],
        if (soon.isNotEmpty) ...[
          ivSectionHeader('', 'Use These First', soon.length, kOrange),
          ...soon.map(_expiryCard), const SizedBox(height: 4),
        ],
        if (fresh.isNotEmpty) ...[
          ivSectionHeader('', 'Still Good', fresh.length, kGreen),
          ...fresh.map(_expiryCard),
        ],
      ]));
  }

  Widget _expiryCard(Map<String, dynamic> m) {
  final exp = m['expiryDate'] as DateTime?;
  final st  = expStatus(exp);
  final isExpired = st == ExpStatus.expired;

  return ivCard(border: expFg(st).withOpacity(0.2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(children: [
          Container(width: 44, height: 44,
            decoration: BoxDecoration(
                color: const Color(0xFFE8F5E9),
                borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.science_outlined, color: kGreen, size: 20)),
          const SizedBox(width: 12),
          Expanded(child: Column(
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m['name'] as String? ?? '-',
                style: ts(13, w: FontWeight.w700, color: kText)),
            const SizedBox(height: 2),
            Text(m['category'] as String? ?? '-', style: ts(11, color: kSubtext)),
          ])),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${fmtQty(m['stock_qty'] as double? ?? 0)} ${m['unit'] ?? ''}',
                style: ts(13, w: FontWeight.w800, color: kText)),
            const SizedBox(height: 4),
            ivChip(expText(exp), expBg(st), expFg(st)),
          ]),
        ]),
        if (isExpired) ...[
          const SizedBox(height: 10),
          const Divider(height: 1, color: Color(0xFFFFE0E0)),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            GestureDetector(
              onTap: () => _confirmDisposeMaterial(m),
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
    ));
}
  // ── Log tab ───────────────────────────────────────────────────────────────
  Widget _logTab() {
    if (loadL) return const Center(child: CircularProgressIndicator(color: kGreen));

    final now   = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    DateTime start;
    DateTime end = today;

    switch (_logDateFilter) {
      case LogDateFilter.today:
        start = today;
      case LogDateFilter.thisWeek:
        start = today.subtract(Duration(days: today.weekday - 1));
      case LogDateFilter.thisMonth:
        start = DateTime(now.year, now.month, 1);
      case LogDateFilter.threeMonths:
        start = DateTime(now.year, now.month - 2, 1);
      case LogDateFilter.custom:
        start = _logCustomStart ?? today;
        end   = _logCustomEnd   ?? today;
    }

    final filtered = log.where((a) {
      final d = DateTime(a.createdAt.year, a.createdAt.month, a.createdAt.day);
      return !d.isBefore(start) && !d.isAfter(end);
    }).toList();

    return RefreshIndicator(
      color: kAccent,
      onRefresh: fetchLog,
      child: CustomScrollView(slivers: [
        SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
          child: logDateFilterChips(
            selected:    _logDateFilter,
            customStart: _logCustomStart,
            customEnd:   _logCustomEnd,
            accentColor: kGreen,
            onChanged:   (f) => setState(() => _logDateFilter = f),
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
                border: Border.all(color: kBorder)),
            child: Row(children: [
              const Icon(Icons.history_outlined, size: 15, color: kSubtext),
              const SizedBox(width: 8),
              Expanded(child: Text(_logDateFilter.label,
                  style: ts(12, color: kSubtext))),
              Text('${filtered.length} entries',
                  style: ts(13, w: FontWeight.w700, color: kAccent)),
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
        _logDateFilter  = LogDateFilter.custom;
      });
    }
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
              isAdd ? Icons.arrow_upward_rounded : Icons.arrow_downward_rounded,
              color: fg, size: 17)),
        const SizedBox(width: 12),
        Expanded(child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(a.materialName, style: ts(13, w: FontWeight.w700, color: kText)),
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
          Text(fmtDateTime(a.createdAt), style: ts(9, color: kSubtext)),
        ]),
      ]));
  }
}