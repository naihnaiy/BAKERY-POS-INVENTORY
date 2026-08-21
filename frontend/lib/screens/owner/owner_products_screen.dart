// lib/screens/owner/owner_products_screen.dart
// KEY FIXES:
// - Out-of-stock products are fully editable (edit buttons always on top of overlay)
// - Owner sees ALL active products including out-of-stock ones
// - Added "Show archived" toggle to restore archived products
// - Stock filter tabs: All / In Stock / Low Stock / Out of Stock
// - Quick stock-adjust button for fast restocking

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'dart:convert';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import 'package:image_picker/image_picker.dart';
import '../../models.dart';
import '../../providers/app_provider.dart';
import '../../main.dart';


class OwnerProductsScreen extends StatefulWidget {
  const OwnerProductsScreen({super.key});
  @override
  State<OwnerProductsScreen> createState() => _OwnerProductsScreenState();
}

class _OwnerProductsScreenState extends State<OwnerProductsScreen> {
  String _search = '';
  bool _gridView = true;
  String _stockFilter = 'all'; // all | instock | low | out

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (mounted) context.read<AppProvider>().loadProducts();
    });
  }

  void _showSuccess(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        const Icon(Icons.check_circle_outline, color: Colors.white),
        const SizedBox(width: 10),
        Expanded(child: Text(msg)),
      ]),
      backgroundColor: kSuccess,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.all(16),
    ));
  }

  void _showError(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        const Icon(Icons.error_outline, color: Colors.white),
        const SizedBox(width: 10),
        Expanded(child: Text(msg)),
      ]),
      backgroundColor: kError,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.all(16),
      duration: const Duration(seconds: 6),
    ));
  }

  List<Product> _filtered(List<Product> all) {
    var list = all.where((p) =>
        p.name.toLowerCase().contains(_search.toLowerCase()) ||
        p.category.toLowerCase().contains(_search.toLowerCase())).toList();
    switch (_stockFilter) {
      case 'instock': list = list.where((p) => !p.isOutOfStock && !p.isLowStock).toList(); break;
      case 'low':     list = list.where((p) => p.isLowStock).toList(); break;
      case 'out':     list = list.where((p) => p.isOutOfStock).toList(); break;
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppProvider>();
    final fmt = NumberFormat.currency(symbol: '₱', decimalDigits: 2);
    final filtered = _filtered(app.products);

    final outCount  = app.products.where((p) => p.isOutOfStock).length;
    final lowCount  = app.products.where((p) => p.isLowStock).length;

    return Scaffold(
      backgroundColor: kBackground,
      appBar: AppBar(
        backgroundColor: kPrimary,
        title: const Text('Products',
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            icon: const Icon(Icons.inventory_2_outlined),
            tooltip: 'View Archived',
            onPressed: () => _showArchivedDialog(context),
          ),
          IconButton(
            icon: Icon(_gridView ? Icons.view_list_rounded : Icons.grid_view_rounded),
            tooltip: _gridView ? 'List view' : 'Grid view',
            onPressed: () => setState(() => _gridView = !_gridView),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => context.read<AppProvider>().loadProducts(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showProductDialog(context, null),
        backgroundColor: kPrimary,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: const Text('Add Product', style: TextStyle(fontWeight: FontWeight.w600)),
      ),
      body: Column(children: [
        // ── Search ────────────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: TextField(
            onChanged: (v) => setState(() => _search = v),
            decoration: InputDecoration(
              hintText: 'Search products...',
              prefixIcon: const Icon(Icons.search, color: kPrimary),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: Color(0xFFBBDEFB), width: 1.5),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(color: kPrimary, width: 2),
              ),
              filled: true, fillColor: Colors.white, isDense: true,
            ),
          ),
        ),

        // ── Stock filter chips ─────────────────────────────────────────────
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _FilterChip(label: 'All (${app.products.length})',      value: 'all',     current: _stockFilter, onTap: (v) => setState(() => _stockFilter = v)),
              _FilterChip(label: 'In Stock',                          value: 'instock', current: _stockFilter, onTap: (v) => setState(() => _stockFilter = v)),
              _FilterChip(label: 'Low Stock ($lowCount)',             value: 'low',     current: _stockFilter, onTap: (v) => setState(() => _stockFilter = v), warn: lowCount > 0),
              _FilterChip(label: 'Out of Stock ($outCount)',          value: 'out',     current: _stockFilter, onTap: (v) => setState(() => _stockFilter = v), danger: outCount > 0),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // ── Product count ──────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                color: kSurface,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFBBDEFB)),
              ),
              child: Text('${filtered.length} product${filtered.length == 1 ? '' : 's'}',
                  style: const TextStyle(fontSize: 12, color: kPrimary, fontWeight: FontWeight.w600)),
            ),
            if (outCount > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                    color: const Color(0xFFFFEBEE), borderRadius: BorderRadius.circular(20)),
                child: Row(children: [
                  const Icon(Icons.warning_amber, color: kError, size: 12),
                  const SizedBox(width: 4),
                  Text('$outCount out of stock — tap Edit to restock',
                      style: const TextStyle(fontSize: 11, color: kError, fontWeight: FontWeight.w600)),
                ]),
              ),
            ],
          ]),
        ),

        // ── Grid / List ────────────────────────────────────────────────────
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    const Icon(Icons.inventory_2_outlined, size: 56, color: kAccent),
                    const SizedBox(height: 12),
                    Text(
                      _stockFilter == 'out' ? 'No out-of-stock products! 🎉' : 'No products found.',
                      style: const TextStyle(color: Colors.grey, fontSize: 14),
                    ),
                  ]),
                )
              : _gridView
                  ? _ProductGrid(
                      products: filtered, fmt: fmt,
                      onEdit: (p) => _showProductDialog(context, p),
                      onArchive: (p) => _confirmArchive(context, p),
                      onRestock: (p) => _showRestockDialog(context, p),
                    )
                  : _ProductList(
                      products: filtered, fmt: fmt,
                      onEdit: (p) => _showProductDialog(context, p),
                      onArchive: (p) => _confirmArchive(context, p),
                      onRestock: (p) => _showRestockDialog(context, p),
                    ),
        ),
      ]),
    );
  }

