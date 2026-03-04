import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'nav_bar.dart';

const Color kPrimary = Color(0xFF355872);

final supabase = Supabase.instance.client;

// ─────────────────────────────────────────────────────────────────────────────
//  Model
// ─────────────────────────────────────────────────────────────────────────────

class StockAdjustment {
  final String id;
  final String productId;
  final String productName;
  final String reason;
  final double qtyChange;
  final String? notes;
  final DateTime createdAt;
  final String performedBy;

  const StockAdjustment({
    required this.id,
    required this.productId,
    required this.productName,
    required this.reason,
    required this.qtyChange,
    required this.createdAt,
    required this.performedBy,
    this.notes,
  });

  factory StockAdjustment.fromRow(Map<String, dynamic> r) => StockAdjustment(
        id: r['id'] as String,
        productId: r['product_id'] as String,
        productName: r['products']?['name'] as String? ?? '—',
        reason: r['reason'] as String? ?? 'other',
        qtyChange: ((r['qty_change'] ?? 0) as num).toDouble(),
        notes: r['notes'] as String?,
        createdAt: DateTime.tryParse(r['created_at'] as String? ?? '') ?? DateTime.now(),
        performedBy: r['profiles']?['full_name'] as String? ?? '—',
      );
}

// ─────────────────────────────────────────────────────────────────────────────
//  Screen
// ─────────────────────────────────────────────────────────────────────────────

class InventoryScreen extends StatefulWidget {
  final ValueChanged<int>? onNavTap;

