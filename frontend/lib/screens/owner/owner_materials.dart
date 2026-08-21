// lib/screens/owner/materials_screen.dart
// UI-only — all data logic lives in AppProvider / models.dart

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../models.dart';
import '../../providers/app_provider.dart';
import  '../../main.dart';
// ── Constants ─────────────────────────────────────────────────────────────────
const Color kMatGreen    = kPrimary;
const Color kMatGreenBg  = kSurface;
const Color kMatBorder   = kPrimaryLight;
const Color kMatError    = kError;
const Color kMatWarning  = kWarning;
const Color kMatTextDark = kTextDark;
const Color kMatTextMid  = kTextMid;
const List<String> _units = [
  'kg', 'g', 'L', 'mL', 'pcs', 'bag', 'sack', 'box', 'pack', 'bottle',
];

// ── Style helpers ─────────────────────────────────────────────────────────────
TextStyle _ts(double size, {FontWeight w = FontWeight.normal, Color? color}) =>
    TextStyle(fontSize: size, fontWeight: w, color: color, fontFamily: 'Poppins');

InputDecoration _matDeco(String hint, {IconData? icon}) => InputDecoration(
  hintText: hint,
  hintStyle: _ts(12, color: Colors.grey.shade400),
  prefixIcon: icon != null ? Icon(icon, size: 17, color: kMatGreen) : null,
  filled: true, fillColor: kMatGreenBg,
  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
  border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: kMatBorder)),
  enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: kMatBorder)),
  focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: kMatGreen, width: 1.5)),
  errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: kMatError, width: 1.5)),
);

Widget _sectionLabel(String t) =>
    Text(t, style: _ts(11, w: FontWeight.w600, color: kMatTextMid));

// ── Screen ────────────────────────────────────────────────────────────────────
class  OwnerMaterialsScreen extends StatefulWidget {
  const OwnerMaterialsScreen({super.key});
  @override
  State<OwnerMaterialsScreen> createState() => _OwnerMaterialsScreenState();
}