void _showRestockDialog(BuildContext context, Product p) {
  context.read<AppProvider>().navigateToProduction(productId: p.id);
}
  // ── Archive confirm ────────────────────────────────────────────────────────

  void _confirmArchive(BuildContext context, Product p) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(children: [
          Icon(Icons.archive_outlined, color: kError),
          SizedBox(width: 8),
          Text('Archive Product', style: TextStyle(color: kTextDark)),
        ]),
        content: RichText(
          text: TextSpan(
            style: const TextStyle(color: kTextMid, fontSize: 14),
            children: [
              const TextSpan(text: 'Archive '),
              TextSpan(text: '"${p.name}"',
                  style: const TextStyle(fontWeight: FontWeight.bold, color: kPrimary)),
              const TextSpan(text: '? It will be hidden from the POS.'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel', style: TextStyle(color: kTextMid)),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: kError, foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            icon: const Icon(Icons.archive_outlined, size: 18),
            label: const Text('Archive'),
            onPressed: () async {
              Navigator.pop(context);
              final ok = await context.read<AppProvider>().archiveProduct(p.id);
              if (ok) {
                _showSuccess('"${p.name}" archived.');
              } else {
                _showError(context.read<AppProvider>().errorMessage ?? 'Archive failed.');
              }
            },
          ),
        ],
      ),
    );
  }
