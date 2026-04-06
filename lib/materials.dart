import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'nav_bar.dart';

// ── Constants ─────────────────────────────────────────────────────────────────
const Color kMatGreen   = Color(0xFF1B7E4B);
const Color kMatGreenBg = Color(0xFFE6F4ED);
final _supabase = Supabase.instance.client;

TextStyle _ts(double size, {FontWeight w = FontWeight.normal, Color? color}) =>
    TextStyle(fontSize: size, fontWeight: w, color: color, fontFamily: 'Poppins');

Widget _label(String t) =>
    Text(t, style: _ts(12, w: FontWeight.w600, color: Colors.black54));

Widget _chip(String label, Color bg, Color fg) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
  child: Text(label, style: _ts(11, w: FontWeight.w500, color: fg)));

Widget _numField(TextEditingController c, String hint, {String? prefix}) =>
    TextField(
      controller: c,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}'))],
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
            borderSide: const BorderSide(color: kMatGreen, width: 1.5))));

Widget _field(TextEditingController c, String hint) =>
    TextField(
      controller: c, style: _ts(13),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: _ts(12, color: Colors.grey.shade400),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: kMatGreen, width: 1.5))));

// ── Units ─────────────────────────────────────────────────────────────────────
const List<String> _units = [
  'kg', 'g', 'L', 'mL', 'pcs', 'bag', 'sack', 'box', 'pack', 'bottle',
];

// ── Screen ────────────────────────────────────────────────────────────────────
class MaterialsScreen extends StatefulWidget {
  const MaterialsScreen({super.key});
  @override State<MaterialsScreen> createState() => _MaterialsScreenState();
}

class _MaterialsScreenState extends State<MaterialsScreen> {
  int _selectedIndex = 2;
  final _search = TextEditingController();