class _OwnerMaterialsScreenState extends State<OwnerMaterialsScreen> {
  String _search      = '';
  bool   _gridView    = true;
  String _stockFilter = 'all'; // all | instock | low | out

  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      if (!mounted) return;
      final app = context.read<AppProvider>();
      app.loadCategories();
      app.loadMaterials();
    });
  }

  // ── Snack ─────────────────────────────────────────────────────────────────
  void _snack(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        Icon(color == kMatError ? Icons.error_outline : Icons.check_circle_outline,
            color: Colors.white),
        const SizedBox(width: 10),
        Expanded(child: Text(msg, style: _ts(13))),
      ]),
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.all(16),
    ));
  }

  // ── Filter ────────────────────────────────────────────────────────────────
  List<RawMaterial> _filtered(List<RawMaterial> all) {
    var list = all.where((m) =>
        m.name.toLowerCase().contains(_search.toLowerCase()) ||
        m.category.toLowerCase().contains(_search.toLowerCase())).toList();
    switch (_stockFilter) {
      case 'instock': list = list.where((m) => !m.isOut && !m.isLow).toList(); break;
      case 'low':     list = list.where((m) =>  m.isLow).toList(); break;
      case 'out':     list = list.where((m) =>  m.isOut).toList(); break;
    }
    return list;
  }

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final app      = context.watch<AppProvider>();
    final all      = app.materials;
    final filtered = _filtered(all);
    final outCount = all.where((m) => m.isOut).length;
    final lowCount = all.where((m) => m.isLow).length;

    return Scaffold(
      backgroundColor: const Color(0xFFF3F6F4),
      appBar: AppBar(
        backgroundColor: kMatGreen,
        title: const Text('Raw Materials',
            style: TextStyle(fontWeight: FontWeight.bold,
                color: Colors.white, fontFamily: 'Poppins')),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(
            icon: Icon(_gridView ? Icons.view_list_rounded : Icons.grid_view_rounded),
            tooltip: _gridView ? 'List view' : 'Grid view',
            onPressed: () => setState(() => _gridView = !_gridView),
          ),
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              app.loadCategories();
              app.loadMaterials();
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showMaterialDialog(),
        backgroundColor: kMatGreen,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.add),
        label: Text('Add Material', style: _ts(13, w: FontWeight.w600, color: Colors.white)),
      ),
      body: Column(children: [
        // ── Search ────────────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: TextField(
            onChanged: (v) => setState(() => _search = v),
            style: _ts(13),
            decoration: InputDecoration(
              hintText: 'Search materials or categories...',
              hintStyle: _ts(13, color: Colors.grey.shade400),
              prefixIcon: const Icon(Icons.search, color: kMatGreen),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: kMatBorder, width: 1.5)),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: const BorderSide(color: kMatGreen, width: 2)),
              filled: true, fillColor: Colors.white, isDense: true,
            ),
          ),
        ),

        // ── Filter chips ──────────────────────────────────────────────────
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              _MatFilterChip(label: 'All (${all.length})',       value: 'all',     current: _stockFilter, onTap: (v) => setState(() => _stockFilter = v)),
              _MatFilterChip(label: 'In Stock',                  value: 'instock', current: _stockFilter, onTap: (v) => setState(() => _stockFilter = v)),
              _MatFilterChip(label: 'Low Stock ($lowCount)',     value: 'low',     current: _stockFilter, onTap: (v) => setState(() => _stockFilter = v), warn: lowCount > 0),
              _MatFilterChip(label: 'Out of Stock ($outCount)',  value: 'out',     current: _stockFilter, onTap: (v) => setState(() => _stockFilter = v), danger: outCount > 0),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // ── Count + alert ─────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
              decoration: BoxDecoration(
                  color: kMatGreenBg,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: kMatBorder)),
              child: Text('${filtered.length} material${filtered.length == 1 ? '' : 's'}',
                  style: _ts(12, w: FontWeight.w600, color: kMatGreen)),
            ),
            if (outCount > 0) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(
                    color: const Color(0xFFFFEBEE),
                    borderRadius: BorderRadius.circular(20)),
                child: Row(children: [
                  const Icon(Icons.warning_amber, color: kMatError, size: 12),
                  const SizedBox(width: 4),
                  Text('$outCount out of stock',
                      style: _ts(11, w: FontWeight.w600, color: kMatError)),
                ]),
              ),
            ],
          ]),
        ),

        // ── Content ───────────────────────────────────────────────────────
        Expanded(
          child: app.loadingMats
              ? const Center(child: CircularProgressIndicator(color: kMatGreen))
              : app.materialsError != null
                  ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(app.materialsError!, style: _ts(13, color: kMatError)),
                      const SizedBox(height: 12),
                      ElevatedButton(
                          onPressed: () => app.loadMaterials(),
                          style: ElevatedButton.styleFrom(backgroundColor: kMatGreen),
                          child: Text('Retry', style: _ts(13, color: Colors.white))),
                    ]))
                  : filtered.isEmpty
                      ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.science_outlined, size: 56, color: kMatGreen),
                          const SizedBox(height: 12),
                          Text(
                            _stockFilter == 'out'
                                ? 'No out-of-stock materials! 🎉'
                                : 'No materials found.',
                            style: _ts(14, color: Colors.grey.shade600)),
                        ]))
                      : _gridView
                          ? _MatGrid(
                              materials: filtered,
                              onEdit:   (m) => _showMaterialDialog(existing: m),
                              onDelete: (m) => _confirmDelete(m.id, m.name),
                            )
                          : _MatList(
                              materials: filtered,
                              onEdit:   (m) => _showMaterialDialog(existing: m),
                              onDelete: (m) => _confirmDelete(m.id, m.name),
                            ),
        ),
      ]),
    );
  }

  // ── Confirm Delete ────────────────────────────────────────────────────────
  void _confirmDelete(String id, String name) {
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(children: [
          const Icon(Icons.delete_outline, color: kMatError),
          const SizedBox(width: 8),
          Text('Remove Material', style: _ts(16, w: FontWeight.bold)),
        ]),
        content: RichText(
          text: TextSpan(style: _ts(13, color: kMatTextMid), children: [
            const TextSpan(text: 'Remove '),
            TextSpan(text: '"$name"',
                style: _ts(13, w: FontWeight.bold, color: kMatGreen)),
            const TextSpan(text: '? This cannot be undone.'),
          ]),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text('Cancel', style: _ts(13, color: kMatTextMid))),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
                backgroundColor: kMatError, foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
            icon: const Icon(Icons.delete_outline, size: 18),
            label: Text('Remove', style: _ts(13)),
            onPressed: () async {
              Navigator.pop(context);
              final ok = await context.read<AppProvider>().archiveMaterial(id);
              _snack(ok ? '"$name" removed.' : 'Failed to remove material.', 
                     ok ? kMatGreen : kMatError);
            },
          ),
        ],
      ),
    );
  }

  // ── Manage Categories Dialog ──────────────────────────────────────────────
  void _showManageCategories({required StateSetter setModal}) {
    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setCat) {
        final app  = context.read<AppProvider>();
        final ctrl = TextEditingController();

        Future<void> addCat() async {
          if (ctrl.text.trim().isEmpty) return;
          await app.addCategory(ctrl.text.trim());
          ctrl.clear();
          setCat(() {}); setModal(() {});
        }

        return AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          insetPadding: const EdgeInsets.symmetric(horizontal: 350, vertical: 100),
          title: Text('Manage Categories', style: _ts(16, w: FontWeight.bold)),
          content: SizedBox(
            width: 400,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              // Add row
              Row(children: [
                Expanded(child: TextField(
                  controller: ctrl, style: _ts(13),
                  decoration: _matDeco('e.g. Dairy'),
                  onSubmitted: (_) => addCat(),
                )),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: addCat,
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

              // List
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: app.categories.isEmpty
                    ? Center(child: Text('No categories yet',
                        style: _ts(13, color: Colors.grey.shade400)))
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: app.categories.length,
                        itemBuilder: (_, i) {
                          final cat = app.categories[i];
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                            leading: Container(
                              width: 36, height: 36,
                              decoration: BoxDecoration(color: kMatGreenBg,
                                  borderRadius: BorderRadius.circular(8)),
                              child: const Icon(Icons.label_outline,
                                  color: kMatGreen, size: 18)),
                            title: Text(cat.name, style: _ts(13)),
                            trailing: GestureDetector(
                              onTap: () => showDialog<void>(
                                context: ctx,
                                builder: (confirm) => AlertDialog(
                                  backgroundColor: Colors.white,
                                  surfaceTintColor: Colors.transparent,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14)),
                                  title: Text('Delete Category',
                                      style: _ts(15, w: FontWeight.bold)),
                                  content: Text(
                                    'Delete "${cat.name}"?\n'
                                    'Materials using this will become Uncategorized.',
                                    style: _ts(13, color: Colors.black54)),
                                  actions: [
                                    TextButton(
                                        onPressed: () => Navigator.pop(confirm),
                                        child: Text('Cancel',
                                            style: _ts(13, color: Colors.grey.shade600))),
                                    ElevatedButton(
                                      onPressed: () async {
                                        Navigator.pop(confirm);
                                        final ok = await app.deleteCategory(cat.id, cat.name);
                                        if (!ok) {
                                          _snack('Cannot delete — category may be in use',
                                              kMatWarning);
                                        }
                                        setCat(() {}); setModal(() {});
                                      },
                                      style: ElevatedButton.styleFrom(
                                          backgroundColor: kMatError,
                                          foregroundColor: Colors.white,
                                          elevation: 0,
                                          shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(8))),
                                      child: Text('Delete', style: _ts(13))),
                                  ])),
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(color: Colors.red.shade50,
                                    borderRadius: BorderRadius.circular(8)),
                                child: Icon(Icons.delete_outline,
                                    size: 16, color: Colors.red.shade400))),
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
void _showMaterialDialog({RawMaterial? existing}) {
  final isEdit  = existing != null;
  final nameC   = TextEditingController(text: isEdit ? existing.name : '');
  final stockC  = TextEditingController(
      text: isEdit ? existing.stockQty.toStringAsFixed(0) : '');
  final lowC    = TextEditingController(
      text: isEdit ? existing.lowStockLevel.toStringAsFixed(0) : '');
  final formKey = GlobalKey<FormState>();
  DateTime? expiryDate = isEdit ? existing?.expiryDate : null;
  String  unit     = isEdit ? existing.unit : 'kg';
  String? category = isEdit ? existing.category : null;
  bool    saving   = false;

  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (dialogCtx) => StatefulBuilder(builder: (dialogCtx, setS) {
      final app = context.read<AppProvider>();

      Future<void> handleSave() async {
        if (!formKey.currentState!.validate()) return;
        if (category == null) {
          _snack('Please select a category', kMatWarning); return;
        }
        setS(() => saving = true);
        final data = {
          'name':          nameC.text.trim(),
          'unit':          unit,
          'category':      category!,
          'stock_qty':     double.tryParse(stockC.text.trim()) ?? 0.0,
          'lowStockLevel': double.tryParse(lowC.text.trim())   ?? 0.0,
          'expiry_date':   expiryDate?.toIso8601String().split('T').first,
        };
        final bool ok;
        if (isEdit) {
          ok = await app.updateMaterial(existing.id, data);
        } else {
          ok = await app.addMaterial(data);
        }
        if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
        _snack(
          ok ? (isEdit ? '"${data['name']}" updated.' : '"${data['name']}" added.')
             : (app.materialsError ?? 'Save failed.'),
          ok ? kMatGreen : kMatError,
        );
      }

      return Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 300, vertical: 60),
        child: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [

              // ── Header ──────────────────────────────────────────────────
              Container(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
                decoration: BoxDecoration(
                  color: existing?.isOut == true ? kMatError : kMatGreen,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                ),
                child: Row(children: [
                  Container(
                    width: 40, height: 40,
                    decoration: BoxDecoration(
                        color: Colors.white.withOpacity(0.2),
                        borderRadius: BorderRadius.circular(10)),
                    child: Icon(
                        isEdit ? Icons.edit_outlined : Icons.science_outlined,
                        color: Colors.white, size: 20)),
                  const SizedBox(width: 12),
                  Expanded(child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(isEdit ? 'Edit Material' : 'Add Raw Material',
                        style: const TextStyle(fontSize: 16,
                            fontWeight: FontWeight.w700, color: Colors.white,
                            fontFamily: 'Poppins')),
                    Text(isEdit ? 'Update material details' : 'Fill in the material details below',
                        style: TextStyle(fontSize: 11,
                            color: Colors.white.withOpacity(0.8),
                            fontFamily: 'Poppins')),
                  ])),
                  if (saving)
                    const SizedBox(width: 20, height: 20,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2)),
                ]),
              ),

              // ── Body ────────────────────────────────────────────────────
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── Name ────────────────────────────────────────────────────────
                        _sectionLabel('Material Name *'),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: nameC,
                          style: _ts(13),
                          validator: (v) => v == null || v.trim().isEmpty ? 'Required' : null,
                          autovalidateMode: AutovalidateMode.onUserInteraction,
                          decoration: _matDeco('e.g. All-purpose Flour', icon: Icons.label_outline),
                        ),
                        const SizedBox(height: 14),

                        // ── Category ─────────────────────────────────────────────────────
                        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                          _sectionLabel('Category *'),
                          GestureDetector(
                            onTap: () => _showManageCategories(setModal: setS),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(Icons.tune_rounded, size: 11, color: kMatGreen.withOpacity(0.8)),
                              const SizedBox(width: 3),
                              Text('Manage',
                                  style: _ts(11, w: FontWeight.w600, color: kMatGreen)
                                      .copyWith(decoration: TextDecoration.underline)),
                            ]),
                          ),
                        ]),
                        const SizedBox(height: 6),
                        Container(
                          height: 46,
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          decoration: BoxDecoration(
                              color: kMatGreenBg,
                              border: Border.all(color: kMatBorder),
                              borderRadius: BorderRadius.circular(10)),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              value: app.categories.any((c) => c.name == category) ? category : null,
                              hint: Text('Select category', style: _ts(12, color: Colors.grey.shade400)),
                              isExpanded: true,
                              icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
                              style: _ts(13, color: Colors.black87),
                              items: app.categories.map((c) => DropdownMenuItem(
                                  value: c.name, child: Text(c.name, style: _ts(13)))).toList(),
                              onChanged: (v) => setS(() => category = v),
                            )),
                        ),
                        const SizedBox(height: 14),

                        // ── Unit + Stock side by side ─────────────────────────────────────
                        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _sectionLabel('Unit'),
                              const SizedBox(height: 6),
                              Container(
                                height: 46,
                                padding: const EdgeInsets.symmetric(horizontal: 12),
                                decoration: BoxDecoration(
                                    color: kMatGreenBg,
                                    border: Border.all(color: kMatBorder),
                                    borderRadius: BorderRadius.circular(10)),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: unit, isExpanded: true,
                                    icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
                                    style: _ts(13, color: Colors.black87),
                                    items: _units.map((u) => DropdownMenuItem(
                                        value: u, child: Text(u, style: _ts(13)))).toList(),
                                    onChanged: (v) => setS(() => unit = v ?? unit),
                                  )),
                              ),
                            ],
                          )),
                          const SizedBox(width: 12),
                          Expanded(child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _sectionLabel('Stock Quantity'),
                              const SizedBox(height: 6),
                              TextFormField(
                                controller: stockC,
                                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}'))],
                                style: _ts(13, w: isEdit ? FontWeight.w600 : FontWeight.normal),
                                decoration: _matDeco('0', icon: Icons.inventory_2_outlined),
                              ),
                              if (isEdit) ...[
                                const SizedBox(height: 4),
                                Row(children: [
                                  Icon(Icons.info_outline, size: 11, color: kMatWarning),
                                  const SizedBox(width: 4),
                                  Expanded(child: Text('Only change to correct errors',
                                      style: _ts(10, color: kMatWarning))),
                                ]),
                              ],
                            ],
                          )),
                        ]),
                        const SizedBox(height: 14),

                        // ── Low Stock Alert ───────────────────────────────────────────────
                        _sectionLabel('Low Stock Alert'),
                        const SizedBox(height: 6),
                        Row(children: [
                          Expanded(child: TextFormField(
                            controller: lowC,
                            keyboardType: const TextInputType.numberWithOptions(decimal: true),
                            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}'))],
                            style: _ts(13),
                            decoration: _matDeco('e.g. 5', icon: Icons.notifications_outlined),
                          )),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
                            decoration: BoxDecoration(
                                color: kMatGreenBg,
                                border: Border.all(color: kMatBorder),
                                borderRadius: BorderRadius.circular(10)),
                            child: Text(unit, style: _ts(12, w: FontWeight.w600, color: kMatGreen))),
                        ]),
                        const SizedBox(height: 4),
                        Row(children: [
                          Icon(Icons.info_outline, size: 11, color: kMatGreen.withOpacity(0.7)),
                          const SizedBox(width: 4),
                          Text('Alert when stock falls below this level',
                              style: _ts(10, color: kMatGreen.withOpacity(0.8))
                                  .copyWith(fontStyle: FontStyle.italic)),
                        ]),
                        const SizedBox(height: 14),
                        _sectionLabel('Expiry Date (optional)'),
                        const SizedBox(height: 6),
                        GestureDetector(
                          onTap: () async {
                            final picked = await showDatePicker(
                              context: dialogCtx,
                              initialDate: expiryDate ?? DateTime.now().add(const Duration(days: 30)),
                              firstDate: DateTime.now(),
                              lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
                              builder: (context, child) => Theme(
                                data: Theme.of(context).copyWith(
                                  colorScheme: const ColorScheme.light(primary: kMatGreen),
                                ),
                                child: child!,
                              ),
                            );
                            if (picked != null) setS(() => expiryDate = picked);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
                            decoration: BoxDecoration(
                              color: kMatGreenBg,
                              border: Border.all(color: expiryDate == null ? kMatBorder : kMatGreen),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(children: [
                              Icon(Icons.calendar_today_outlined, size: 16,
                                  color: expiryDate == null ? Colors.grey : kMatGreen),
                              const SizedBox(width: 10),
                              Expanded(child: Text(
                                expiryDate == null
                                    ? 'Set expiry date'
                                    : 'Expires: ${expiryDate!.day}/${expiryDate!.month}/${expiryDate!.year}',
                                style: _ts(13, color: expiryDate == null
                                    ? Colors.grey.shade400 : kMatGreen),
                              )),
                              if (expiryDate != null)
                                GestureDetector(
                                  onTap: () => setS(() => expiryDate = null),
                                  child: const Icon(Icons.close, size: 16, color: Colors.grey),
                                ),
                            ]),
                          ),
                        ),
                        // ── Category chips ────────────────────────────────────────────────
                        if (app.categories.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          const Divider(height: 1),
                          const SizedBox(height: 12),
                          _sectionLabel('Quick Select Category'),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 6, runSpacing: 6,
                            children: app.categories.map((c) {
                              final selected = c.name == category;
                              return GestureDetector(
                                onTap: () => setS(() => category = c.name),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                  decoration: BoxDecoration(
                                    color: selected ? kMatGreen : kMatGreenBg,
                                    borderRadius: BorderRadius.circular(20),
                                    border: Border.all(color: selected ? kMatGreen : kMatBorder),
                                    boxShadow: selected ? [
                                      BoxShadow(color: kMatGreen.withOpacity(0.3),
                                          blurRadius: 6, offset: const Offset(0, 2))
                                    ] : [],
                                  ),
                                  child: Text(c.name,
                                      style: _ts(12, w: FontWeight.w500,
                                          color: selected ? Colors.white : kMatGreen)),
                                ),
                              );
                            }).toList(),
                          ),
                        ],

                        const SizedBox(height: 24),

                        // ── Actions ───────────────────────────────────────────────────────
                        Row(children: [
                          Expanded(child: OutlinedButton(
                            onPressed: saving ? null : () => Navigator.of(dialogCtx).pop(),
                            style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                side: BorderSide(color: kMatBorder),
                                foregroundColor: kMatTextMid,
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                            child: Text('Cancel', style: _ts(13, w: FontWeight.w600)),
                          )),
                          const SizedBox(width: 12),
                          Expanded(child: ElevatedButton(
                            onPressed: saving ? null : handleSave,
                            style: ElevatedButton.styleFrom(
                                backgroundColor: kMatGreen,
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                elevation: 0),
                            child: saving
                                ? const SizedBox(width: 18, height: 18,
                                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                                : Text(isEdit ? 'Save Changes' : 'Add Material',
                                    style: _ts(13, w: FontWeight.w600)),
                          )),
                        ]),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }),
  );
}
}

