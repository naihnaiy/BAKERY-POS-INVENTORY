import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'nav_bar.dart';
import 'inventory.dart';

const Color kPrimary = Color(0xFF355872);

final supabase = Supabase.instance.client;

class ProductListScreen extends StatefulWidget {
  const ProductListScreen({super.key});

  @override
  State<ProductListScreen> createState() => _ProductListScreenState();
}

class _ProductListScreenState extends State<ProductListScreen> {
  int _selectedIndex = 2;
  final TextEditingController _searchController = TextEditingController();
  final ImagePicker _picker = ImagePicker();

  List<String> _categories = [];
  List<Map<String, dynamic>> _products = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchCategories();
    _fetchProducts();
  }

  Future<void> _fetchCategories() async {
    try {
      final response = await supabase.from('categories').select('name').order('name');
      if (response is! List) { setState(() => _categories = []); return; }
      setState(() { _categories = response.map((r) => r['name']?.toString() ?? '').toList(); });
    } catch (e) { print('FETCH CATEGORY ERROR: $e'); }
  }

  Future<void> _fetchProducts() async {
    try {
      setState(() => _isLoading = true);
      final rows = List<Map<String, dynamic>>.from(
        await supabase.from('products').select('''
          id, name, sku, stock_qty, cost, price, image_url, categories ( name )
        ''').eq('status', 'active').order('name'),
      );
      setState(() {
        _products = rows.map((row) => <String, dynamic>{
          'id': row['id'], 'name': row['name'] ?? '', 'sku': row['sku'] ?? '—',
          'quantity': ((row['stock_qty'] ?? 0) as num).toInt(),
          'cost': ((row['cost'] ?? 0) as num).toDouble(),
          'price': ((row['price'] ?? 0) as num).toDouble(),
          'imagePath': row['image_url'],
          'category': row['categories']?['name'] ?? 'Uncategorized',
        }).toList();
        _isLoading = false; _error = null;
      });
    } catch (e) {
      setState(() { _error = 'Failed to load products: $e'; _isLoading = false; });
    }
  }

  Future<String> _resolveOrCreateCategory(String category) async {
    final catResult = await supabase.from('categories').select('id').eq('name', category).maybeSingle();
    if (catResult != null) return catResult['id'] as String;
    final newCat = await supabase.from('categories').insert({'name': category}).select('id').single();
    return newCat['id'] as String;
  }

  Future<bool> _isSkuTaken(String sku, {String? excludeId}) async {
    if (sku.isEmpty) return false;
    final results = await supabase.from('products').select('id').eq('sku', sku).eq('status', 'active');
    if (results is! List || results.isEmpty) return false;
    if (excludeId == null) return true;
    return results.any((r) => r['id'] != excludeId);
  }

  Future<void> _saveProduct({
    required String name, required String sku, required String category,
    required int qty, required double cost, required double price, String? imageUrl,
  }) async {
    try {
      final categoryId = await _resolveOrCreateCategory(category);
      await supabase.from('products').insert({
        'name': name, 'sku': sku.isEmpty ? null : sku, 'category_id': categoryId,
        'stock_qty': qty, 'cost': cost, 'price': price,
        'image_url': imageUrl, 'status': 'active',
      });
      await _fetchProducts();
    } catch (e) {
      if (mounted) { ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to save product: $e'), backgroundColor: Colors.red)); }
    }
  }

  Future<void> _updateProduct({
    required String id, required String name, required String sku,
    required String category,
    required double cost, required double price, String? imageUrl,
  }) async {
    try {
      final categoryId = await _resolveOrCreateCategory(category);
      await supabase.from('products').update({
        'name': name, 'sku': sku.isEmpty ? null : sku, 'category_id': categoryId,
        'cost': cost, 'price': price,
        if (imageUrl != null) 'image_url': imageUrl,
      }).eq('id', id);
      await _fetchProducts();
    } catch (e) {
      if (mounted) { ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update product: $e'), backgroundColor: Colors.red)); }
    }
  }

  Future<void> _deleteProduct(String id) async {
    try {
      await supabase.from('products').delete().eq('id', id);
      await _fetchProducts();
    } catch (e) {
      if (mounted) { ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to delete product: $e'), backgroundColor: Colors.red)); }
    }
  }

  Future<String?> _uploadImage(Uint8List bytes) async {
    try {
      final fileName = 'products/${DateTime.now().millisecondsSinceEpoch}.jpg';
      await supabase.storage.from('product-images').uploadBinary(
        fileName, bytes,
        fileOptions: const FileOptions(contentType: 'image/jpeg'),
      );
      return supabase.storage.from('product-images').getPublicUrl(fileName);
    } catch (e) { debugPrint('Image upload failed: $e'); return null; }
  }

  List<Map<String, dynamic>> get filteredProducts {
    final String query = _searchController.text.toLowerCase();
    if (query.isEmpty) return _products;
    return _products.where((p) =>
        (p['name'] as String).toLowerCase().contains(query) ||
        (p['category'] as String).toLowerCase().contains(query)).toList();
  }

  void _openInventory() {
      Navigator.of(context).push(
        PageRouteBuilder<void>(
          pageBuilder: (context, animation, secondaryAnimation) =>
              InventoryScreen(
                onNavTap: (int i) {
                  Navigator.of(context).pop();
                },
              ),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            const begin = Offset(0.0, 1.0);
            const end = Offset.zero;
            final tween = Tween(begin: begin, end: end)
                .chain(CurveTween(curve: Curves.easeOutCubic));
            return SlideTransition(position: animation.drive(tween), child: child);
          },
          transitionDuration: const Duration(milliseconds: 320),
        ),
      ).then((_) => _fetchProducts());
    }

  void _showAddCategoryDialog({required StateSetter setModalState}) {
    final TextEditingController newCatCtrl = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => AlertDialog(
        backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('New Category', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: TextField(
          controller: newCatCtrl, autofocus: true, style: const TextStyle(fontSize: 13),
          decoration: InputDecoration(
            hintText: 'e.g. Beverages', hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                borderSide: const BorderSide(color: kPrimary, width: 1.5)),
          ),
        ),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Cancel', style: TextStyle(color: Colors.grey.shade600))),
          ElevatedButton(
            onPressed: () async {
              final String val = newCatCtrl.text.trim();
              if (val.isNotEmpty && !_categories.contains(val)) {
                await supabase.from('categories').insert({'name': val});
                await _fetchCategories(); setModalState(() {});
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            style: ElevatedButton.styleFrom(backgroundColor: kPrimary, foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)), elevation: 0),
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  void _showProductDialog({Map<String, dynamic>? existing}) {
    final bool isEditing = existing != null;

    final nameCtrl  = TextEditingController(text: isEditing ? existing['name'] as String : '');
    final skuCtrl   = TextEditingController(text: isEditing ? (existing['sku'] == '—' ? '' : existing['sku'] as String) : '');
    final qtyCtrl   = TextEditingController();
    final costCtrl  = TextEditingController(text: isEditing ? (existing['cost']  as double).toStringAsFixed(2) : '');
    final priceCtrl = TextEditingController(text: isEditing ? (existing['price'] as double).toStringAsFixed(2) : '');

    String? selectedCategory = isEditing ? existing['category'] as String : null;
    Uint8List? imageBytes;
    String? existingImageUrl = isEditing ? existing['imagePath'] as String? : null;
    bool isSaving = false;

    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setModalState) {
          Future<void> pickModalImage() async {
            final XFile? image = await _picker.pickImage(source: ImageSource.gallery);
            if (image != null) {
              final bytes = await image.readAsBytes();
              setModalState(() { imageBytes = bytes; existingImageUrl = null; });
            }
          }

          Widget imagePreview;
          if (imageBytes != null) {
            imagePreview = ClipRRect(borderRadius: BorderRadius.circular(10),
                child: Image.memory(imageBytes!, fit: BoxFit.cover));
          } else if (existingImageUrl != null) {
            imagePreview = ClipRRect(borderRadius: BorderRadius.circular(10),
                child: Image.network(existingImageUrl!, fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Icon(Icons.broken_image_outlined, color: Colors.grey.shade400, size: 28)));
          } else {
            imagePreview = Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
              Icon(Icons.add_photo_alternate_outlined, color: Colors.grey.shade400, size: 26),
              const SizedBox(height: 4),
              Text('No image', style: TextStyle(fontSize: 10, color: Colors.grey.shade400)),
            ]);
          }

 Widget qtyField;
          if (isEditing) {
            final int currentQty = existing['quantity'] as int;
            qtyField = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _modalLabel('Quantity'),
                const SizedBox(height: 6),
                Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade50,
                    border: Border.all(color: Colors.grey.shade200),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(children: [
                    Expanded(
                      child: Text(
                        '$currentQty units',
                        style: TextStyle(fontSize: 13, color: Colors.grey.shade500),
                      ),
                    ),
                  ]),
                ),
              ],
            );
          } else {
            qtyField = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _modalLabel('Quantity'),
                const SizedBox(height: 6),
                _modalTextField(qtyCtrl, '0', isNumber: true),
              ],
            );
          }

          return Dialog(
            backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                Text(isEditing ? 'Edit Product' : 'Add New Product',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87)),
                const SizedBox(height: 20),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: <Widget>[
                    _modalLabel('Product Name'), const SizedBox(height: 6), _modalTextField(nameCtrl, 'e.g. Bread Flour'),
                  ])),
                  const SizedBox(width: 14),
                  GestureDetector(onTap: pickModalImage,
                    child: Container(width: 90, height: 72,
                      decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(10), border: Border.all(color: Colors.grey.shade300)),
                      child: imagePreview),
                  ),
                ]),
                const SizedBox(height: 16),
                Row(children: <Widget>[
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_modalLabel('SKU'), const SizedBox(height: 6), _modalTextField(skuCtrl, 'e.g. FLR-001')])),
                  const SizedBox(width: 12),
                  Expanded(child: qtyField),
                ]),
                const SizedBox(height: 16),
                Row(children: <Widget>[
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_modalLabel('Cost'), const SizedBox(height: 6), _modalTextField(costCtrl, '0.00', isNumber: true, prefix: '₱')])),
                  const SizedBox(width: 12),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_modalLabel('Selling Price'), const SizedBox(height: 6), _modalTextField(priceCtrl, '0.00', isNumber: true, prefix: '₱')])),
                ]),
                const SizedBox(height: 16),
                _modalLabel('Category'), const SizedBox(height: 6),
                Row(children: <Widget>[
                  Expanded(child: Container(height: 44, padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(10)),
                    child: DropdownButtonHideUnderline(child: DropdownButton<String>(
                      value: selectedCategory,
                      hint: Text('Select category', style: TextStyle(fontSize: 12, color: Colors.grey.shade400)),
                      isExpanded: true,
                      items: _categories.map((String c) => DropdownMenuItem<String>(value: c, child: Text(c, style: const TextStyle(fontSize: 13)))).toList(),
                      onChanged: (String? v) => setModalState(() => selectedCategory = v),
                      icon: const Icon(Icons.keyboard_arrow_down, size: 18),
                      style: const TextStyle(fontSize: 13, color: Colors.black87),
                    )),
                  )),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () => _showAddCategoryDialog(setModalState: setModalState),
                    child: Container(width: 44, height: 44,
                      decoration: BoxDecoration(color: kPrimary, borderRadius: BorderRadius.circular(10)),
                      child: const Icon(Icons.add, color: Colors.white, size: 22)),
                  ),
                ]),
                const SizedBox(height: 24),
                // ── Cancel / Save — no delete button here ──
                Row(children: <Widget>[
                  Expanded(child: OutlinedButton(
                    onPressed: () => Navigator.pop(ctx),
                    style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14),
                        side: BorderSide(color: Colors.grey.shade300), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                    child: const Text('Cancel', style: TextStyle(fontSize: 14, color: Colors.black54)),
                  )),
                  const SizedBox(width: 12),
                  Expanded(child: ElevatedButton(
                    onPressed: isSaving ? null : () async {
                      if (nameCtrl.text.trim().isEmpty) return;
                      setModalState(() => isSaving = true);
                      String? imageUrl = existingImageUrl;
                      if (imageBytes != null) imageUrl = await _uploadImage(imageBytes!);
                      final sku = skuCtrl.text.trim();
                      final skuTaken = isEditing
                          ? await _isSkuTaken(sku, excludeId: existing['id'] as String)
                          : await _isSkuTaken(sku);
                      if (skuTaken) {
                        if (mounted) ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('SKU already exists. Please use a unique SKU.'), backgroundColor: Colors.orange));
                        setModalState(() => isSaving = false);
                        return;
                      }
                      if (isEditing) {
                        await _updateProduct(
                          id: existing['id'] as String,
                          name: nameCtrl.text.trim(), sku: sku,
                          category: selectedCategory ?? 'Uncategorized',
                          cost: double.tryParse(costCtrl.text.trim()) ?? 0.0,
                          price: double.tryParse(priceCtrl.text.trim()) ?? 0.0,
                          imageUrl: imageUrl,
                        );
                      } else {
                        await _saveProduct(
                          name: nameCtrl.text.trim(), sku: sku,
                          category: selectedCategory ?? 'Uncategorized',
                          qty: int.tryParse(qtyCtrl.text.trim()) ?? 0,
                          cost: double.tryParse(costCtrl.text.trim()) ?? 0.0,
                          price: double.tryParse(priceCtrl.text.trim()) ?? 0.0,
                          imageUrl: imageUrl,
                        );
                      }
                      if (ctx.mounted) Navigator.pop(ctx);
                    },
                    style: ElevatedButton.styleFrom(backgroundColor: kPrimary, foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)), elevation: 0),
                    child: isSaving
                        ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : Text(isEditing ? 'Update' : 'Save Product',
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  )),
                ]),
              ]),
            ),
          );
        },
      ),
    );
  }

  void _confirmDelete({required String id, required String name}) {
    showDialog<void>(
      context: context,
      builder: (BuildContext alertCtx) => AlertDialog(
        backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete Product', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: Text('Are you sure you want to delete "$name"?\nThis cannot be undone.',
            style: const TextStyle(fontSize: 13, color: Colors.black54)),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(alertCtx),
              child: Text('Cancel', style: TextStyle(color: Colors.grey.shade600))),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(alertCtx);
              await _deleteProduct(id);
            },
            style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade600, foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)), elevation: 0),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
  }

  Widget _modalLabel(String text) => Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Colors.black54));

  Widget _modalTextField(TextEditingController ctrl, String hint, {bool isNumber = false, String? prefix}) =>
      TextField(
        controller: ctrl,
        keyboardType: isNumber ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
        style: const TextStyle(fontSize: 13),
        decoration: InputDecoration(
          hintText: hint, prefixText: prefix,
          prefixStyle: const TextStyle(fontSize: 13, color: Colors.black54),
          hintStyle: TextStyle(fontSize: 12, color: Colors.grey.shade400),
          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
          enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide(color: Colors.grey.shade300)),
          focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: kPrimary, width: 1.5)),
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F5F5),
      body: SafeArea(
        child: Stack(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  const SizedBox(height: 24),
                   Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const Expanded(
                        child: Text(
                          'Products',
                          style: TextStyle(
                            fontSize: 26, fontWeight: FontWeight.w800,
                            color: Color(0xFF1A2D3D), fontFamily: 'Georgia',
                            letterSpacing: -0.5, height: 1.1,
                          ),
                        ),
                      ),
                      GestureDetector(
                        onTap: _openInventory,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(
                            color: kPrimary,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [
                              BoxShadow(
                                color: kPrimary.withOpacity(0.25),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: const [
                              Icon(Icons.inventory_2_outlined, color: Colors.white, size: 15),
                              SizedBox(width: 6),
                              Text(
                                'Inventory',
                                style: TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w600,
                                  color: Colors.white, letterSpacing: 0.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),

                  Container(
                    height: 48,
                    decoration: BoxDecoration(
                      color: Colors.white, borderRadius: BorderRadius.circular(24),
                      border: Border.all(color: const Color(0xFFE0E4E8), width: 1.0),
                      boxShadow: [
                        BoxShadow(color: const Color(0xFF355872).withOpacity(0.07), blurRadius: 8, offset: const Offset(0, 2)),
                        BoxShadow(color: Colors.black.withOpacity(0.04), blurRadius: 4, offset: const Offset(0, 1)),
                      ],
                    ),
                    child: TextField(
                      controller: _searchController, onChanged: (_) => setState(() {}),
                      decoration: InputDecoration(
                        hintText: 'Search products...',
                        hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400, letterSpacing: 0.1),
                        filled: true, fillColor: Colors.transparent,
                        prefixIcon: Padding(padding: const EdgeInsets.only(left: 4),
                            child: Icon(Icons.search_rounded, color: Colors.grey.shade400, size: 20)),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 0),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: BorderSide.none),
                        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(24), borderSide: const BorderSide(color: kPrimary, width: 1.5)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Expanded(
                    child: _isLoading
                        ? const Center(child: CircularProgressIndicator(color: kPrimary))
                        : _error != null
                            ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                                Text(_error!, style: const TextStyle(color: Colors.red)), const SizedBox(height: 12),
                                ElevatedButton(onPressed: _fetchProducts,
                                    style: ElevatedButton.styleFrom(backgroundColor: kPrimary),
                                    child: const Text('Retry', style: TextStyle(color: Colors.white))),
                              ]))
                            : filteredProducts.isEmpty
                                ? const Center(child: Text('No products found.', style: TextStyle(color: Colors.grey)))
                                : ListView.builder(
                                    padding: const EdgeInsets.only(bottom: 130),
                                    itemCount: filteredProducts.length,
                                    itemBuilder: (BuildContext context, int index) =>
                                        _buildProductCard(filteredProducts[index]),
                                  ),
                  ),
                ],
              ),
            ),
            NotchedNavBar(
              selectedIndex: _selectedIndex,
              onTap: (index) => setState(() => _selectedIndex = index),
              onFabTap: () => _showProductDialog(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProductCard(Map<String, dynamic> product) {
    final String? imageUrl = product['imagePath'] as String?;
    final double price = (product['price'] as num?)?.toDouble() ?? 0.0;
    final double cost = (product['cost'] as num?)?.toDouble() ?? 0.0;
    final String sku = product['sku'] as String? ?? '—';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: <BoxShadow>[
          BoxShadow(color: Colors.grey.shade200, blurRadius: 6, offset: const Offset(0, 3)),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            // ── Image ──
            Container(
              width: 80, height: 80,
              decoration: BoxDecoration(
                color: Colors.grey.shade100,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: imageUrl != null
                  ? ClipRRect(borderRadius: BorderRadius.circular(12),
                      child: Image.network(imageUrl, fit: BoxFit.cover,
                          errorBuilder: (_, __, ___) => Icon(Icons.broken_image_outlined, color: Colors.grey.shade400, size: 28)))
                  : Column(mainAxisAlignment: MainAxisAlignment.center, children: <Widget>[
                      Icon(Icons.image_outlined, color: Colors.grey.shade400, size: 28),
                      const SizedBox(height: 4),
                      Text('No photo', style: TextStyle(fontSize: 10, color: Colors.grey.shade400)),
                    ]),
            ),
            const SizedBox(width: 14),

            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(product['name'] as String,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF1A2D3D))),
                  const SizedBox(height: 4),
                  Text(product['category'] as String, style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
                  const SizedBox(height: 4),
                  Text('SKU: $sku', style: TextStyle(fontSize: 11, color: Colors.grey.shade400)),
                  const SizedBox(height: 10),
                  Wrap(spacing: 6, runSpacing: 6, children: <Widget>[
                    _infoChip('Cost: ₱${cost.toStringAsFixed(2)}', Colors.grey.shade100, Colors.grey.shade600),
                    _infoChip('Qty: ${product['quantity']}',
                        product['quantity'] as int > 0 ? const Color(0xFFE8F5E9) : const Color(0xFFFFEBEE),
                        product['quantity'] as int > 0 ? const Color(0xFF2E7D32) : const Color(0xFFC62828)),
                    _infoChip('₱${price.toStringAsFixed(2)}', const Color(0xFFEAF1F8), kPrimary),
                  ]),
                ],
              ),
            ),
            const SizedBox(width: 4),

            // ── ⋮ menu only ──
            PopupMenuButton<String>(
              padding: EdgeInsets.zero,
              icon: Icon(Icons.more_vert, size: 20, color: Colors.grey.shade400),
              color: Colors.white,
              surfaceTintColor: Colors.transparent,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              onSelected: (String value) {
                if (value == 'edit') _showProductDialog(existing: product);
                if (value == 'delete') _confirmDelete(
                    id: product['id'] as String, name: product['name'] as String);
              },
              itemBuilder: (_) => <PopupMenuEntry<String>>[
                PopupMenuItem<String>(
                  value: 'edit',
                  child: Row(children: [
                    Icon(Icons.edit_outlined, size: 16, color: kPrimary),
                    const SizedBox(width: 8),
                    const Text('Edit', style: TextStyle(fontSize: 13)),
                  ]),
                ),
                PopupMenuItem<String>(
                  value: 'delete',
                  child: Row(children: [
                    Icon(Icons.delete_outline, size: 16, color: Colors.red.shade400),
                    const SizedBox(width: 8),
                    Text('Delete', style: TextStyle(fontSize: 13, color: Colors.red.shade400)),
                  ]),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _infoChip(String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: fg)),
    );
  }
}