void _showProductDialog(BuildContext outerContext, Product? existing) {
  final appProvider = outerContext.read<AppProvider>();
  final isEdit = existing != null;
  final nameCtrl  = TextEditingController(text: existing?.name ?? '');
  final skuCtrl = TextEditingController(text: existing?.sku ?? '');
  final catCtrl   = TextEditingController(text: existing?.category ?? '');
  final priceCtrl = TextEditingController(
      text: existing != null ? existing.price.toStringAsFixed(2) : '');
  final costCtrl  = TextEditingController(
      text: existing != null ? existing.cost.toStringAsFixed(2) : '');
  final stockCtrl = TextEditingController(
      text: existing != null ? existing.stock.toString() : '');
  final unitCtrl  = TextEditingController(text: existing?.unit ?? 'pcs');
  final imageCtrl = TextEditingController(text: existing?.imageUrl ?? '');
 final thresholdCtrl = TextEditingController(text: existing?.lowStockThreshold?.toString() ?? '',);
  final formKey   = GlobalKey<FormState>();

  Uint8List? imgBytes;
  String     imagePreviewUrl = existing?.imageUrl ?? '';

  // ── palette
  const Color _surface = Color(0xFFF7F8FA);
  const Color _border  = Color(0xFFE2E8F0);
  const Color _subtext = Color(0xFF718096);

  InputDecoration _deco(String hint, {IconData? icon}) => InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(fontSize: 12, color: _subtext),
    prefixIcon: icon != null
        ? Icon(icon, size: 17, color: kPrimary) : null,
    filled: true, fillColor: _surface,
    contentPadding:
        const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
    enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0))),
    focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: kPrimary, width: 1.5)),
    errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: kError, width: 1.5)),
  );

  Widget _sectionLabel(String t) => Text(t,
      style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: Color(0xFF718096)));

  showDialog<void>(
    context: outerContext,
    barrierDismissible: false,
    builder: (dialogContext) {
      bool isSaving = false;

      return StatefulBuilder(builder: (_, setS) {

        // ── ORIGINAL handleSave — untouched ─────────────────────────────
        Future<void> handleSave() async {
          debugPrint('=== handleSave called ===');
          debugPrint('imgBytes: ${imgBytes?.length} bytes');
          debugPrint('imageCtrl: ${imageCtrl.text}');
          
          if (!formKey.currentState!.validate()) return;
          setS(() => isSaving = true);

          String? finalImageUrl;

          if (imgBytes != null) {
            final base64Str = base64Encode(imgBytes!);
            finalImageUrl = 'data:image/jpeg;base64,$base64Str';
          } else if (imageCtrl.text.trim().isNotEmpty) {
            finalImageUrl = imageCtrl.text.trim(); // save URL directly, no fetching
          } else {
            finalImageUrl = existing?.imageUrl;
          }
         final stockVal = int.tryParse(stockCtrl.text.trim()) ?? 0;

          final data = <String, dynamic>{
            'name':      nameCtrl.text.trim(),
            'category':  catCtrl.text.trim(),
            'price':     double.parse(priceCtrl.text.trim()),
            'cost':      double.parse(costCtrl.text.trim()),
            'stock':     isEdit ? (int.tryParse(stockCtrl.text.trim()) ?? 0) : 0, // ← 0 for new
            'unit':      unitCtrl.text.trim().isEmpty
                ? 'pcs' : unitCtrl.text.trim(),
            'image_url': finalImageUrl,  
            'sku':       skuCtrl.text.trim().isEmpty ? null : skuCtrl.text.trim(), 
            'is_active': true,
            'low_stock_threshold': int.tryParse(thresholdCtrl.text.trim()) ?? 10,
          };

          bool ok;
          String successMsg;

          if (existing == null) {
            final insertData = Map<String, dynamic>.from(data)
              ..['id'] = const Uuid().v4()
              ..['owner_id'] = appProvider.currentUser?.id;  // ← add this
            ok = await appProvider.addProduct(insertData);
            successMsg = '"${data['name']}" added — now visible in POS.';
          } else {
            ok = await appProvider.updateProduct(existing.id, data);
            successMsg = '"${data['name']}" updated.';
            if (stockVal > 0 && existing.isOutOfStock) {
              successMsg = '"${data['name']}" updated — back in stock!';
            }
          }

          if (dialogContext.mounted) Navigator.of(dialogContext).pop();
          if (ok) {
            _showSuccess(successMsg);
          } else {
            _showError(appProvider.errorMessage ?? 'Save failed. Check your connection.');
          }
        }
        Widget imgPreview() {
          if (imgBytes != null) {
            return ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(imgBytes!, fit: BoxFit.cover));
          }
          if (imagePreviewUrl.isNotEmpty) {
            return ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.network(imagePreviewUrl, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Icon(
                        Icons.broken_image_outlined,
                        color: Colors.grey.shade400, size: 32)));
          }
          return Column(
              mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.add_photo_alternate_outlined,
                color: Colors.grey.shade400, size: 30),
            const SizedBox(height: 4),
            Text('Add photo',
                style: TextStyle(fontSize: 10, color: Colors.grey.shade400)),
          ]);
        }

        return Dialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20)),
          insetPadding:
              const EdgeInsets.symmetric(horizontal: 160, vertical: 60),
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [

                  // ── Header ────────────────────────────────────────────
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: existing?.isOutOfStock == true
                          ? kError : kPrimary,
                      borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(20)),
                    ),
                    child: Row(children: [
                      Container(
                        width: 42, height: 42,
                        decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(12)),
                        child: Icon(
                            isEdit
                                ? Icons.edit_outlined
                                : Icons.add_shopping_cart_outlined,
                            color: Colors.white, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(isEdit ? 'Edit Product' : 'Add New Product',
                            style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: Colors.white)),
                        if (existing?.isOutOfStock == true)
                          const Text(
                              '⚠️ Out of stock — update quantity to restock',
                              style: TextStyle(
                                  fontSize: 10, color: Colors.white70)),
                      ])),
                      if (isSaving)
                        const SizedBox(width: 20, height: 20,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2)),
                    ]),
                  ),

                  // ── Body ─────────────────────────────────────────────
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [

                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── LEFT: all fields ──────────────────────────────────────
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Product Name
                          _sectionLabel('Product Name *'),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: nameCtrl,
                            style: const TextStyle(fontSize: 13),
                            validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
                            autovalidateMode: AutovalidateMode.onUserInteraction,
                            decoration: _deco('e.g. Pandesal', icon: Icons.label_outline),
                          ),
                          const SizedBox(height: 12),

                          // SKU
                          _sectionLabel('SKU'),
                          const SizedBox(height: 6),
                          Row(children: [
                            Expanded(child: TextField(
                              controller: skuCtrl,
                              style: const TextStyle(fontSize: 13),
                              decoration: _deco('e.g. BRD-001'),
                            )),
                            const SizedBox(width: 6),
                            GestureDetector(
                              onTap: () => setS(() => skuCtrl.text = _generateSku(
                                  nameCtrl.text.isNotEmpty ? nameCtrl.text : 'PRD')),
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
                          const SizedBox(height: 12),

                          // Cost + Price
                          Row(children: [
                            Expanded(child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _sectionLabel('Cost Price (₱) *'),
                                const SizedBox(height: 6),
                                TextFormField(
                                  controller: costCtrl,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}'))],
                                  style: const TextStyle(fontSize: 13),
                                  validator: (v) {
                                    if (v == null || v.trim().isEmpty) return 'Required';
                                    if (double.tryParse(v.trim()) == null) return 'Invalid';
                                    return null;
                                  },
                                  autovalidateMode: AutovalidateMode.onUserInteraction,
                                  decoration: _deco('0.00', icon: Icons.price_change_outlined),
                                ),
                              ],
                            )),
                            const SizedBox(width: 12),
                            Expanded(child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _sectionLabel('Selling Price (₱) *'),
                                const SizedBox(height: 6),
                                TextFormField(
                                  controller: priceCtrl,
                                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}'))],
                                  style: const TextStyle(fontSize: 13),
                                  validator: (v) {
                                    if (v == null || v.trim().isEmpty) return 'Required';
                                    if (double.tryParse(v.trim()) == null) return 'Invalid';
                                    return null;
                                  },
                                  autovalidateMode: AutovalidateMode.onUserInteraction,
                                  decoration: _deco('0.00', icon: Icons.sell_outlined),
                                ),
                              ],
                            )),
                          ]),
                          const SizedBox(height: 12),

                          // Unit + Category
                          Row(children: [
                            Expanded(child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _sectionLabel('Unit'),
                                const SizedBox(height: 6),
                                TextField(
                                  controller: unitCtrl,
                                  style: const TextStyle(fontSize: 13),
                                  decoration: _deco('pcs, box, kg…', icon: Icons.straighten_outlined),
                                ),
                              ],
                            )),
                            const SizedBox(width: 12),
                            Expanded(child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _sectionLabel('Category *'),
                                const SizedBox(height: 6),
                                TextFormField(
                                  controller: catCtrl,
                                  style: const TextStyle(fontSize: 13),
                                  validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
                                  autovalidateMode: AutovalidateMode.onUserInteraction,
                                  decoration: _deco('e.g. Bread', icon: Icons.category_outlined),
                                ),
                              ],
                            )),
                          ]),
                          const SizedBox(height: 12), // 👈 add this spacer

                          _sectionLabel('Low Stock Alert Threshold'),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: thresholdCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            style: const TextStyle(fontSize: 13),
                            decoration: _deco('e.g. 20', icon: Icons.notifications_active_outlined),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),

                    // ── RIGHT: image picker sidebar ───────────────────────────
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        GestureDetector(
                          onTap: () async {
                            final picker = ImagePicker();
                            final f = await picker.pickImage(source: ImageSource.gallery);
                            if (f == null) return;
                            final b = await f.readAsBytes();
                            setS(() {
                              imgBytes = b;
                              imagePreviewUrl = '';
                              imageCtrl.clear();
                            });
                          },
                          child: Container(
                            width: 200,
                            height: 200,
                            decoration: BoxDecoration(
                              color: _surface,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: _border),
                            ),
                            child: imgPreview(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SizedBox(
                          width: 200,
                          child: TextField(
                            controller: imageCtrl,
                            style: const TextStyle(fontSize: 11),
                            onChanged: (v) => setS(() {
                              imagePreviewUrl = v.trim();
                              imgBytes = null;
                            }),
                            decoration: InputDecoration(
                              hintText: 'Paste image URL',
                              hintStyle: TextStyle(fontSize: 10, color: _subtext),
                              filled: true, fillColor: _surface,
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 16),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(8),
                                borderSide: const BorderSide(color: kPrimary, width: 1.5),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 24),                        
                    Row(children: [
                          Expanded(child: OutlinedButton(
                            onPressed: isSaving
                                ? null
                                : () => Navigator.of(dialogContext).pop(),
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              side: const BorderSide(color: Color(0xFFE2E8F0)),
                              foregroundColor: _subtext,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            child: const Text('Cancel', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                          )),
                          const SizedBox(width: 12),
                          Expanded(child: ElevatedButton(
                            onPressed: isSaving ? null : handleSave,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: kPrimary,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              elevation: 0,
                            ),
                            child: isSaving
                                ? const SizedBox(width: 18, height: 18,
                                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                : Text(
                                    isEdit
                                        ? 'Save Changes'
                                        : 'Add Product',
                                    style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600)),
                          )),
                        ]),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      });
    },
  );
}
void _showArchivedDialog(BuildContext context) async {
  final app = context.read<AppProvider>();
  List<Product> archived = await app.loadArchivedProducts();

  if (!mounted) return;
  showDialog(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setS) => Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 450, vertical: 60),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Header ──────────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.fromLTRB(20, 20, 12, 20),
              decoration: const BoxDecoration(
                color: Color(0xFF455A64),
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Row(children: [
                Container(
                  width: 40, height: 40,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.inventory_2_outlined, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Archived Products',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: Colors.white)),
                    Text('${archived.length} product${archived.length == 1 ? '' : 's'} archived',
                        style: const TextStyle(fontSize: 11, color: Colors.white60)),
                  ],
                )),
                IconButton(
                  icon: const Icon(Icons.close, color: Colors.white70),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ]),
            ),

            // ── Body ────────────────────────────────────────────────────
            archived.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(40),
                    child: Column(children: [
                      Container(
                        width: 64, height: 64,
                        decoration: BoxDecoration(
                          color: const Color(0xFFF5F5F5),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(Icons.inventory_2_outlined, color: Colors.grey, size: 28),
                      ),
                      const SizedBox(height: 12),
                      const Text('No archived products',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.black87)),
                      const SizedBox(height: 4),
                      const Text('Archived products will appear here',
                          style: TextStyle(fontSize: 12, color: Colors.grey)),
                    ]),
                  )
                : ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 420),
                    child: ListView.separated(
                      shrinkWrap: true,
                      padding: const EdgeInsets.all(16),
                      itemCount: archived.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) {
                        final p = archived[i];
                        return Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFFF7F8FA),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          child: Row(children: [
                            // Thumbnail
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: SizedBox(
                                width: 48, height: 48,
                                child: p.imageUrl != null && p.imageUrl!.isNotEmpty
                                    ? (p.imageUrl!.startsWith('data:image')
                                        ? Image.memory(
                                            base64Decode(p.imageUrl!.split(',')[1]),
                                            fit: BoxFit.cover,
                                            errorBuilder: (_, __, ___) => _archivePlaceholder(p))
                                        : Image.network(p.imageUrl!, fit: BoxFit.cover,
                                            errorBuilder: (_, __, ___) => _archivePlaceholder(p)))
                                    : _archivePlaceholder(p),
                              ),
                            ),
                            const SizedBox(width: 12),
                            // Info
                            Expanded(child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(p.name,
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Colors.black87),
                                    maxLines: 1, overflow: TextOverflow.ellipsis),
                                const SizedBox(height: 2),
                                Row(children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFE3F2FD),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(p.category,
                                        style: const TextStyle(fontSize: 10, color: kPrimary, fontWeight: FontWeight.w600)),
                                  ),
                                  const SizedBox(width: 6),
                                  Text('₱${p.price.toStringAsFixed(2)}',
                                      style: const TextStyle(fontSize: 11, color: Colors.grey, fontWeight: FontWeight.w500)),
                                ]),
                              ],
                            )),
                            const SizedBox(width: 8),
                            // Actions
                            Row(mainAxisSize: MainAxisSize.min, children: [
                              // Restore
                              GestureDetector(
                                onTap: () async {
                                  await app.restoreProduct(p.id);
                                  final refreshed = await app.loadArchivedProducts();
                                  setS(() => archived = refreshed);
                                  _showSuccess('"${p.name}" restored.');
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE8F5E9),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: kSuccess.withOpacity(0.3)),
                                  ),
                                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                                    Icon(Icons.restore_rounded, size: 13, color: kSuccess),
                                    const SizedBox(width: 4),
                                    Text('Restore', style: TextStyle(fontSize: 11, color: kSuccess, fontWeight: FontWeight.w600)),
                                  ]),
                                ),
                              ),
                              const SizedBox(width: 6),
                              // Delete
                              GestureDetector(
                                onTap: () async {
                                  await app.deleteProduct(p.id);
                                  final refreshed = await app.loadArchivedProducts();
                                  setS(() => archived = refreshed);
                                  _showSuccess('"${p.name}" permanently deleted.');
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFEBEE),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: kError.withOpacity(0.3)),
                                  ),
                                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                                    const Icon(Icons.delete_forever_rounded, size: 13, color: kError),
                                    const SizedBox(width: 4),
                                    const Text('Delete', style: TextStyle(fontSize: 11, color: kError, fontWeight: FontWeight.w600)),
                                  ]),
                                ),
                              ),
                            ]),
                          ]),
                        );
                      },
                    ),
                  ),

            // ── Footer ──────────────────────────────────────────────────
            if (archived.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: const BorderSide(color: Color(0xFFE2E8F0)),
                      foregroundColor: Colors.grey,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    child: const Text('Close', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

Widget _archivePlaceholder(Product p) => Container(
  color: const Color(0xFFEEF0F3),
  alignment: Alignment.center,
  child: Text(p.displayIcon, style: const TextStyle(fontSize: 22)),
);
String _generateSku(String name) {
  final clean  = name.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9 ]'), '');
  final parts  = clean.split(' ').where((s) => s.isNotEmpty).toList();
  final prefix = parts.length >= 2
      ? parts.map((p) => p[0]).take(3).join()
      : (clean.length >= 3 ? clean.substring(0, 3) : clean);
  final suffix =
      (DateTime.now().millisecondsSinceEpoch % 1000).toString().padLeft(3, '0');
  return '$prefix-$suffix';
}
}