  const InventoryScreen({super.key, this.onNavTap});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen>
    with SingleTickerProviderStateMixin {
  static const int _navIndex = 2;
  int _selectedIndex = _navIndex;

  late TabController _tabController;

  List<Map<String, dynamic>> _products = [];
  List<StockAdjustment> _adjustments = [];
  bool _loadingProducts = true;
  bool _loadingAdjustments = true;

  String? _currentUserId;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _currentUserId = supabase.auth.currentUser?.id;
    _fetchProducts();
    _fetchAdjustments();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  // ── Data fetching ──────────────────────────────────────────────────────────

  Future<void> _fetchProducts() async {
    try {
      setState(() => _loadingProducts = true);
      final rows = List<Map<String, dynamic>>.from(
        await supabase.from('products').select('''
          id, name, sku, stock_qty, low_stock_level,
          is_out_of_stock, is_low_stock, price, image_url,
          categories ( name )
        ''').eq('status', 'active').order('name'),
      );
      setState(() {
        _products = rows.map((r) => <String, dynamic>{
          'id': r['id'],
          'name': r['name'] ?? '',
          'sku': r['sku'] ?? '—',
          'stock_qty': ((r['stock_qty'] ?? 0) as num).toDouble(),
          'low_stock_level': ((r['low_stock_level'] ?? 5) as num).toDouble(),
          'is_out_of_stock': r['is_out_of_stock'] as bool? ?? false,
          'is_low_stock': r['is_low_stock'] as bool? ?? false,
          'price': ((r['price'] ?? 0) as num).toDouble(),
          'image_url': r['image_url'],
          'category': r['categories']?['name'] ?? 'Uncategorized',
        }).toList();
        _loadingProducts = false;
      });
    } catch (e) {
      setState(() => _loadingProducts = false);
      _showSnack('Failed to load products: $e', isError: true);
    }
  }

  Future<void> _fetchAdjustments() async {
    try {
      setState(() => _loadingAdjustments = true);
      final rows = List<Map<String, dynamic>>.from(
        await supabase
            .from('product_stock_adjustments')
            .select('*, products ( name ), profiles ( full_name )')
            .order('created_at', ascending: false)
            .limit(150),
      );
      setState(() {
        _adjustments = rows.map(StockAdjustment.fromRow).toList();
        _loadingAdjustments = false;
      });
    } catch (e) {
      setState(() => _loadingAdjustments = false);
      _showSnack('Failed to load history: $e', isError: true);
    }
  }

  // ── Stock adjustment ───────────────────────────────────────────────────────
  // DB trigger `trg_apply_product_stock_adjustment` updates stock_qty.

  Future<void> _saveAdjustment({
    required String productId,
    required String productName,
    required double qtyChange,
    required String reason,
    String? notes,
  }) async {
    if (_currentUserId == null) {
      _showSnack('Not signed in.', isError: true);
      return;
    }
    try {
      await supabase.from('product_stock_adjustments').insert({
        'product_id': productId,
        'performed_by': _currentUserId,
        'reason': reason,
        'qty_change': qtyChange,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
      });
      await _fetchProducts();
      await _fetchAdjustments();
      _showSnack('Stock updated for $productName');
    } catch (e) {
      _showSnack(
        e.toString().contains('Insufficient')
            ? 'Cannot deduct — stock would go below 0.'
            : 'Failed to adjust stock: $e',
        isError: true,
      );
    }
  }

  // ── Reason lists (must match stock_adjustment_reason enum) ────────────────

  static const List<Map<String, String>> _deductReasons = [
    {'value': 'damaged',    'label': 'Damaged'},
    {'value': 'expired',    'label': 'Expired'},
    {'value': 'correction', 'label': 'Correction'},
    {'value': 'other',      'label': 'Other'},
  ];

  static const List<Map<String, String>> _addReasons = [
    {'value': 'restock',    'label': 'Restock'},
    {'value': 'correction', 'label': 'Correction'},
    {'value': 'other',      'label': 'Other'},
  ];

  // ── Dialogs ────────────────────────────────────────────────────────────────

  void _showAdjustmentDialog(Map<String, dynamic> product) {
    final double current = product['stock_qty'] as double;
    final qtyCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    bool isAdd = false;
    String selectedReason = 'damaged';
    bool isSaving = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final reasons = isAdd ? _addReasons : _deductReasons;

          return Dialog(
            backgroundColor: Colors.white,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 60),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Row(children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: kPrimary.withOpacity(0.08),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.tune_rounded, color: kPrimary, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Adjust Stock',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF1A2D3D))),
                          Text(product['name'] as String,
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
                              overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                  ]),
                  const SizedBox(height: 20),

                  // Current stock banner
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEAF1F8),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(children: [
                      Text('Current Stock',
                          style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                      const SizedBox(height: 2),
                      Text('${_fmtQty(current)} units',
                          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: kPrimary)),
                    ]),
                  ),
                  const SizedBox(height: 20),