  List<Map<String, dynamic>> _categories = [];
  List<Map<String, dynamic>> _materials  = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _fetchCategories();
    _fetchMaterials();
  }

  // ── Fetch ─────────────────────────────────────────────────────────────────
  Future<void> _fetchCategories() async {
    try {
      final res = await _supabase
          .from('material_categories')
          .select('id, name')
          .eq('owner_id', _supabase.auth.currentUser!.id)
          .order('name');
      if (res is List) {
        setState(() => _categories = List<Map<String, dynamic>>.from(res));
      }
    } catch (e) { debugPrint('Category fetch: $e'); }
  }

  Future<void> _fetchMaterials() async {
    setState(() => _loading = true);
    try {
      final rows = List<Map<String, dynamic>>.from(
        await _supabase.from('raw_materials')
            .select('id, name, unit, stock_qty, low_stock_level, material_categories(name), is_active, is_low_stock')
            .eq('is_active', true)
            .eq('owner_id', _supabase.auth.currentUser!.id)
            .order('name'));
      setState(() {
        _materials = rows.map((r) => {
          'id':              r['id'],
          'name':            r['name'] ?? '',
          'unit':            r['unit'] ?? 'pcs',
          'category':        r['material_categories']?['name'] ?? 'Uncategorized',
          'stock_qty':       ((r['stock_qty']       ?? 0) as num).toDouble(),
          'low_stock_level': ((r['low_stock_level']  ?? 0) as num).toDouble(),
          'isLow':           r['is_low_stock'] == true,
          'isOut':           ((r['stock_qty'] ?? 0) as num).toDouble() == 0,
        }).toList();
        _loading = false; _error = null;
      });
    } catch (e) {
      setState(() { _error = 'Failed to load: $e'; _loading = false; });
    }
  }

  // ── Category helpers ──────────────────────────────────────────────────────
  Future<String?> _categoryId(String name) async {
    final res = await _supabase
        .from('material_categories')
        .select('id')
        .eq('name', name)
        .eq('owner_id', _supabase.auth.currentUser!.id)
        .maybeSingle();
    if (res != null) return res['id'] as String;
    try {
      return (await _supabase.from('material_categories').insert({
        'name':     name,
        'owner_id': _supabase.auth.currentUser!.id,
      }).select('id').single())['id'] as String;
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        final existing = await _supabase.from('material_categories')
            .select('id').eq('name', name).single();
        return existing['id'] as String;
      }
      rethrow;
    }
  }

  Future<void> _deleteCategory(String id, String name) async {
    try {
      await _supabase.from('material_categories').delete().eq('id', id);
      await _fetchCategories();
      _snack('Category "$name" deleted', Colors.green);
    } catch (e) {
      _snack('Cannot delete — category may be in use', Colors.orange);
    }
  }

  // ── Save / Update / Delete ────────────────────────────────────────────────
  Future<void> _saveMaterial(Map<String, dynamic> d) async {
    try {
      final catId = await _categoryId(d['category'] as String);
      await _supabase.from('raw_materials').insert({
        'name':              d['name'],
        'unit':              d['unit'],
        'category_id':       catId,
        'low_stock_level':   d['lowStockLevel'],
        'stock_qty':         d['stock_qty'],
        'is_active':         true,
        'owner_id':          _supabase.auth.currentUser!.id,
      });
      await _fetchMaterials();
    } catch (e) { _snack('Failed to save: $e', Colors.red); }
  }

  Future<void> _updateMaterial(String id, Map<String, dynamic> d) async {
    try {
      final catId = await _categoryId(d['category'] as String);
      await _supabase.from('raw_materials').update({
        'name':            d['name'],
        'unit':            d['unit'],
        'category_id':     catId,
        'low_stock_level': d['lowStockLevel'],
        'stock_qty':       d['stock_qty'],    
      }).eq('id', id);
      await _fetchMaterials();
    } catch (e) { _snack('Failed to update: $e', Colors.red); }
  }

  Future<void> _deleteMaterial(String id) async {
    try {
      await _supabase.from('raw_materials')
          .update({'is_active': false}).eq('id', id);
      await _fetchMaterials();
    } catch (e) { _snack('Failed to delete: $e', Colors.red); }
  }

  // ── UI Helpers ────────────────────────────────────────────────────────────
  void _snack(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg, style: _ts(13)), backgroundColor: color));
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _search.text.toLowerCase();
    if (q.isEmpty) return _materials;
    return _materials.where((m) =>
        (m['name'] as String).toLowerCase().contains(q) ||
        (m['category'] as String).toLowerCase().contains(q)).toList();
  }

  // ── Manage Categories Dialog ──────────────────────────────────────────────
  void _showManageCategories({required StateSetter setModal}) {
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setCat) {
        final ctrl = TextEditingController();
        return AlertDialog(
          backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('Manage Categories', style: _ts(16, w: FontWeight.bold)),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              // Add new
              Row(children: [
                Expanded(child: TextField(
                  controller: ctrl, style: _ts(13),
                  decoration: InputDecoration(
                    hintText: 'e.g. Dairy',
                    hintStyle: _ts(12, color: Colors.grey.shade400),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: kMatGreen, width: 1.5))),
                  onSubmitted: (val) async {
                    if (val.trim().isNotEmpty) {
                      await _supabase.from('material_categories').insert({
                        'name':     val.trim(),
                        'owner_id': _supabase.auth.currentUser!.id,
                      });
                      await _fetchCategories();
                      setCat(() {}); setModal(() {}); ctrl.clear();
                    }
                  },
                )),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () async {
                    if (ctrl.text.trim().isNotEmpty) {
                      await _supabase.from('material_categories').insert({
                        'name':     ctrl.text.trim(),
                        'owner_id': _supabase.auth.currentUser!.id,
                      });
                      await _fetchCategories();
                      setCat(() {}); setModal(() {}); ctrl.clear();
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kMatGreen, foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    elevation: 0),
                  child: const Icon(Icons.add, size: 20)),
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
                              decoration: BoxDecoration(color: kMatGreenBg,
                                  borderRadius: BorderRadius.circular(8)),
                              child: const Icon(Icons.label_outline, color: kMatGreen, size: 18)),
                            title: Text(cat['name'] as String, style: _ts(13)),
                            trailing: GestureDetector(
                              onTap: () {
                                showDialog<void>(context: ctx,
                                  builder: (confirm) => AlertDialog(
                                    backgroundColor: Colors.white,
                                    surfaceTintColor: Colors.transparent,
                                    shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14)),
                                    title: Text('Delete Category',
                                        style: _ts(15, w: FontWeight.bold)),
                                    content: Text(
                                      'Delete "${cat['name']}"?\nMaterials using this will become Uncategorized.',
                                      style: _ts(13, color: Colors.black54)),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(confirm),
                                          child: Text('Cancel',
                                              style: _ts(13, color: Colors.grey.shade600))),
                                      ElevatedButton(
                                        onPressed: () async {
                                          Navigator.pop(confirm);
                                          await _deleteCategory(
                                              cat['id'] as String, cat['name'] as String);
                                          setCat(() {}); setModal(() {});
                                        },
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.red.shade600,
                                          foregroundColor: Colors.white, elevation: 0,
                                          shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(8))),
                                        child: Text('Delete', style: _ts(13))),
                                    ]));
                              },
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(color: Colors.red.shade50,
                                    borderRadius: BorderRadius.circular(8)),
                                child: Icon(Icons.delete_outline, size: 16,
                                    color: Colors.red.shade400))),
                          );
                        }),
              ),
            ]),
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: kMatGreen, foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
              child: Text('Done', style: _ts(13, w: FontWeight.w600))),
          ],
        );
      }),
    );
  }

  // ── Material Dialog ───────────────────────────────────────────────────────
  void _showMaterialDialog({Map<String, dynamic>? existing}) {
    final isEdit = existing != null;
    final nameC  = TextEditingController(text: isEdit ? existing['name'] as String : '');
    final stockC = TextEditingController(
        text: isEdit ? (existing['stock_qty'] as double).toStringAsFixed(0) : '');
    final lowC   = TextEditingController(
        text: isEdit ? (existing['low_stock_level'] as double).toStringAsFixed(0) : '');

    String unit     = isEdit ? existing['unit'] as String : 'kg';
    String? category = isEdit ? existing['category'] as String : null;
    bool   saving   = false;

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) => Dialog(
        backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [

            // Title
            Row(children: [
              Container(width: 42, height: 42,
                decoration: BoxDecoration(color: kMatGreenBg,
                    borderRadius: BorderRadius.circular(12)),
                child: const Icon(Icons.science_outlined, color: kMatGreen, size: 22)),
              const SizedBox(width: 12),
              Text(isEdit ? 'Edit Material' : 'Add Raw Material',
                  style: _ts(18, w: FontWeight.bold)),
            ]),
            const SizedBox(height: 20),

            // Name
            _label('Material Name'), const SizedBox(height: 6),
            _field(nameC, 'e.g. All-purpose Flour'),
            const SizedBox(height: 16),

            // Category + Manage
            Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              _label('Category'),
              GestureDetector(
                onTap: () => _showManageCategories(setModal: setS),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.settings_outlined, size: 13,
                      color: kMatGreen.withOpacity(0.8)),
                  const SizedBox(width: 4),
                  Text('Manage', style: _ts(11, w: FontWeight.w600, color: kMatGreen)
                      .copyWith(decoration: TextDecoration.underline)),
                ])),
            ]),
            const SizedBox(height: 6),
            Container(
              height: 44, padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300),
                  borderRadius: BorderRadius.circular(10)),
              child: DropdownButtonHideUnderline(child: DropdownButton<String>(
                value: _categories.any((c) => c['name'] == category) ? category : null,
                hint: Text('Select category', style: _ts(12, color: Colors.grey.shade400)),
                isExpanded: true,
                icon: const Icon(Icons.keyboard_arrow_down, size: 18),
                style: _ts(13, color: Colors.black87),
                items: _categories.map((c) => DropdownMenuItem(
                    value: c['name'] as String,
                    child: Text(c['name'] as String, style: _ts(13)))).toList(),
                onChanged: (v) => setS(() => category = v),
              ))),
            const SizedBox(height: 16),


              Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _label('Unit'), const SizedBox(height: 6),
                  Container(
                    height: 44, padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300),
                        borderRadius: BorderRadius.circular(10)),
                    child: DropdownButtonHideUnderline(child: DropdownButton<String>(
                      value: unit, isExpanded: true,
                      icon: const Icon(Icons.keyboard_arrow_down, size: 18),
                      style: _ts(13, color: Colors.black87),
                      items: _units.map((u) =>
                          DropdownMenuItem(value: u, child: Text(u, style: _ts(13)))).toList(),
                      onChanged: (v) => setS(() => unit = v ?? unit),
                    ))),
                ])),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _label('Quantity ($unit)'), const SizedBox(height: 6),
                  _numField(stockC, '0.00'),   // note: no prefix
                ])),
              ]),
            // Low stock alert
            _label('Low Stock Alert Level'), const SizedBox(height: 6),
            Row(children: [
              Expanded(child: _numField(lowC, 'e.g. 5')),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(color: kMatGreenBg,
                    borderRadius: BorderRadius.circular(10)),
                child: Text(unit,
                    style: _ts(13, w: FontWeight.w600, color: kMatGreen))),
            ]),
            const SizedBox(height: 6),
            Row(children: [
              Icon(Icons.info_outline, size: 12, color: kMatGreen.withOpacity(0.7)),
              const SizedBox(width: 4),
              Text('Alert when stock falls below this level',
                  style: _ts(11, color: kMatGreen.withOpacity(0.8))
                      .copyWith(fontStyle: FontStyle.italic)),
            ]),
            const SizedBox(height: 24),

            // Actions
            Row(children: [
              Expanded(child: OutlinedButton(
                onPressed: () => Navigator.pop(ctx),
                style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side: BorderSide(color: Colors.grey.shade300),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10))),
                child: Text('Cancel', style: _ts(14, color: Colors.black54)))),
              const SizedBox(width: 12),
              Expanded(child: ElevatedButton(
                onPressed: saving ? null : () async {
                  if (nameC.text.trim().isEmpty) {
                    _snack('Please enter a material name', Colors.orange); return;
                  }
                  if (category == null) {
                    _snack('Please select a category', Colors.orange); return;
                  }
                  setS(() => saving = true);
                  final data = {
                    'name':          nameC.text.trim(),
                    'unit':          unit,
                    'category':      category!,
                    'stock_qty': double.tryParse(stockC.text.trim()) ?? 0.0,
                    'lowStockLevel': double.tryParse(lowC.text.trim())  ?? 0.0,
                  };
                  if (isEdit) {
                    await _updateMaterial(existing['id'] as String, data);
                  } else {
                    await _saveMaterial(data);
                  }
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                style: ElevatedButton.styleFrom(
                    backgroundColor: kMatGreen, foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                    elevation: 0),
                child: saving
                    ? const SizedBox(height: 18, width: 18,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : Text(isEdit ? 'Update' : 'Save Material',
                        style: _ts(14, w: FontWeight.w600)))),
            ]),
          ]),
        ),
      )));
  }

  void _confirmDelete(String id, String name) =>
      showDialog<void>(context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('Remove Material', style: _ts(16, w: FontWeight.bold)),
          content: Text('Remove "$name" from your materials?\nThis cannot be undone.',
              style: _ts(13, color: Colors.black54)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx),
                child: Text('Cancel', style: _ts(13, color: Colors.grey.shade600))),
            ElevatedButton(
              onPressed: () async { Navigator.pop(ctx); await _deleteMaterial(id); },
              style: ElevatedButton.styleFrom(backgroundColor: Colors.red.shade600,
                  foregroundColor: Colors.white, elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
              child: Text('Remove', style: _ts(13))),
          ]));

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF5F5F5),
    body: SafeArea(child: Stack(children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const SizedBox(height: 24),

          // Header
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Raw Materials',
                  style: _ts(26, w: FontWeight.w800, color: const Color(0xFF1A2D3D))
                      .copyWith(letterSpacing: -0.5, height: 1.1)),
              const SizedBox(height: 2),
              Text('Ingredients & supplies',
                  style: _ts(12, color: Colors.grey.shade500)),
            ])),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: kMatGreenBg,
                  borderRadius: BorderRadius.circular(20)),
              child: Text('${_materials.length} items',
                  style: _ts(12, w: FontWeight.w600, color: kMatGreen))),
            if (_materials.any((m) => m['isOut'] as bool)) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: const Color(0xFFFFEEEE),
                    borderRadius: BorderRadius.circular(20)),
                child: Text(
                  '${_materials.where((m) => m['isOut'] as bool).length} out',
                  style: _ts(12, w: FontWeight.w600,
                      color: const Color(0xFFB91C1C)))),
            ],
          ]),
          const SizedBox(height: 14),

          // Search
          Container(
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white, borderRadius: BorderRadius.circular(24),
              border: Border.all(color: const Color(0xFFE0E4E8)),
              boxShadow: [BoxShadow(color: kMatGreen.withOpacity(0.07),
                  blurRadius: 8, offset: const Offset(0, 2))],
            ),
            child: TextField(
              controller: _search, onChanged: (_) => setState(() {}),
              style: _ts(13),
              decoration: InputDecoration(
                hintText: 'Search materials...',
                hintStyle: _ts(13, color: Colors.grey.shade400),
                filled: true, fillColor: Colors.transparent,
                prefixIcon: Padding(padding: const EdgeInsets.only(left: 4),
                    child: Icon(Icons.search_rounded,
                        color: Colors.grey.shade400, size: 20)),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none),
                enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: BorderSide.none),
                focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(24),
                    borderSide: const BorderSide(color: kMatGreen, width: 1.5)),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // List
          Expanded(child: _loading
              ? const Center(child: CircularProgressIndicator(color: kMatGreen))
              : _error != null
                  ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(_error!, style: _ts(13, color: Colors.red)),
                      const SizedBox(height: 12),
                      ElevatedButton(onPressed: _fetchMaterials,
                          style: ElevatedButton.styleFrom(
                              backgroundColor: kMatGreen),
                          child: Text('Retry', style: _ts(13, color: Colors.white))),
                    ]))
                  : _filtered.isEmpty
                      ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Container(width: 64, height: 64,
                            decoration: const BoxDecoration(
                                color: kMatGreenBg, shape: BoxShape.circle),
                            child: const Icon(Icons.science_outlined,
                                size: 28, color: kMatGreen)),
                          const SizedBox(height: 14),
                          Text('No materials yet',
                              style: _ts(15, w: FontWeight.w700,
                                  color: const Color(0xFF1A2D3D))),
                          const SizedBox(height: 4),
                          Text('Tap + to add your first ingredient',
                              style: _ts(12, color: Colors.grey.shade500)),
                        ]))
                      : ListView.builder(
                          padding: const EdgeInsets.only(bottom: 130),
                          itemCount: _filtered.length,
                          itemBuilder: (_, i) => _buildCard(_filtered[i]))),
        ]),
      ),
      NotchedNavBar(
        selectedIndex: _selectedIndex,
        onTap: (i) => setState(() => _selectedIndex = i),
        onFabTap: () => _showMaterialDialog(),
      ),
    ])),
  );

  // ── Material Card ─────────────────────────────────────────────────────────
  Widget _buildCard(Map<String, dynamic> m) {
    final isOut = m['isOut'] as bool;
    final isLow = m['isLow'] as bool;
    final qty   = m['stock_qty'] as double;
    final low   = m['low_stock_level'] as double;
    final unit  = m['unit'] as String;

    final Color sfg = isOut ? const Color(0xFFB91C1C)
        : isLow ? const Color(0xFFCC5500) : kMatGreen;
    final Color sbg = isOut ? const Color(0xFFFFEEEE)
        : isLow ? const Color(0xFFFFF0E6) : kMatGreenBg;
    final String slbl = isOut ? 'Out of Stock'
        : isLow ? 'Low Stock' : 'In Stock';

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: Colors.white, borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.grey.shade200,
            blurRadius: 6, offset: const Offset(0, 3))],
        border: isOut
            ? Border.all(color: const Color(0xFFC62828).withOpacity(0.3), width: 1.2)
            : isLow
                ? Border.all(color: const Color(0xFFCC5500).withOpacity(0.3), width: 1.2)
                : null,
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 52, height: 52,
            decoration: BoxDecoration(color: kMatGreenBg,
                borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.science_outlined, color: kMatGreen, size: 26)),
          const SizedBox(width: 14),

          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m['name'] as String,
                style: _ts(16, w: FontWeight.bold, color: const Color(0xFF1A2D3D))),
            const SizedBox(height: 3),
            Text(m['category'] as String, style: _ts(12, color: Colors.grey.shade500)),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              _chip(slbl, sbg, sfg),
              _chip('${qty % 1 == 0 ? qty.toInt() : qty.toStringAsFixed(1)} $unit',
                  const Color(0xFFE8F2FA), const Color(0xFF1D6FA4)),
              if (low > 0)
                _chip('Alert < ${low % 1 == 0 ? low.toInt() : low} $unit',
                    const Color(0xFFFFF8E1), const Color(0xFFF57F17)),
            ]),
          ])),

          PopupMenuButton<String>(
            padding: EdgeInsets.zero,
            icon: Icon(Icons.more_vert, size: 20, color: Colors.grey.shade400),
            color: Colors.white, surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            onSelected: (v) {
              if (v == 'edit')   _showMaterialDialog(existing: m);
              if (v == 'delete') _confirmDelete(m['id'] as String, m['name'] as String);
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'edit', child: Row(children: [
                const Icon(Icons.edit_outlined, size: 16, color: kMatGreen),
                const SizedBox(width: 8),
                Text('Edit', style: _ts(13))])),
              PopupMenuItem(value: 'delete', child: Row(children: [
                Icon(Icons.delete_outline, size: 16, color: Colors.red.shade400),
                const SizedBox(width: 8),
                Text('Delete', style: _ts(13, color: Colors.red.shade400))])),
            ],
          ),
        ]),
      ),
    );
  }
}