// ─── Filter Chip ──────────────────────────────────────────────────────────────
class _FilterChip extends StatelessWidget {
  final String label, value, current;
  final ValueChanged<String> onTap;
  final bool warn, danger;
  const _FilterChip({
    required this.label, required this.value, required this.current,
    required this.onTap, this.warn = false, this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final selected = value == current;
    final Color borderColor = danger && !selected ? kError
        : warn && !selected ? kWarning
        : selected ? kPrimary
        : const Color(0xFFBBDEFB);
    final Color bgColor = selected ? kPrimary
        : danger ? const Color(0xFFFFEBEE)
        : warn ? const Color(0xFFFFF3E0)
        : Colors.white;
    final Color textColor = selected ? Colors.white
        : danger ? kError
        : warn ? kWarning
        : kTextMid;

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () => onTap(value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: borderColor, width: selected ? 0 : 1.2),
          ),
          child: Text(label,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: textColor)),
        ),
      ),
    );
  }
}

// ─── Grid View ────────────────────────────────────────────────────────────────
class _ProductGrid extends StatelessWidget {
  final List<Product> products;
  final NumberFormat fmt;
  final ValueChanged<Product> onEdit, onArchive, onRestock;

  const _ProductGrid({
    required this.products, required this.fmt,
    required this.onEdit, required this.onArchive, required this.onRestock,
  });

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 100),
      gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
        maxCrossAxisExtent: 175,
        crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 0.73,
      ),
      itemCount: products.length,
      itemBuilder: (_, i) {
        final p = products[i];
        return _ProductGridCard(
          product: p, fmt: fmt,
          onEdit: () => onEdit(p),
          onArchive: () => onArchive(p),
          onRestock: () => onRestock(p),
        );
      },
    );
  }
}

