import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'nav_bar.dart';
import 'batch.dart';

// ── Constants ─────────────────────────────────────────────────────────────────
const Color kPrimary = Color(0xFF355872);
final supabase = Supabase.instance.client;

TextStyle _ts(double size, {FontWeight w = FontWeight.normal, Color? color}) =>
    TextStyle(fontSize: size, fontWeight: w, color: color, fontFamily: 'Poppins');

Widget _label(String t) =>
    Text(t, style: _ts(12, w: FontWeight.w600, color: Colors.black54));

Widget _chip(String label, Color bg, Color fg) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
  child: Text(label, style: _ts(11, w: FontWeight.w500, color: fg)),
);

// Numeric-only field
Widget _numField(TextEditingController c, String hint, {String? prefix}) =>
    TextField(
      controller: c,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
      ],
      style: _ts(13),
      decoration: InputDecoration(
        hintText: hint, prefixText: prefix,
        hintStyle: _ts(12, color: Colors.grey.shade400),
        prefixStyle: _ts(13, color: Colors.black54),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: kPrimary, width: 1.5)),
      ),
    );

Widget _field(TextEditingController c, String hint,
    {bool number = false, String? prefix}) =>
    TextField(
      controller: c,
      keyboardType: number
          ? const TextInputType.numberWithOptions(decimal: true)
          : TextInputType.text,
      style: _ts(13),
      decoration: InputDecoration(
        hintText: hint, prefixText: prefix,
        hintStyle: _ts(12, color: Colors.grey.shade400),
        prefixStyle: _ts(13, color: Colors.black54),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: kPrimary, width: 1.5)),
      ),
    );

ThemeData _pickerTheme(BuildContext ctx) => Theme.of(ctx).copyWith(
  colorScheme: const ColorScheme.light(primary: kPrimary),
  textTheme: Theme.of(ctx).textTheme.apply(fontFamily: 'Poppins'),
);

const List<String> _months = [
  '', 'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

const Map<String, int> _shelfLife = {
  'bread': 3, 'buns': 3, 'rolls': 3,
  'donuts': 2, 'sandwiches': 2,
  'pastries': 5, 'cakes': 4, 'muffins': 4, 'pies': 4,
  'cookies': 14, 'beverages': 30, 'frozen': 90, 'ingredients': 180,
};

String _fmt(DateTime d) => '${_months[d.month]} ${d.day}, ${d.year}';
String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

int _shelfDays(String cat) {
  final k = cat.toLowerCase();
  for (final e in _shelfLife.entries) {
    if (k.contains(e.key)) return e.value;
  }
  return 5;
}

// Generate SKU from product name
String _generateSku(String name) {
  final clean = name.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9 ]'), '');
  final parts  = clean.split(' ').where((s) => s.isNotEmpty).toList();
  final prefix = parts.length >= 2
      ? parts.map((p) => p[0]).take(3).join()
      : (clean.length >= 3 ? clean.substring(0, 3) : clean);
  final suffix = (DateTime.now().millisecondsSinceEpoch % 1000).toString().padLeft(3, '0');
  return '$prefix-$suffix';
}

enum _Exp { fresh, soon, expired, none }

_Exp _expStatus(DateTime? d) {
  if (d == null) return _Exp.none;
  final diff = d.difference(DateUtils.dateOnly(DateTime.now())).inDays;
  if (diff < 0) return _Exp.expired;
  if (diff <= 1) return _Exp.soon;
  return _Exp.fresh;
}

Color _expBg(_Exp s) => switch (s) {
  _Exp.expired => const Color(0xFFFFEBEE),
  _Exp.soon    => const Color(0xFFFFF3E0),
  _Exp.fresh   => const Color(0xFFE8F5E9),
  _Exp.none    => const Color(0xFFF5F5F5),
};

Color _expFg(_Exp s) => switch (s) {
  _Exp.expired => const Color(0xFFC62828),
  _Exp.soon    => const Color(0xFFE65100),
  _Exp.fresh   => const Color(0xFF2E7D32),
  _Exp.none    => Colors.grey,
};

String _expLabel(DateTime? d) {
  if (d == null) return 'No expiry';
  final diff = d.difference(DateUtils.dateOnly(DateTime.now())).inDays;
  if (diff < 0)  return 'Expired ${-diff}d ago';
  if (diff == 0) return 'Expires today';
  if (diff == 1) return 'Expires tomorrow';
  return 'Exp: ${_fmt(d)}';
}