// ─── Filter Chip ──────────────────────────────────────────────────────────────
class _MatFilterChip extends StatelessWidget {
  final String label, value, current;
  final ValueChanged<String> onTap;
  final bool warn, danger;
  const _MatFilterChip({
    required this.label, required this.value, required this.current,
    required this.onTap, this.warn = false, this.danger = false,
  });

  @override
  Widget build(BuildContext context) {
    final selected  = value == current;
    final Color bg  = selected ? kMatGreen
        : danger ? const Color(0xFFFFEBEE)
        : warn   ? const Color(0xFFFFF3E0)
        : Colors.white;
    final Color fg  = selected ? Colors.white
        : danger ? kMatError
        : warn   ? kMatWarning
        : kMatTextMid;
    final Color bdr = selected ? kMatGreen
        : danger ? kMatError
        : warn   ? kMatWarning
        : kMatBorder;

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () => onTap(value),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: bdr, width: selected ? 0 : 1.2),
          ),
          child: Text(label, style: _ts(12, w: FontWeight.w600, color: fg)),
        ),
      ),
    );
  }
}

// ─── Grid View ────────────────────────────────────────────────────────────────
class _MatGrid extends StatelessWidget {
  final List<RawMaterial> materials;
  final ValueChanged<RawMaterial> onEdit, onDelete;
  const _MatGrid({required this.materials, required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context) => GridView.builder(
    padding: const EdgeInsets.fromLTRB(14, 4, 14, 100),
    gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
      maxCrossAxisExtent: 200,
      crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 0.82,
    ),
    itemCount: materials.length,
    itemBuilder: (_, i) => _MatGridCard(
      material: materials[i],
      onEdit:   () => onEdit(materials[i]),
      onDelete: () => onDelete(materials[i]),
    ),
  );
}