class _ProductGridCard extends StatelessWidget {
  final Product product;
  final NumberFormat fmt;
  final VoidCallback onEdit, onArchive, onRestock;

  const _ProductGridCard({
    required this.product, required this.fmt,
    required this.onEdit, required this.onArchive, required this.onRestock,
  });

  @override
  Widget build(BuildContext context) {
    final p = product;
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: p.isOutOfStock ? kError.withAlpha(80)
              : p.isLowStock ? kWarning.withAlpha(80)
              : const Color(0xFFBBDEFB),
          width: p.isOutOfStock || p.isLowStock ? 1.5 : 1,
        ),
        boxShadow: const [BoxShadow(color: Color(0x121565C0), blurRadius: 8, offset: Offset(0, 3))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Image
        Expanded(
          child: Stack(children: [
            ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(13)),
              child: SizedBox.expand(
                child: p.imageUrl != null && p.imageUrl!.isNotEmpty
                    ? (p.imageUrl!.startsWith('data:image')
                        ? Image.memory(base64Decode(p.imageUrl!.split(',')[1]),
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => _placeholder(p))
                        : Image.network(p.imageUrl!, fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => _placeholder(p)))
                    : _placeholder(p),
              ),
            ),
            if (p.isOutOfStock)
              Positioned(
                bottom: 0, left: 0, right: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  color: kError.withAlpha(220),
                  alignment: Alignment.center,
                  child: const Text('OUT OF STOCK',
                      style: TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                ),
              )
            else if (p.isLowStock)
              Positioned(
                bottom: 0, left: 0, right: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  color: kWarning.withAlpha(220),
                  alignment: Alignment.center,
                  child: Text('LOW: ${p.stock} left',
                      style: const TextStyle(color: Colors.white, fontSize: 9, fontWeight: FontWeight.bold)),
                ),
              ),
          ]),
        ),

        // Info
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 5, 8, 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.name,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: kTextDark),
                maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(fmt.format(p.price),
                style: const TextStyle(fontSize: 12, color: kPrimary, fontWeight: FontWeight.bold)),
            const SizedBox(height: 4),
            Row(children: [
              Expanded(
                child: GestureDetector(
                  onTap: onEdit,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    decoration: BoxDecoration(
                        color: kPrimary, borderRadius: BorderRadius.circular(7)),
                    alignment: Alignment.center,
                    child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.edit_outlined, size: 11, color: Colors.white),
                      SizedBox(width: 3),
                      Text('Edit', style: TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold)),
                    ]),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              // Restock (if out of stock / low) or Archive
              if (p.isOutOfStock || p.isLowStock)
              Expanded(
                child: GestureDetector(
                  onTap: onRestock,
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    decoration: BoxDecoration(
                        color: p.isOutOfStock ? kError : kWarning,
                        borderRadius: BorderRadius.circular(7)),
                    alignment: Alignment.center,
                    child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.bakery_dining, size: 11, color: Colors.white),
                      SizedBox(width: 3),
                      Text('Produce', style: TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold)),
                    ]),
                  ),
                ),
              )
              else
                GestureDetector(
                  onTap: onArchive,
                  child: Container(
                    width: 28, height: 28,
                    decoration: BoxDecoration(
                        color: const Color(0xFFFFEBEE), borderRadius: BorderRadius.circular(7)),
                    alignment: Alignment.center,
                    child: const Icon(Icons.archive_outlined, size: 13, color: kError),
                  ),
                ),
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _placeholder(Product p) => Container(
        color: kSurface,
        alignment: Alignment.center,
        child: Text(p.displayIcon, style: const TextStyle(fontSize: 32)),
      );
}