                  // Add / Deduct toggle
                  _label('Adjustment Type'),
                  const SizedBox(height: 6),
                  Container(
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(children: [
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setModal(() { isAdd = false; selectedReason = 'damaged'; }),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            decoration: BoxDecoration(
                              color: !isAdd ? Colors.red.shade600 : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text('− Deduct',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: !isAdd ? Colors.white : Colors.grey.shade500)),
                          ),
                        ),
                      ),
                      Expanded(
                        child: GestureDetector(
                          onTap: () => setModal(() { isAdd = true; selectedReason = 'restock'; }),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                            decoration: BoxDecoration(
                              color: isAdd ? const Color(0xFF2E7D32) : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text('+ Add',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: isAdd ? Colors.white : Colors.grey.shade500)),
                          ),
                        ),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 16),

                  // Reason
                  _label('Reason'),
                  const SizedBox(height: 6),
                  Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        value: selectedReason,
                        isExpanded: true,
                        icon: const Icon(Icons.keyboard_arrow_down, size: 18),
                        style: const TextStyle(fontSize: 13, color: Colors.black87),
                        items: reasons
                            .map((r) => DropdownMenuItem(value: r['value'], child: Text(r['label']!)))
                            .toList(),
                        onChanged: (v) => setModal(() => selectedReason = v ?? selectedReason),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Quantity
                  _label('Quantity'),
                  const SizedBox(height: 6),
                  TextField(
                    controller: qtyCtrl,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: const TextStyle(fontSize: 13),
                    decoration: _inputDeco('e.g. 5'),
                  ),
                  const SizedBox(height: 16),

                  // Notes
                  _label('Notes (optional)'),
                  const SizedBox(height: 6),
                  TextField(
                    controller: notesCtrl,
                    maxLines: 2,
                    style: const TextStyle(fontSize: 13),
                    decoration: _inputDeco('e.g. 3 bags found with mold'),
                  ),
                  const SizedBox(height: 24),

                  // Buttons
                  Row(children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.pop(ctx),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          side: BorderSide(color: Colors.grey.shade300),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text('Cancel',
                            style: TextStyle(fontSize: 14, color: Colors.black54)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: isSaving
                            ? null
                            : () async {
                                final double? qty = double.tryParse(qtyCtrl.text.trim());
                                if (qty == null || qty <= 0) {
                                  _showSnack('Enter a valid quantity', isError: true);
                                  return;
                                }
                                setModal(() => isSaving = true);
                                Navigator.pop(ctx);
                                await _saveAdjustment(
                                  productId: product['id'] as String,
                                  productName: product['name'] as String,
                                  qtyChange: isAdd ? qty : -qty,
                                  reason: selectedReason,
                                  notes: notesCtrl.text.trim(),
                                );
                              },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: kPrimary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          elevation: 0,
                        ),
                        child: isSaving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                            : const Text('Apply',
                                style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ]),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  void _showDetailDialog(StockAdjustment a) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Adjustment Detail',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          _detailRow('Product', a.productName),
          _detailRow('Reason', _reasonLabel(a.reason)),
          _detailRow('Change', '${a.qtyChange > 0 ? '+' : ''}${_fmtQty(a.qtyChange)} units'),
          if (a.notes != null && a.notes!.isNotEmpty) _detailRow('Notes', a.notes!),
          _detailRow('By', a.performedBy),
          _detailRow('Date', _fmtDate(a.createdAt)),
        ]),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close', style: TextStyle(color: kPrimary)),
          ),
        ],
      ),
    );
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: isError ? Colors.red.shade600 : const Color(0xFF2E7D32),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    ));
  }

  String _fmtQty(double v) =>
      v == v.truncateToDouble() ? v.toInt().toString() : v.toStringAsFixed(3);

  String _fmtDate(DateTime dt) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
                    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final ap = dt.hour < 12 ? 'AM' : 'PM';
    final mm = dt.minute.toString().padLeft(2, '0');
    return '${months[dt.month - 1]} ${dt.day}, ${dt.year}  $h:$mm $ap';
  }

  String _reasonLabel(String r) => const {
    'damaged':    'Damaged',
    'expired':    'Expired',
    'correction': 'Correction',
    'restock':    'Restock',
    'other':      'Other',
  }[r] ?? r;

  Widget _label(String t) => Text(t,
      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.black54));

  InputDecoration _inputDeco(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: kPrimary, width: 1.5)),
      );

  Widget _detailRow(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 64,
            child: Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54)),
          ),
          Expanded(
            child: Text(value,
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF1A2D3D))),
          ),
        ]),
      );

  Widget _chip(String label, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
        child: Text(label,
            style: TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: fg)),
      );

  // ── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final int lowCount = _products.where((p) => p['is_low_stock'] as bool).length;
    final int outCount = _products.where((p) => p['is_out_of_stock'] as bool).length;
    final bool canPop = Navigator.of(context).canPop();

    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: SafeArea(
        child: Stack(children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: 24),

                // Header
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (canPop)
                      GestureDetector(
                        onTap: () => Navigator.of(context).pop(),
                        child: Container(
                          width: 36,
                          height: 36,
                          margin: const EdgeInsets.only(right: 10),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(10),
                            boxShadow: [
                              BoxShadow(color: Colors.grey.shade200, blurRadius: 4, offset: const Offset(0, 2)),
                            ],
                          ),
                          child: const Icon(Icons.arrow_back_ios_new_rounded,
                              size: 16, color: Color(0xFF1A2D3D)),
                        ),
                      ),
                    const Expanded(
                      child: Text('Inventory',
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF1A2D3D),
                            fontFamily: 'Georgia',
                            letterSpacing: -0.5,
                            height: 1.1,
                          )),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Summary chips
                if (!_loadingProducts)
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    _summaryChip(Icons.inventory_2_outlined, '${_products.length} SKUs',
                        const Color(0xFFEAF1F8), kPrimary),
                    if (lowCount > 0)
                      _summaryChip(Icons.warning_amber_rounded, '$lowCount Low Stock',
                          const Color(0xFFFFF8E1), const Color(0xFFF57F17)),
                    if (outCount > 0)
                      _summaryChip(Icons.remove_circle_outline, '$outCount Out of Stock',
                          const Color(0xFFFFEBEE), const Color(0xFFC62828)),
                  ]),
                const SizedBox(height: 16),

                // Tab bar
                Container(
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: TabBar(
                    controller: _tabController,
                    indicator: BoxDecoration(
                        color: kPrimary, borderRadius: BorderRadius.circular(10)),
                    indicatorSize: TabBarIndicatorSize.tab,
                    labelColor: Colors.white,
                    unselectedLabelColor: Colors.grey.shade500,
                    labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    dividerColor: Colors.transparent,
                    tabs: const [
                      Tab(text: 'Stock Overview'),
                      Tab(text: 'Adjustment Log'),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [_buildStockTab(), _buildLogTab()],
                  ),
                ),
              ],
            ),
          ),

          NotchedNavBar(
            selectedIndex: _selectedIndex,
            onTap: (int i) {
              setState(() => _selectedIndex = i);
              widget.onNavTap?.call(i);
            },
            onFabTap: () {},
          ),
        ]),
      ),
    );
  }

  // ── Tab 1: Stock Overview ──────────────────────────────────────────────────

  Widget _buildStockTab() {
    if (_loadingProducts) {
      return const Center(child: CircularProgressIndicator(color: kPrimary));
    }
    if (_products.isEmpty) {
      return const Center(
          child: Text('No active products.', style: TextStyle(color: Colors.grey)));
    }
    return RefreshIndicator(
      color: kPrimary,
      onRefresh: _fetchProducts,
      child: ListView.builder(
        padding: const EdgeInsets.only(bottom: 130),
        itemCount: _products.length,
        itemBuilder: (_, i) => _buildStockCard(_products[i]),
      ),
    );
  }

  Widget _buildStockCard(Map<String, dynamic> p) {
    final bool isOut = p['is_out_of_stock'] as bool;
    final bool isLow = p['is_low_stock'] as bool;
    final double qty = p['stock_qty'] as double;
    final double low = p['low_stock_level'] as double;
    final String? img = p['image_url'] as String?;

    final Color fg = isOut
        ? const Color(0xFFC62828)
        : isLow ? const Color(0xFFF57F17) : const Color(0xFF2E7D32);
    final Color bg = isOut
        ? const Color(0xFFFFEBEE)
        : isLow ? const Color(0xFFFFF8E1) : const Color(0xFFE8F5E9);
    final IconData ico = isOut
        ? Icons.remove_circle_outline
        : isLow ? Icons.warning_amber_rounded : Icons.check_circle_outline;
    final String lbl = isOut ? 'Out of Stock' : isLow ? 'Low Stock' : 'In Stock';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isOut
              ? const Color(0xFFFFCDD2)
              : isLow ? const Color(0xFFFFE082) : Colors.transparent,
        ),
        boxShadow: [
          BoxShadow(color: Colors.grey.shade200, blurRadius: 6, offset: const Offset(0, 3)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: img != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.network(img,
                          fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Icon(
                              Icons.broken_image_outlined,
                              color: Colors.grey.shade400, size: 22)))
                  : Icon(Icons.image_outlined, color: Colors.grey.shade400, size: 22),
            ),
            const SizedBox(width: 12),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p['name'] as String,
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF1A2D3D))),
                  const SizedBox(height: 2),
                  Text(p['category'] as String,
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                  const SizedBox(height: 6),
                  Wrap(spacing: 6, runSpacing: 4, children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(ico, size: 11, color: fg),
                        const SizedBox(width: 4),
                        Text(lbl,
                            style: TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w600, color: fg)),
                      ]),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                          color: Colors.grey.shade100, borderRadius: BorderRadius.circular(6)),
                      child: Text('${_fmtQty(qty)} / ${_fmtQty(low)} units',
                          style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                    ),
                    if (isOut)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        decoration: BoxDecoration(
                            color: const Color(0xFFC62828),
                            borderRadius: BorderRadius.circular(4)),
                        child: const Text('POS BLOCKED',
                            style: TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                letterSpacing: 0.5)),
                      ),
                  ]),
                ],
              ),
            ),

            GestureDetector(
              onTap: () => _showAdjustmentDialog(p),
              child: Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                    color: kPrimary.withOpacity(0.08),
                    borderRadius: BorderRadius.circular(10)),
                child: const Icon(Icons.tune_rounded, color: kPrimary, size: 20),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Tab 2: Adjustment Log ──────────────────────────────────────────────────

  Widget _buildLogTab() {
    if (_loadingAdjustments) {
      return const Center(child: CircularProgressIndicator(color: kPrimary));
    }
    if (_adjustments.isEmpty) {
      return const Center(
          child: Text('No adjustments yet.', style: TextStyle(color: Colors.grey)));
    }
    return RefreshIndicator(
      color: kPrimary,
      onRefresh: _fetchAdjustments,
      child: ListView.builder(
        padding: const EdgeInsets.only(bottom: 130),
        itemCount: _adjustments.length,
        itemBuilder: (_, i) => _buildAdjRow(_adjustments[i]),
      ),
    );
  }

  Widget _buildAdjRow(StockAdjustment a) {
    final bool isAdd = a.qtyChange > 0;
    final Color deltaFg = isAdd ? const Color(0xFF2E7D32) : const Color(0xFFC62828);
    final Color deltaBg = isAdd ? const Color(0xFFE8F5E9) : const Color(0xFFFFEBEE);

    return GestureDetector(
      onTap: () => _showDetailDialog(a),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(color: Colors.grey.shade200, blurRadius: 5, offset: const Offset(0, 2)),
          ],
        ),
        child: Row(children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: deltaBg, shape: BoxShape.circle),
            child: Icon(
              isAdd ? Icons.add_circle_outline : Icons.remove_circle_outline,
              color: deltaFg,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),

          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(a.productName,
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF1A2D3D))),
                const SizedBox(height: 3),
                Row(children: [
                  _chip(_reasonLabel(a.reason), const Color(0xFFEAF1F8), kPrimary),
                  const SizedBox(width: 6),
                  Text(a.performedBy,
                      style: TextStyle(fontSize: 10, color: Colors.grey.shade400)),
                ]),
                if (a.notes != null && a.notes!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(a.notes!,
                      style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis),
                ],
              ],
            ),
          ),

          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text('${isAdd ? '+' : ''}${_fmtQty(a.qtyChange)}',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: deltaFg)),
            Text(_fmtDate(a.createdAt),
                style: TextStyle(fontSize: 9, color: Colors.grey.shade400)),
          ]),
        ]),
      ),
    );
  }

  // ── Summary chip ───────────────────────────────────────────────────────────

  Widget _summaryChip(IconData icon, String label, Color bg, Color fg) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 13, color: fg),
          const SizedBox(width: 5),
          Text(label,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg)),
        ]),
      );
}