class _MatGridCard extends StatelessWidget {
  final RawMaterial material;
  final VoidCallback onEdit, onDelete;
  const _MatGridCard({required this.material, required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final m    = material;
    final qty  = m.stockQty;
    final unit = m.unit;

    final Color borderColor = m.isOut ? kMatError.withAlpha(80)
        : m.isLow ? kMatWarning.withAlpha(80) : kMatBorder;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: m.isOut || m.isLow ? 1.5 : 1),
        boxShadow: const [BoxShadow(
            color: Color(0x12000000), blurRadius: 8, offset: Offset(0, 3))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [

        // Icon area + status banner
        Expanded(child: Stack(children: [
          Container(
            decoration: const BoxDecoration(
              color: kMatGreenBg,
              borderRadius: BorderRadius.vertical(top: Radius.circular(13)),
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.science_outlined, color: kMatGreen, size: 36),
          ),
          if (m.isOut)
            Positioned(bottom: 0, left: 0, right: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 3),
                color: kMatError.withAlpha(220),
                alignment: Alignment.center,
                child: const Text('OUT OF STOCK',
                    style: TextStyle(color: Colors.white, fontSize: 9,
                        fontWeight: FontWeight.bold, fontFamily: 'Poppins')),
              ))
          else if (m.isLow)
            Positioned(bottom: 0, left: 0, right: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 3),
                color: kMatWarning.withAlpha(220),
                alignment: Alignment.center,
                child: Text(
                  'LOW: ${qty % 1 == 0 ? qty.toInt() : qty.toStringAsFixed(1)} $unit',
                    style: const TextStyle(color: Colors.white, fontSize: 9,
                        fontWeight: FontWeight.bold, fontFamily: 'Poppins')),
              )),
        ])),

        // Info + actions
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(m.name,
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold,
                    color: kMatTextDark, fontFamily: 'Poppins'),
                maxLines: 1, overflow: TextOverflow.ellipsis),
            Text(m.category,
                style: const TextStyle(fontSize: 10, color: kMatTextMid,
                    fontFamily: 'Poppins'),
                maxLines: 1, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: m.isOut ? const Color(0xFFFFEBEE)
                    : m.isLow ? const Color(0xFFFFF3E0) : kMatGreenBg,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                m.isOut ? 'Out of Stock'
                    : '${qty % 1 == 0 ? qty.toInt() : qty.toStringAsFixed(1)} $unit',
                style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold,
                    fontFamily: 'Poppins',
                    color: m.isOut ? kMatError : m.isLow ? kMatWarning : kMatGreen),
              ),
            ),
            const SizedBox(height: 6),
            Row(children: [
              Expanded(child: GestureDetector(
                onTap: onEdit,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  decoration: BoxDecoration(
                      color: kMatGreen, borderRadius: BorderRadius.circular(7)),
                  alignment: Alignment.center,
                  child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(Icons.edit_outlined, size: 11, color: Colors.white),
                    SizedBox(width: 3),
                    Text('Edit', style: TextStyle(fontSize: 10, color: Colors.white,
                        fontWeight: FontWeight.bold, fontFamily: 'Poppins')),
                  ]),
                ),
              )),
              const SizedBox(width: 4),
              GestureDetector(
                onTap: onDelete,
                child: Container(
                  width: 28, height: 28,
                  decoration: BoxDecoration(
                      color: const Color(0xFFFFEBEE),
                      borderRadius: BorderRadius.circular(7)),
                  alignment: Alignment.center,
                  child: const Icon(Icons.delete_outline, size: 13, color: kMatError),
                ),
              ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

// ─── List View ────────────────────────────────────────────────────────────────
class _MatList extends StatelessWidget {
  final List<RawMaterial> materials;
  final ValueChanged<RawMaterial> onEdit, onDelete;
  const _MatList({required this.materials, required this.onEdit, required this.onDelete});

  @override
  Widget build(BuildContext context) => ListView.builder(
    padding: const EdgeInsets.fromLTRB(14, 4, 14, 100),
    itemCount: materials.length,
    itemBuilder: (_, i) {
      final m    = materials[i];
      final qty  = m.stockQty;
      final unit = m.unit;
      final low  = m.lowStockLevel;

      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: m.isOut ? kMatError.withAlpha(80)
                : m.isLow ? kMatWarning.withAlpha(80) : kMatBorder,
            width: m.isOut || m.isLow ? 1.5 : 1,
          ),
          boxShadow: const [BoxShadow(
              color: Color(0x12000000), blurRadius: 8, offset: Offset(0, 3))],
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
          leading: Container(
            width: 48, height: 48,
            decoration: BoxDecoration(
                color: kMatGreenBg, borderRadius: BorderRadius.circular(12)),
            child: const Icon(Icons.science_outlined, color: kMatGreen, size: 24)),
          title: Text(m.name,
              style: const TextStyle(fontWeight: FontWeight.bold,
                  color: kMatTextDark, fontSize: 14, fontFamily: 'Poppins')),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const SizedBox(height: 2),
            Row(children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(color: kMatGreenBg,
                    borderRadius: BorderRadius.circular(6)),
                child: Text(m.category,
                    style: const TextStyle(fontSize: 11, color: kMatGreen,
                        fontWeight: FontWeight.w500, fontFamily: 'Poppins')),
              ),
              const SizedBox(width: 6),
              _MatStockBadge(material: m),
            ]),
            if (low > 0) ...[
              const SizedBox(height: 3),
              Text(
                'Alert < ${low % 1 == 0 ? low.toInt() : low} $unit',
                style: const TextStyle(fontSize: 11, color: kMatWarning,
                    fontFamily: 'Poppins')),
            ],
          ]),
          isThreeLine: low > 0,
          trailing: PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: kMatTextMid),
            color: Colors.white,
            surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            onSelected: (action) {
              if (action == 'edit')   onEdit(m);
              if (action == 'delete') onDelete(m);
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'edit', child: Row(children: [
                const Icon(Icons.edit_outlined, color: kMatGreen, size: 18),
                const SizedBox(width: 8),
                const Text('Edit', style: TextStyle(fontFamily: 'Poppins')),
              ])),
              PopupMenuItem(value: 'delete', child: Row(children: [
                const Icon(Icons.delete_outline, color: kMatError, size: 18),
                const SizedBox(width: 8),
                const Text('Delete',
                    style: TextStyle(color: kMatError, fontFamily: 'Poppins')),
              ])),
            ],
          ),
        ),
      );
    },
  );
}