// ─── List View ────────────────────────────────────────────────────────────────

class _ProductList extends StatelessWidget {
  final List<Product> products;
  final NumberFormat fmt;
  final ValueChanged<Product> onEdit, onArchive, onRestock;

  const _ProductList({
    required this.products, required this.fmt,
    required this.onEdit, required this.onArchive, required this.onRestock,
  });

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 100),
      itemCount: products.length,
      itemBuilder: (_, i) {
        final p = products[i];
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: p.isOutOfStock ? kError.withAlpha(80)
                  : p.isLowStock ? kWarning.withAlpha(80)
                  : const Color(0xFFBBDEFB),
              width: p.isOutOfStock || p.isLowStock ? 1.5 : 1,
            ),
            boxShadow: const [BoxShadow(color: Color(0x121565C0), blurRadius: 8, offset: Offset(0, 3))],
          ),
          child: ListTile(
            contentPadding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: _ProductThumb(product: p),
            ),
            title: Text(p.name,
                style: const TextStyle(fontWeight: FontWeight.bold, color: kTextDark, fontSize: 14)),
            subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: 2),
              Row(children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(color: kSurface, borderRadius: BorderRadius.circular(6)),
                  child: Text(p.category,
                      style: const TextStyle(fontSize: 11, color: kPrimary, fontWeight: FontWeight.w500)),
                ),
                const SizedBox(width: 6),
                _StockBadge(product: p),
              ]),
              const SizedBox(height: 3),
              Row(children: [
                Text(fmt.format(p.price),
                    style: const TextStyle(fontSize: 13, color: kPrimary, fontWeight: FontWeight.bold)),
                const SizedBox(width: 8),
                Text('Cost: ${fmt.format(p.cost)}',
                    style: const TextStyle(fontSize: 11, color: Colors.grey)),
              ]),
            ]),
            isThreeLine: true,
            trailing: SizedBox(
              width: 90,
              child: Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                const SizedBox(width: 4),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert, color: kTextMid),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  onSelected: (action) {
                    if (action == 'edit') onEdit(p);
                    else if (action == 'archive') onArchive(p);
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'edit',
                        child: Row(children: [
                          Icon(Icons.edit_outlined, color: kPrimary, size: 18),
                          SizedBox(width: 8), Text('Edit'),
                        ])),
                    const PopupMenuItem(value: 'archive',
                        child: Row(children: [
                          Icon(Icons.archive_outlined, color: kError, size: 18),
                          SizedBox(width: 8),
                          Text('Archive', style: TextStyle(color: kError)),
                        ])),
                  ],
                ),
              ]),
            ),
          ),
        );
      },
    );
  }
}