// ─────────────────────────────────────────────────────────────────────────────
class ProductListScreen extends StatefulWidget {
  const ProductListScreen({super.key});
  @override
  State<ProductListScreen> createState() => _ProductListScreenState();
}

class _ProductListScreenState extends State<ProductListScreen> {
  int _selectedIndex = 1;
  final _search = TextEditingController();
  final _picker = ImagePicker();

  List<Map<String, dynamic>> _categories = []; // ← NEW — correct
  List<Map<String, dynamic>> _products   = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchCategories();
    _fetchProducts();
  }

    Future<void> _fetchCategories() async {
    try {
      final res = await supabase
          .from('categories')
          .select('id, name')
          .eq('owner_id', supabase.auth.currentUser!.id)
          .order('name');
      if (res is List) {
        setState(() => _categories = List<Map<String, dynamic>>.from(res));
      }
    } catch (e) { debugPrint('Category fetch: $e'); }
  }

  Future<void> _fetchProducts() async {
    setState(() => _loading = true);
    try {
      final rows = List<Map<String, dynamic>>.from(
        await supabase.from('products').select(
          'id, name, sku, cost, price, image_url, categories(name)'
        )
        .eq('status', 'active')
        .eq('owner_id', supabase.auth.currentUser!.id)
        .order('name'),
      );
      final stockRows = List<Map<String, dynamic>>.from(
        await supabase.from('product_stock').select('product_id, total_qty'),
      );
      final stockMap = {
        for (final s in stockRows)
          s['product_id'] as String: (s['total_qty'] as num).toInt()
      };
      setState(() {
        _products = rows.map((r) => {
          'id':         r['id'],
          'name':       r['name'] ?? '',
          'sku':        r['sku'] ?? '—',
          'quantity':   stockMap[r['id'] as String] ?? 0,
          'cost':       ((r['cost']  ?? 0) as num).toDouble(),
          'price':      ((r['price'] ?? 0) as num).toDouble(),
          'imagePath':  r['image_url'],
          'category':   r['categories']?['name'] ?? 'Uncategorized',
          'dateMade':   null,
          'expiryDate': null,
        }).toList();
        _loading = false; _error = null;
      });
    } catch (e) {
      setState(() { _error = 'Failed to load products: $e'; _loading = false; });
    }
  }

  Future<String> _categoryId(String name) async {
    final res = await supabase
        .from('categories')
        .select('id')
        .eq('name', name)
        .eq('owner_id', supabase.auth.currentUser!.id)
        .maybeSingle();
    if (res != null) return res['id'] as String;
    try {
      return (await supabase.from('categories').insert({
        'name':     name,
        'owner_id': supabase.auth.currentUser!.id,
      }).select('id').single())['id'] as String;
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        final existing = await supabase.from('categories')
            .select('id').eq('name', name).single();
        return existing['id'] as String;
      }
      rethrow;
    }
  }

  Future<bool> _skuTaken(String sku, {String? excludeId}) async {
    if (sku.isEmpty) return false;
    final res = await supabase.from('products').select('id')
        .eq('sku', sku).eq('status', 'active');
    if (res is! List || res.isEmpty) return false;
    return excludeId == null || res.any((r) => r['id'] != excludeId);
  }

  Future<void> _saveProduct(Map<String, dynamic> d) async {
    try {
      await supabase.from('products').insert({
        'name':        d['name'],
        'sku':         d['sku'],
        'category_id': await _categoryId(d['category'] as String),
        'cost':        d['cost'],
        'price':       d['price'],
        'image_url':   d['imageUrl'],
        'status':      'active',
        'owner_id':    supabase.auth.currentUser!.id,
      });
      await _fetchProducts();
    } catch (e) { _snack('Failed to save: $e', Colors.red); }
  }

  Future<void> _updateProduct(String id, Map<String, dynamic> d) async {
    try {
      await supabase.from('products').update({
        'name': d['name'], 'sku': d['sku'],
        'category_id': await _categoryId(d['category'] as String),
        'cost': d['cost'], 'price': d['price'],
        if (d['imageUrl'] != null) 'image_url': d['imageUrl'],
      }).eq('id', id);
      await _fetchProducts();
    } catch (e) { _snack('Failed to update: $e', Colors.red); }
  }

  Future<void> _deleteProduct(String id) async {
    try {
      await supabase.from('products').delete().eq('id', id);
      await _fetchProducts();
    } catch (e) { _snack('Failed to delete: $e', Colors.red); }
  }

  Future<void> _deleteCategory(String id, String name) async {
    try {
      await supabase.from('categories').delete().eq('id', id);
      await _fetchCategories();
      _snack('Category "$name" deleted', Colors.green);
    } catch (e) {
      _snack('Cannot delete — category may be in use', Colors.orange);
    }
  }

  Future<String?> _uploadImage(Uint8List bytes) async {
    try {
      final path = 'products/${DateTime.now().millisecondsSinceEpoch}.jpg';
      await supabase.storage.from('product-images').uploadBinary(
          path, bytes, fileOptions: const FileOptions(contentType: 'image/jpeg'));
      return supabase.storage.from('product-images').getPublicUrl(path);
    } catch (e) { debugPrint('Upload failed: $e'); return null; }
  }

  // ── UI helpers ────────────────────────────────────────────────────────────
  void _snack(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg, style: _ts(13)), backgroundColor: color));
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _search.text.toLowerCase();
    if (q.isEmpty) return _products;
    return _products.where((p) =>
      (p['name'] as String).toLowerCase().contains(q) ||
      (p['category'] as String).toLowerCase().contains(q)).toList();
  }

  // ── Category Management Dialog ────────────────────────────────────────────
  void _showManageCategories({required StateSetter setModal}) {
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setCat) {
        return AlertDialog(
          backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('Manage Categories', style: _ts(16, w: FontWeight.bold)),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              // Add new category
              Row(children: [
                Expanded(child: () {
                  final ctrl = TextEditingController();
                  return TextField(
                    controller: ctrl,
                    style: _ts(13),
                    decoration: InputDecoration(
                      hintText: 'New category name',
                      hintStyle: _ts(12, color: Colors.grey.shade400),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: kPrimary, width: 1.5)),
                    ),
                    onSubmitted: (val) async {
                      if (val.trim().isNotEmpty) {
                        await supabase.from('categories').insert({
                          'name': val.trim(),
                          'owner_id': supabase.auth.currentUser!.id,
                        });
                        await _fetchCategories();
                        setCat(() {});
                        setModal(() {});
                        ctrl.clear();
                      }
                    },
                  );
                }()),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () async {
                    // handled via onSubmitted above — just a visual button
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kPrimary, foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    elevation: 0),
                  child: const Icon(Icons.add, size: 20),
                ),
              ]),
              const SizedBox(height: 12),
              const Divider(),
              const SizedBox(height: 4),

              // Category list
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: _categories.isEmpty
                    ? Center(child: Text('No categories yet',
                        style: _ts(13, color: Colors.grey.shade400)))
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: _categories.length,
                        itemBuilder: (_, i) {
                          final cat = _categories[i];
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                            leading: Container(
                              width: 36, height: 36,
                              decoration: BoxDecoration(
                                  color: const Color(0xFFEAF1F8),
                                  borderRadius: BorderRadius.circular(8)),
                              child: const Icon(Icons.label_outline, color: kPrimary, size: 18),
                            ),
                            title: Text(cat['name'] as String, style: _ts(13)),
                            trailing: GestureDetector(
                              onTap: () {
                                showDialog<void>(
                                  context: ctx,
                                  builder: (confirm) => AlertDialog(
                                    backgroundColor: Colors.white,
                                    surfaceTintColor: Colors.transparent,
                                    shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14)),
                                    title: Text('Delete Category', style: _ts(15, w: FontWeight.bold)),
                                    content: Text(
                                      'Delete "${cat['name']}"?\nProducts using this category will become Uncategorized.',
                                      style: _ts(13, color: Colors.black54)),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.pop(confirm),
                                        child: Text('Cancel', style: _ts(13, color: Colors.grey.shade600))),
                                      ElevatedButton(
                                        onPressed: () async {
                                          Navigator.pop(confirm);
                                          await _deleteCategory(cat['id'] as String, cat['name'] as String);
                                          setCat(() {});
                                          setModal(() {});
                                        },
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.red.shade600,
                                          foregroundColor: Colors.white, elevation: 0,
                                          shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(8))),
                                        child: Text('Delete', style: _ts(13)),
                                      ),
                                    ],
                                  ),
                                );
                              },
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                    color: Colors.red.shade50,
                                    borderRadius: BorderRadius.circular(8)),
                                child: Icon(Icons.delete_outline, size: 16, color: Colors.red.shade400),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ]),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: kPrimary, foregroundColor: Colors.white,
                elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
              child: Text('Done', style: _ts(13, w: FontWeight.w600)),
            ),
          ],
        );
      }),
    );
  }

  // ── Product Dialog ────────────────────────────────────────────────────────
  void _showProductDialog({Map<String, dynamic>? existing}) {
    final isEdit = existing != null;
    final nameC  = TextEditingController(text: isEdit ? existing['name'] as String : '');
    final skuC   = TextEditingController(text: isEdit ? (existing['sku'] == '—' ? '' : existing['sku'] as String) : '');
    final costC  = TextEditingController(text: isEdit ? (existing['cost']  as double).toStringAsFixed(2) : '');
    final priceC = TextEditingController(text: isEdit ? (existing['price'] as double).toStringAsFixed(2) : '');

    String?    cat        = isEdit ? existing['category'] as String : null;
    Uint8List? imgBytes;
    String?    imgUrl     = isEdit ? existing['imagePath'] as String? : null;
    DateTime?  dateMade   = isEdit ? existing['dateMade']   as DateTime? : DateTime.now();
    DateTime?  expiryDate = isEdit ? existing['expiryDate'] as DateTime? : null;
    bool       saving     = false;

    void autoExpiry(StateSetter set, {DateTime? dm, String? c}) {
      final d = dm ?? dateMade;
      final k = c ?? cat;
      if (d != null && k != null) set(() => expiryDate = d.add(Duration(days: _shelfDays(k))));
    }

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {

        Future<void> pickImage() async {
          final f = await _picker.pickImage(source: ImageSource.gallery);
          if (f == null) return;
          final b = await f.readAsBytes();
          setS(() { imgBytes = b; imgUrl = null; });
        }

        Future<DateTime?> pickDate(DateTime init, DateTime last) =>
            showDatePicker(context: ctx, initialDate: init,
                firstDate: DateTime(2020), lastDate: last,
                builder: (c, child) => Theme(data: _pickerTheme(c), child: child!));

        Widget imgPreview = imgBytes != null
            ? ClipRRect(borderRadius: BorderRadius.circular(12),
                child: Image.memory(imgBytes!, fit: BoxFit.cover))
            : imgUrl != null
                ? ClipRRect(borderRadius: BorderRadius.circular(12),
                    child: Image.network(imgUrl!, fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Icon(Icons.broken_image_outlined,
                            color: Colors.grey.shade400, size: 32)))
                : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.add_photo_alternate_outlined, color: Colors.grey.shade400, size: 30),
                    const SizedBox(height: 4),
                    Text('Add photo', style: _ts(10, color: Colors.grey.shade400)),
                  ]);

        Widget dateTile(String lbl, DateTime? val, VoidCallback onTap, {bool isExpiry = false}) {
          final st = isExpiry ? _expStatus(val) : _Exp.none;
          final bg = isExpiry && val != null ? _expBg(st) : Colors.grey.shade50;
          final fg = isExpiry && val != null ? _expFg(st) : Colors.black87;
          return GestureDetector(onTap: onTap,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _label(lbl), const SizedBox(height: 6),
              Container(
                height: 44, padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: isExpiry && val != null ? fg.withOpacity(0.35) : Colors.grey.shade300)),
                child: Row(children: [
                  Icon(isExpiry ? Icons.event_available_outlined : Icons.cake_outlined,
                      size: 16, color: val != null ? fg : Colors.grey.shade400),
                  const SizedBox(width: 8),
                  Expanded(child: Text(val != null ? _fmt(val) : 'Tap to set',
                      style: _ts(13, color: val != null ? fg : Colors.grey.shade400))),
                  if (isExpiry && val != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: fg.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(6)),
                      child: Text(_expLabel(val), style: _ts(9, w: FontWeight.w600, color: fg)),
                    ),
                    const SizedBox(width: 4),
                  ],
                  Icon(Icons.edit_calendar_outlined, size: 14, color: Colors.grey.shade400),
                ]),
              ),
            ]),
          );
        }

        return Dialog(
          backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
            child: Column(mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start, children: [

              Text(isEdit ? 'Edit Product' : 'Add New Product',
                  style: _ts(18, w: FontWeight.bold)),
              const SizedBox(height: 20),

              // ── Name + Large Image ──
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _label('Product Name'), const SizedBox(height: 6),
                  _field(nameC, 'e.g. Pandesal'),
                  const SizedBox(height: 12),

                  // ── SKU — shortened row ──
                  _label('SKU'), const SizedBox(height: 6),
                  Row(children: [
                    Expanded(child: SizedBox(
                      height: 44,
                      child: TextField(
                        controller: skuC,
                        style: _ts(13),
                        decoration: InputDecoration(
                          hintText: 'e.g. BRD-001',
                          hintStyle: _ts(12, color: Colors.grey.shade400),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: Colors.grey.shade300)),
                          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                              borderSide: BorderSide(color: Colors.grey.shade300)),
                          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                              borderSide: const BorderSide(color: kPrimary, width: 1.5)),
                        ),
                      ),
                    )),
                    const SizedBox(width: 6),
                    // Generate SKU button
                    GestureDetector(
                      onTap: () => setS(() =>
                          skuC.text = _generateSku(nameC.text.isNotEmpty ? nameC.text : 'PRD')),
                      child: Container(
                        height: 44, width: 44,
                        decoration: BoxDecoration(
                          color: kPrimary.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: kPrimary.withOpacity(0.3)),
                        ),
                        child: const Icon(Icons.refresh_rounded, color: kPrimary, size: 18),
                      ),
                    ),
                  ]),
                ])),
                const SizedBox(width: 14),

                // ── Larger Image ──
                GestureDetector(
                  onTap: pickImage,
                  child: Container(
                    width: 110, height: 110,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.grey.shade300),
                    ),
                    child: imgPreview,
                  ),
                ),
              ]),
              const SizedBox(height: 16),

              // ── Cost + Price (numeric only) ──
              Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _label('Cost'), const SizedBox(height: 6),
                  _numField(costC, '0.00', prefix: '₱'),
                ])),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _label('Selling Price'), const SizedBox(height: 6),
                  _numField(priceC, '0.00', prefix: '₱'),
                ])),
              ]),
              const SizedBox(height: 16),

              // ── Category + Manage ──
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                _label('Category'),
                GestureDetector(
                  onTap: () => _showManageCategories(setModal: setS),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.settings_outlined, size: 13, color: kPrimary.withOpacity(0.8)),
                    const SizedBox(width: 4),
                    Text('Manage', style: _ts(11, w: FontWeight.w600,
                        color: kPrimary).copyWith(decoration: TextDecoration.underline)),
                  ]),
                ),
              ]),
              const SizedBox(height: 6),
              Container(
                height: 44, padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade300),
                    borderRadius: BorderRadius.circular(10)),
                child: DropdownButtonHideUnderline(child: DropdownButton<String>(
                  value: cat,
                  hint: Text('Select category', style: _ts(12, color: Colors.grey.shade400)),
                  isExpanded: true,
                  items: _categories.map((c) =>
                      DropdownMenuItem(value: c['name'] as String,
                          child: Text(c['name'] as String, style: _ts(13)))).toList(),
                  onChanged: (v) { setS(() => cat = v); if (v != null) autoExpiry(setS, c: v); },
                  icon: const Icon(Icons.keyboard_arrow_down, size: 18),
                  style: _ts(13, color: Colors.black87),
                )),
              ),

              if (cat != null) ...[
                const SizedBox(height: 6),
                Row(children: [
                  Icon(Icons.info_outline, size: 12, color: kPrimary.withOpacity(0.7)),
                  const SizedBox(width: 4),
                  Text('Good for ~${_shelfDays(cat!)} days after baking',
                      style: _ts(11, color: kPrimary.withOpacity(0.8))
                          .copyWith(fontStyle: FontStyle.italic)),
                ]),
              ],
              const SizedBox(height: 16),

              // ── Dates ──
              Row(children: [
                Expanded(child: dateTile('Date Made', dateMade, () async {
                  final p = await pickDate(dateMade ?? DateTime.now(),
                      DateTime.now().add(const Duration(days: 1)));
                  if (p != null) { setS(() => dateMade = p); autoExpiry(setS, dm: p); }
                })),
                const SizedBox(width: 12),
                Expanded(child: dateTile('Expiry Date', expiryDate, () async {
                  final p = await pickDate(
                      expiryDate ?? DateTime.now().add(const Duration(days: 3)),
                      DateTime.now().add(const Duration(days: 730)));
                  if (p != null) setS(() => expiryDate = p);
                }, isExpiry: true)),
              ]),
              const SizedBox(height: 24),

              // ── Actions ──
              Row(children: [
                Expanded(child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: BorderSide(color: Colors.grey.shade300),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                  child: Text('Cancel', style: _ts(14, color: Colors.black54)),
                )),
                const SizedBox(width: 12),
                Expanded(child: ElevatedButton(
                  onPressed: saving ? null : () async {
                    if (nameC.text.trim().isEmpty) return;
                    setS(() => saving = true);
                    final sku = skuC.text.trim();
                    if (await _skuTaken(sku,
                        excludeId: isEdit ? existing['id'] as String : null)) {
                      _snack('SKU already exists.', Colors.orange);
                      setS(() => saving = false); return;
                    }
                    String? finalUrl = imgUrl;
                    if (imgBytes != null) finalUrl = await _uploadImage(imgBytes!);
                    final data = {
                      'name': nameC.text.trim(),
                      'sku':  sku.isEmpty ? null : sku,
                      'category': cat ?? 'Uncategorized',
                      'cost':  double.tryParse(costC.text.trim())  ?? 0.0,
                      'price': double.tryParse(priceC.text.trim()) ?? 0.0,
                      'imageUrl': finalUrl, 'dateMade': dateMade, 'expiryDate': expiryDate,
                    };
                    if (isEdit) {
                      await _updateProduct(existing['id'] as String, data);
                    } else {
                      await _saveProduct(data);
                    }
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  style: ElevatedButton.styleFrom(
                      backgroundColor: kPrimary, foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      elevation: 0),
                  child: saving
                      ? const SizedBox(height: 18, width: 18,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : Text(isEdit ? 'Update' : 'Save Product',
                          style: _ts(14, w: FontWeight.w600)),
                )),
              ]),
            ]),
          ),
        );
      }),
    );
  }

  void _confirmDelete(String id, String name) =>
      showDialog<void>(context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('Delete Product', style: _ts(16, w: FontWeight.bold)),
          content: Text('Are you sure you want to delete "$name"?\nThis cannot be undone.',
              style: _ts(13, color: Colors.black54)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx),
                child: Text('Cancel', style: _ts(13, color: Colors.grey.shade600))),
            ElevatedButton(
              onPressed: () async { Navigator.pop(ctx); await _deleteProduct(id); },
              style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red.shade600, foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  elevation: 0),
              child: Text('Delete', style: _ts(13)),
            ),
          ],
        ),
      );

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF5F5F5),
    body: SafeArea(child: Stack(children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: 24),

          Row(children: [
            Expanded(child: Text('Products',
                style: _ts(26, w: FontWeight.w800, color: const Color(0xFF1A2D3D))
                    .copyWith(letterSpacing: -0.5, height: 1.1))),
          ]),
          const SizedBox(height: 10),

          Container(
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFFE0E4E8)),
              boxShadow: [BoxShadow(color: kPrimary.withOpacity(0.07),
                  blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: TextField(
              controller: _search, onChanged: (_) => setState(() {}), style: _ts(13),
              decoration: InputDecoration(
                hintText: 'Search products...',
                hintStyle: _ts(13, color: Colors.grey.shade400),
                filled: true, fillColor: Colors.transparent,
                prefixIcon: Padding(padding: const EdgeInsets.only(left: 4),
                    child: Icon(Icons.search_rounded, color: Colors.grey.shade400, size: 20)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                border:        OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24),
                    borderSide: const BorderSide(color: kPrimary, width: 1.5)),
              ),
            ),
          ),
          const SizedBox(height: 24),

          Expanded(child: _loading
              ? const Center(child: CircularProgressIndicator(color: kPrimary))
              : _error != null
                  ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_error!, style: _ts(13, color: Colors.red)),
                      const SizedBox(height: 12),
                      ElevatedButton(onPressed: _fetchProducts,
                          style: ElevatedButton.styleFrom(backgroundColor: kPrimary),
                          child: Text('Retry', style: _ts(13, color: Colors.white))),
                    ]))
                  : _filtered.isEmpty
                      ? Center(child: Text('No products found.',
                          style: _ts(13, color: Colors.grey)))
                      : ListView.builder(
                          padding: const EdgeInsets.only(bottom: 130),
                          itemCount: _filtered.length,
                          itemBuilder: (_, i) => _buildCard(_filtered[i]),
                        )),
        ]),
      ),
      NotchedNavBar(
        selectedIndex: _selectedIndex,
        onTap: (i) => setState(() => _selectedIndex = i),
        onFabTap: () => _showProductDialog(),
      ),
    ])),
  );

  Widget _buildCard(Map<String, dynamic> p) {
    final imgUrl = p['imagePath'] as String?;
    final price  = (p['price'] as num?)?.toDouble() ?? 0.0;
    final cost   = (p['cost']  as num?)?.toDouble() ?? 0.0;
    final sku    = p['sku'] as String? ?? '—';
    final expiry = p['expiryDate'] as DateTime?;
    final made   = p['dateMade']   as DateTime?;
    final st     = _expStatus(expiry);

    return GestureDetector(
      onTap: () => Navigator.push(context, MaterialPageRoute(
        builder: (_) => BatchScreen(
          productId:       p['id'] as String,
          productName:     p['name'] as String,
          productCategory: p['category'] as String,
        ),
      )).then((_) => _fetchProducts()),
      child: Container(
        margin: const EdgeInsets.only(bottom: 14),
        decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: Colors.grey.shade200, blurRadius: 6, offset: const Offset(0, 3))],
          border: st == _Exp.expired
              ? Border.all(color: const Color(0xFFC62828).withOpacity(0.4), width: 1.2)
              : st == _Exp.soon
                  ? Border.all(color: const Color(0xFFE65100).withOpacity(0.4), width: 1.2)
                  : null,
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 80, height: 80,
              decoration: BoxDecoration(color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.grey.shade200)),
              child: imgUrl != null
                  ? ClipRRect(borderRadius: BorderRadius.circular(12),
                      child: Image.network(imgUrl, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Icon(Icons.broken_image_outlined,
                              color: Colors.grey.shade400, size: 28)))
                  : Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.image_outlined, color: Colors.grey.shade400, size: 28),
                      const SizedBox(height: 4),
                      Text('No photo', style: _ts(10, color: Colors.grey.shade400)),
                    ]),
            ),
            const SizedBox(width: 14),

            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p['name'] as String,
                  style: _ts(16, w: FontWeight.bold, color: const Color(0xFF1A2D3D))),
              const SizedBox(height: 4),
              Text(p['category'] as String, style: _ts(12, color: Colors.grey.shade500)),
              Text('SKU: $sku', style: _ts(11, color: Colors.grey.shade400)),
              const SizedBox(height: 6),
              if (made != null) Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(children: [
                  Icon(Icons.cake_outlined, size: 12, color: Colors.grey.shade400),
                  const SizedBox(width: 4),
                  Text('Made: ${_fmt(made)}', style: _ts(11, color: Colors.grey.shade500)),
                ]),
              ),
              Wrap(spacing: 6, runSpacing: 6, children: [
                _chip('Cost: ₱${cost.toStringAsFixed(2)}',
                    Colors.grey.shade100, Colors.grey.shade600),
                _chip('Qty: ${p['quantity']}',
                    p['quantity'] as int > 0
                        ? const Color(0xFFE8F5E9) : const Color(0xFFFFEBEE),
                    p['quantity'] as int > 0
                        ? const Color(0xFF2E7D32) : const Color(0xFFC62828)),
                _chip('₱${price.toStringAsFixed(2)}', const Color(0xFFEAF1F8), kPrimary),
                if (expiry != null) _chip(_expLabel(expiry), _expBg(st), _expFg(st)),
              ]),
            ])),

            PopupMenuButton<String>(
              padding: EdgeInsets.zero,
              icon: Icon(Icons.more_vert, size: 20, color: Colors.grey.shade400),
              color: Colors.white, surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              onSelected: (v) {
                if (v == 'edit')   _showProductDialog(existing: p);
                if (v == 'delete') _confirmDelete(p['id'] as String, p['name'] as String);
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'edit', child: Row(children: [
                  Icon(Icons.edit_outlined, size: 16, color: kPrimary),
                  const SizedBox(width: 8),
                  Text('Edit', style: _ts(13)),
                ])),
                PopupMenuItem(value: 'delete', child: Row(children: [
                  Icon(Icons.delete_outline, size: 16, color: Colors.red.shade400),
                  const SizedBox(width: 8),
                  Text('Delete', style: _ts(13, color: Colors.red.shade400)),
                ])),
              ],
            ),
          ]),
        ),
      ),
    );
  }
}