// ─── Stock Badge ──────────────────────────────────────────────────────────────
class _MatStockBadge extends StatelessWidget {
  final RawMaterial material;
  const _MatStockBadge({required this.material});

  @override
  Widget build(BuildContext context) {
    final m    = material;
    final qty  = m.stockQty;
    final unit = m.unit;
    final disp = qty % 1 == 0 ? qty.toInt().toString()
        : qty.toStringAsFixed(1);

    if (m.isOut) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: const Color(0xFFFFEBEE),
            borderRadius: BorderRadius.circular(6)),
        child: const Text('Out of Stock',
            style: TextStyle(fontSize: 10, color: kMatError,
                fontWeight: FontWeight.bold, fontFamily: 'Poppins')),
      );
    }
    if (m.isLow) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: const Color(0xFFFFF3E0),
            borderRadius: BorderRadius.circular(6)),
        child: Text('Low: $disp $unit',
            style: const TextStyle(fontSize: 10, color: kMatWarning,
                fontWeight: FontWeight.bold, fontFamily: 'Poppins')),
      );
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(color: kMatGreenBg, borderRadius: BorderRadius.circular(6)),
      child: Text('$disp $unit',
          style: const TextStyle(fontSize: 10, color: kMatGreen,
              fontWeight: FontWeight.bold, fontFamily: 'Poppins')),
    );
  }
}