class _ProductThumb extends StatelessWidget {
  final Product product;
  const _ProductThumb({required this.product});

  @override
  Widget build(BuildContext context) {
    if (product.imageUrl != null && product.imageUrl!.isNotEmpty) {
      if (product.imageUrl!.startsWith('data:image')) {
          return Image.memory(base64Decode(product.imageUrl!.split(',')[1]),
              width: 54, height: 54, fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => _placeholder());
        }
        return Image.network(product.imageUrl!,
            width: 54, height: 54, fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => _placeholder());
    }
    return _placeholder();
  }

  Widget _placeholder() => Container(
        width: 54, height: 54, color: kSurface,
        alignment: Alignment.center,
        child: Text(product.displayIcon, style: const TextStyle(fontSize: 24)),
      );
}

class _StockBadge extends StatelessWidget {
  final Product product;
  const _StockBadge({required this.product});

  @override
  Widget build(BuildContext context) {
    if (product.isOutOfStock) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: const Color(0xFFFFEBEE), borderRadius: BorderRadius.circular(6)),
        child: const Text('Out of Stock', style: TextStyle(fontSize: 10, color: kError, fontWeight: FontWeight.bold)),
      );
    }
    if (product.isLowStock) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: const Color(0xFFFFF3E0), borderRadius: BorderRadius.circular(6)),
        child: Text('Low: ${product.stock} ${product.unit}',
            style: const TextStyle(fontSize: 10, color: kWarning, fontWeight: FontWeight.bold)),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: const Color(0xFFE8F5E9), borderRadius: BorderRadius.circular(6)),
      child: Text('${product.stock} ${product.unit}',
          style: const TextStyle(fontSize: 10, color: kSuccess, fontWeight: FontWeight.bold)),
    );
  }
}
