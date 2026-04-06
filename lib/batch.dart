import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'inventory.dart';
import 'recipe.dart';

// ── Local helpers ─────────────────────────────────────────────────────────────
TextStyle _ts(double size, {FontWeight w = FontWeight.normal, Color? color}) =>
    TextStyle(fontSize: size, fontWeight: w, color: color, fontFamily: 'Poppins');

const _mo = ['','Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'];
String _fmtDay(DateTime d) => '${_mo[d.month]} ${d.day}, ${d.year}';
String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2,'0')}-${d.day.toString().padLeft(2,'0')}';

const Map<String, int> _shelf = {
  'bread':3,'buns':3,'rolls':3,'donuts':2,'sandwiches':2,
  'pastries':5,'cakes':4,'muffins':4,'pies':4,
  'cookies':14,'beverages':30,'frozen':90,'ingredients':180,
};
int _shelfDays(String cat) {
  final k = cat.toLowerCase();
  for (final e in _shelf.entries) { if (k.contains(e.key)) return e.value; }
  return 5;
}

enum _Exp { fresh, soon, expired, none }
_Exp _expStatus(DateTime? d) {
  if (d == null) return _Exp.none;
  final diff = d.difference(DateUtils.dateOnly(DateTime.now())).inDays;
  if (diff < 0) return _Exp.expired;
  if (diff <= 1) return _Exp.soon;
  return _Exp.fresh;
}
Color _expBg(_Exp s) => switch(s) {
  _Exp.expired=>kRedBg, _Exp.soon=>kOrangeBg, _Exp.fresh=>kGreenBg,
  _Exp.none=>const Color(0xFFF0F1F3),
};
Color _expFg(_Exp s) => switch(s) {
  _Exp.expired=>kRed, _Exp.soon=>kOrange, _Exp.fresh=>kGreen, _Exp.none=>kSubtext,
};
String _expText(DateTime? d) {
  if (d == null) return 'No expiry';
  final diff = d.difference(DateUtils.dateOnly(DateTime.now())).inDays;
  if (diff < 0)  return 'Expired ${-diff}d ago';
  if (diff == 0) return 'Expires today';
  if (diff == 1) return 'Expires tomorrow';
  return 'Exp ${_fmtDay(d)}';
}

Widget _chip(String label, Color bg, Color fg) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
  child: Text(label, style: _ts(10, w: FontWeight.w600, color: fg)));

class BatchScreen extends StatefulWidget {
  final String productId, productName, productCategory;
  const BatchScreen({super.key, required this.productId,
      required this.productName, required this.productCategory});
  @override State<BatchScreen> createState() => _BatchScreenState();
}

class _BatchScreenState extends State<BatchScreen> {
  final _sb = Supabase.instance.client;
  List<Map<String, dynamic>> _batches  = [];
  List<Map<String, dynamic>> _recipes  = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() { super.initState(); _fetchAll(); }

  Future<void> _fetchAll() => Future.wait([_fetch(), _fetchRecipes()]);

  Future<void> _fetch() async {
    setState(() => _loading = true);
    try {
      final rows = List<Map<String, dynamic>>.from(
        await _sb.from('batches')
            .select('id, quantity, date_made, expiry_date')
            .eq('product_id', widget.productId)
            .order('date_made', ascending: false));
      setState(() {
        _batches = rows.map((r) => {
          'id': r['id'],
          'quantity': ((r['quantity'] ?? 0) as num).toInt(),
          'dateMade':   r['date_made']   != null ? DateTime.tryParse(r['date_made'].toString())   : null,
          'expiryDate': r['expiry_date'] != null ? DateTime.tryParse(r['expiry_date'].toString()) : null,
        }).toList();
        _loading = false; _error = null;
      });
    } catch (e) { setState(() { _error = '$e'; _loading = false; }); }
  }

  Future<void> _fetchRecipes() async {
    try {
      final rows = List<Map<String, dynamic>>.from(
        await _sb.from('recipes_v2')
            .select('id, raw_material_id, quantity_needed, batch_size, waste_factor, unit, raw_materials(name, unit)')
            .eq('product_id', widget.productId)
            .eq('owner_id', _sb.auth.currentUser!.id));
      setState(() => _recipes = rows);
    } catch (e) { debugPrint('Recipes fetch: $e'); }
  }

  Future<void> _save(int qty, DateTime dateMade, DateTime? expiryDate) async {
    try {
      await _sb.from('batches').insert({
        'product_id': widget.productId, 'quantity': qty,
        'date_made': _iso(dateMade), 'owner_id': _sb.auth.currentUser!.id,
        if (expiryDate != null) 'expiry_date': _iso(expiryDate),
      });
      await _fetch();
      _snack('Batch saved — materials auto-deducted');

      // Show optional actual usage dialog if recipe exists
      if (_recipes.isNotEmpty && mounted) {
        await Future.delayed(const Duration(milliseconds: 500));
        if (mounted) _showActualUsagePrompt(qty);
      }
    } catch (e) { _snack('Failed: $e', isError: true); }
  }

  Future<void> _delete(String id) async {
    try {
      await _sb.from('batches').delete().eq('id', id);
      await _fetch();
    } catch (e) { _snack('Failed to delete: $e', isError: true); }
  }

  int get _freshStock => _batches
      .where((b) => _expStatus(b['expiryDate'] as DateTime?) != _Exp.expired)
      .fold(0, (s, b) => s + (b['quantity'] as int));
  int get _expiredCount => _batches
      .where((b) => _expStatus(b['expiryDate'] as DateTime?) == _Exp.expired).length;

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: _ts(13)),
      backgroundColor: isError ? kRed : kGreen,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12)));
  }

  ThemeData _pickerTheme(BuildContext ctx) => Theme.of(ctx).copyWith(
    colorScheme: const ColorScheme.light(primary: kPrimary),
    textTheme: Theme.of(ctx).textTheme.apply(fontFamily: 'Poppins'));

  // ── Actual Usage Prompt ───────────────────────────────────────────────────
  void _showActualUsagePrompt(int batchQty) {
    showDialog<void>(context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Row(children: [
          Container(width: 36, height: 36,
            decoration: BoxDecoration(color: kGreenBg,
                borderRadius: BorderRadius.circular(10)),
            child: const Icon(Icons.check_circle_outline, color: kGreen, size: 20)),
          const SizedBox(width: 10),
          Text('Batch Recorded!', style: _ts(15, w: FontWeight.w700, color: kText)),
        ]),
        content: Column(mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Materials have been auto-deducted based on your recipe + waste factor.',
              style: _ts(13, color: Colors.black54)),
          const SizedBox(height: 12),
          Container(padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: const Color(0xFFF5F5F5),
                borderRadius: BorderRadius.circular(8)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Estimated deductions:', style: _ts(11, w: FontWeight.w600,
                  color: Colors.black54)),
              const SizedBox(height: 6),
              ..._recipes.map((r) {
                final qty       = ((r['quantity_needed'] ?? 0) as num).toDouble();
                final batchSize = ((r['batch_size'] ?? 100) as num).toInt();
                final waste     = ((r['waste_factor'] ?? 0.1) as num).toDouble();
                final unit      = r['unit'] as String? ?? '';
                final matName   = r['raw_materials']?['name'] ?? '—';
                final actual    = (batchQty / batchSize) * qty * (1 + waste);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Row(children: [
                    const Icon(Icons.remove_rounded, size: 12, color: kRed),
                    const SizedBox(width: 4),
                    Expanded(child: Text(
                      '$matName: ${actual.toStringAsFixed(2)} $unit',
                      style: _ts(12, color: kText))),
                  ]));
              }),
            ])),
          const SizedBox(height: 12),
          Text('Did you use different amounts?',
              style: _ts(13, w: FontWeight.w600, color: kText)),
        ]),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('No, looks correct', style: _ts(13, color: Colors.grey.shade600))),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              _showActualUsageDialog(batchQty);
            },
            style: ElevatedButton.styleFrom(backgroundColor: kGreen,
                foregroundColor: Colors.white, elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
            child: Text('Record Actual', style: _ts(13, w: FontWeight.w600))),
        ]));
  }

  // ── Actual Usage Dialog ───────────────────────────────────────────────────
  void _showActualUsageDialog(int batchQty) {
    // Create controllers for each ingredient
    final controllers = <String, TextEditingController>{};
    for (final r in _recipes) {
      final matId     = r['raw_material_id'] as String;
      final qty       = ((r['quantity_needed'] ?? 0) as num).toDouble();
      final batchSize = ((r['batch_size'] ?? 100) as num).toInt();
      final waste     = ((r['waste_factor'] ?? 0.1) as num).toDouble();
      final estimated = (batchQty / batchSize) * qty * (1 + waste);
      controllers[matId] = TextEditingController(
          text: estimated.toStringAsFixed(2));
    }
    bool saving = false;

    showDialog<void>(context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) => Dialog(
        backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
        child: SingleChildScrollView(padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Actual Usage', style: _ts(18, w: FontWeight.bold)),
            const SizedBox(height: 4),
            Text('Adjust quantities to match actual usage.',
                style: _ts(12, color: Colors.grey.shade500)),
            const SizedBox(height: 4),
            Text('Difference from estimate will be corrected.',
                style: _ts(11, color: Colors.grey.shade400)
                    .copyWith(fontStyle: FontStyle.italic)),
            const SizedBox(height: 16),

            // Each ingredient input
            ..._recipes.map((r) {
              final matId   = r['raw_material_id'] as String;
              final matName = r['raw_materials']?['name'] ?? '—';
              final unit    = r['unit'] as String? ?? '';
              return Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    const Icon(Icons.science_outlined, size: 14, color: kRecipeGreen),
                    const SizedBox(width: 6),
                    Text(matName, style: _ts(13, w: FontWeight.w600, color: kText)),
                    const SizedBox(width: 4),
                    Text('($unit)', style: _ts(11, color: kSubtext)),
                  ]),
                  const SizedBox(height: 6),
                  TextField(
                    controller: controllers[matId],
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    style: _ts(13),
                    decoration: InputDecoration(
                      suffixText: unit,
                      suffixStyle: _ts(13, color: Colors.black54),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 12),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.grey.shade300)),
                      enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: BorderSide(color: Colors.grey.shade300)),
                      focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(10),
                          borderSide: const BorderSide(color: kGreen, width: 1.5)))),
                ]));
            }),
            const SizedBox(height: 8),

            Row(children: [
              Expanded(child: OutlinedButton(
                onPressed: () => Navigator.pop(ctx),
                style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    side: BorderSide(color: Colors.grey.shade300),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10))),
                child: Text('Skip', style: _ts(14, color: Colors.black54)))),
              const SizedBox(width: 12),
              Expanded(child: ElevatedButton(
                onPressed: saving ? null : () async {
                  setS(() => saving = true);
                  try {
                    for (final r in _recipes) {
                      final matId     = r['raw_material_id'] as String;
                      final qty       = ((r['quantity_needed'] ?? 0) as num).toDouble();
                      final batchSize = ((r['batch_size'] ?? 100) as num).toInt();
                      final waste     = ((r['waste_factor'] ?? 0.1) as num).toDouble();
                      final unit      = r['unit'] as String? ?? '';
                      final matName   = r['raw_materials']?['name'] ?? '—';
                      final estimated = (batchQty / batchSize) * qty * (1 + waste);
                      final actual    = double.tryParse(
                          controllers[matId]?.text.trim() ?? '') ?? estimated;
                      final diff      = actual - estimated;

                      if (diff.abs() > 0.001) {
                          final current = await _sb
                              .from('raw_materials')
                              .select('stock_qty')
                              .eq('id', matId)
                              .single();
                          final currentQty = ((current['stock_qty'] ?? 0) as num).toDouble();
                          await _sb
                              .from('raw_materials')
                              .update({'stock_qty': currentQty - diff})
                              .eq('id', matId);
                        // Log the correction
                        await _sb.from('material_stock_movements').insert({
                          'raw_material_id': matId,
                          'qty_change':      -diff,
                          'movement_type':   'correction',
                          'notes':           'Actual usage correction for ${widget.productName} '
                              '(estimated: ${estimated.toStringAsFixed(2)} $unit, '
                              'actual: ${actual.toStringAsFixed(2)} $unit)',
                          'performed_by':    _sb.auth.currentUser!.id,
                        });
                      }
                    }
                    if (ctx.mounted) Navigator.pop(ctx);
                    _snack('Actual usage recorded!');
                  } catch (e) {
                    _snack('Failed: $e', isError: true);
                    setS(() => saving = false);
                  }
                },
                style: ElevatedButton.styleFrom(backgroundColor: kGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
                    elevation: 0),
                child: saving
                    ? const SizedBox(width: 18, height: 18,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : Text('Save Actual', style: _ts(14, w: FontWeight.w600)))),
            ]),
          ]),
        ),
      )));
  }

  // ── Add Batch Dialog ──────────────────────────────────────────────────────
  void _showAddBatch() {
    final qtyC = TextEditingController();
    DateTime dateMade = DateTime.now();
    DateTime? expiryDate = DateTime.now().add(
        Duration(days: _shelfDays(widget.productCategory)));
    bool saving = false;

    showDialog<void>(context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {

        Future<void> pickDate(bool isExpiry) async {
          final init = isExpiry ? (expiryDate ?? DateTime.now()) : dateMade;
          final last = isExpiry
              ? DateTime.now().add(const Duration(days: 730))
              : DateTime.now().add(const Duration(days: 1));
          final picked = await showDatePicker(context: ctx, initialDate: init,
              firstDate: DateTime(2020), lastDate: last,
              builder: (c, child) => Theme(data: _pickerTheme(c), child: child!));
          if (picked == null) return;
          setS(() {
            if (isExpiry) { expiryDate = picked; }
            else { dateMade = picked;
              expiryDate = picked.add(Duration(days: _shelfDays(widget.productCategory))); }
          });
        }

        Widget dateTile(String label, DateTime? val, bool isExpiry) {
          final st = isExpiry ? _expStatus(val) : _Exp.none;
          final bg = isExpiry && val != null ? _expBg(st) : kSurface;
          final fg = isExpiry && val != null ? _expFg(st) : kText;
          return GestureDetector(onTap: () => pickDate(isExpiry),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: _ts(11, w: FontWeight.w600, color: kSubtext)),
              const SizedBox(height: 5),
              Container(height: 44, padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: isExpiry && val != null
                            ? _expFg(st).withOpacity(0.3) : kDivider)),
                child: Row(children: [
                  Icon(isExpiry ? Icons.event_available_outlined : Icons.cake_outlined,
                      size: 14, color: val != null ? fg : kSubtext),
                  const SizedBox(width: 8),
                  Expanded(child: Text(val != null ? _fmtDay(val) : 'Tap to set',
                      style: _ts(12, color: val != null ? fg : kSubtext))),
                  Icon(Icons.edit_calendar_outlined, size: 12, color: kSubtext)])),
            ]));
        }

        return Dialog(
          backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
          child: SingleChildScrollView(padding: const EdgeInsets.all(20),
            child: Column(mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(width: 42, height: 42,
                  decoration: BoxDecoration(color: kBlueBg,
                      borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.layers_outlined, color: kBlue, size: 20)),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text('New Batch', style: _ts(17, w: FontWeight.w700, color: kText)),
                  Text(widget.productName, style: _ts(12, color: kSubtext),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ])),
              ]),

              // Recipe warning if no recipe set
              if (_recipes.isEmpty) ...[
                const SizedBox(height: 12),
                Container(padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: const Color(0xFFFFF8E1),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFFFE082))),
                  child: Row(children: [
                    const Icon(Icons.warning_amber_rounded, size: 16,
                        color: Color(0xFFF57F17)),
                    const SizedBox(width: 8),
                    Expanded(child: Text(
                      'No recipe set — materials won\'t be auto-deducted.',
                      style: _ts(11, color: const Color(0xFFF57F17)))),
                  ])),
              ],
              const SizedBox(height: 20),

              Text('Quantity Baked', style: _ts(12, w: FontWeight.w600, color: kSubtext)),
              const SizedBox(height: 6),
              TextField(controller: qtyC, keyboardType: TextInputType.number,
                autofocus: true, style: _ts(15, color: kText),
                decoration: InputDecoration(
                  hintText: 'e.g. 50', hintStyle: _ts(13, color: kSubtext),
                  suffixText: 'pcs', suffixStyle: _ts(13, color: kSubtext),
                  contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14, vertical: 14),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: kDivider)),
                  enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: kDivider)),
                  focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: kPrimary, width: 1.5)))),
              const SizedBox(height: 16),

              Row(children: [
                Expanded(child: dateTile('Date Made', dateMade, false)),
                const SizedBox(width: 10),
                Expanded(child: dateTile('Expiry Date', expiryDate, true))]),
              const SizedBox(height: 8),

              Row(children: [
                const Icon(Icons.info_outline, size: 12, color: kBlue),
                const SizedBox(width: 5),
                Text('~${_shelfDays(widget.productCategory)} day shelf life',
                    style: _ts(11, color: kBlue).copyWith(fontStyle: FontStyle.italic))]),
              const SizedBox(height: 22),

              Row(children: [
                Expanded(child: OutlinedButton(
                  onPressed: saving ? null : () => Navigator.pop(ctx),
                  style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: const BorderSide(color: kDivider),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10))),
                  child: Text('Cancel', style: _ts(14, color: kSubtext)))),
                const SizedBox(width: 12),
                Expanded(child: ElevatedButton(
                  onPressed: saving ? null : () async {
                    final qty = int.tryParse(qtyC.text.trim()) ?? 0;
                    if (qty <= 0) { _snack('Enter a valid quantity'); return; }
                    setS(() => saving = true);
                    await _save(qty, dateMade, expiryDate);
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  style: ElevatedButton.styleFrom(backgroundColor: kPrimary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10))),
                  child: saving
                      ? const SizedBox(height: 18, width: 18,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : Text('Save Batch', style: _ts(14, w: FontWeight.w600)))),
              ]),
            ])));
      }));
  }

  void _confirmDelete(String id, DateTime? dateMade) {
    showDialog<void>(context: context, builder: (ctx) => AlertDialog(
      backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: Text('Delete Batch', style: _ts(16, w: FontWeight.w700, color: kText)),
      content: Text(dateMade != null
          ? 'Delete batch made on ${_fmtDay(dateMade)}?\nThis cannot be undone.'
          : 'Delete this batch? This cannot be undone.',
          style: _ts(13, color: kSubtext)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: _ts(13, color: kSubtext))),
        ElevatedButton(
          onPressed: () async { Navigator.pop(ctx); await _delete(id); },
          style: ElevatedButton.styleFrom(backgroundColor: kRed,
              foregroundColor: Colors.white, elevation: 0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
          child: Text('Delete', style: _ts(13, w: FontWeight.w600))),
      ]));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kSurface,
      body: SafeArea(child: Column(children: [

        // Header
        Container(color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              GestureDetector(onTap: () => Navigator.pop(context),
                child: Container(width: 36, height: 36,
                  decoration: BoxDecoration(color: kSurface,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: kDivider)),
                  child: const Icon(Icons.arrow_back_ios_new_rounded,
                      size: 14, color: kText))),
              const SizedBox(width: 12),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(widget.productName, style: _ts(18, w: FontWeight.w800, color: kText),
                    maxLines: 1, overflow: TextOverflow.ellipsis),
                Text('${widget.productCategory} · Batch Tracker',
                    style: _ts(11, color: kSubtext)),
              ])),
              // Recipe button
              GestureDetector(
                onTap: () => Navigator.push(context, MaterialPageRoute(
                  builder: (_) => RecipeListScreen()))
                  .then((_) => _fetchRecipes()),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(color: kRecipeGreenBg,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: kRecipeGreen.withOpacity(0.3))),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.restaurant_outlined, size: 13, color: kRecipeGreen),
                    const SizedBox(width: 5),
                    Text('Recipe', style: _ts(11, w: FontWeight.w600, color: kRecipeGreen)),
                    if (_recipes.isNotEmpty) ...[
                      const SizedBox(width: 4),
                      Container(width: 16, height: 16,
                        decoration: const BoxDecoration(
                            color: kRecipeGreen, shape: BoxShape.circle),
                        child: Center(child: Text('${_recipes.length}',
                            style: _ts(9, w: FontWeight.w700,
                                color: Colors.white)))),
                    ],
                  ])),
              ),
            ]),
            const SizedBox(height: 14),

            // Stat cards
            Row(children: [
              _stat('Fresh Stock', '$_freshStock pcs', Icons.inventory_2_outlined, kBlue, kBlueBg),
              const SizedBox(width: 8),
              _stat('Batches', '${_batches.length}', Icons.layers_outlined, kGreen, kGreenBg),
              const SizedBox(width: 8),
              _stat('Expired', '$_expiredCount', Icons.warning_amber_outlined,
                  _expiredCount > 0 ? kRed : kSubtext,
                  _expiredCount > 0 ? kRedBg : const Color(0xFFF0F1F3)),
            ]),
          ])),

        // List
        Expanded(child: _loading
            ? const Center(child: CircularProgressIndicator(color: kPrimary))
            : _error != null
                ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.error_outline, size: 40, color: kRed.withOpacity(0.5)),
                    const SizedBox(height: 12),
                    Text('Failed to load', style: _ts(13, color: kSubtext)),
                    const SizedBox(height: 12),
                    ElevatedButton(onPressed: _fetch,
                        style: ElevatedButton.styleFrom(
                            backgroundColor: kPrimary, elevation: 0,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10))),
                        child: Text('Retry', style: _ts(13, color: Colors.white)))]))
                : _batches.isEmpty
                    ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Container(width: 64, height: 64,
                          decoration: const BoxDecoration(color: kBlueBg, shape: BoxShape.circle),
                          child: const Icon(Icons.layers_outlined, size: 28, color: kBlue)),
                        const SizedBox(height: 14),
                        Text('No batches yet', style: _ts(15, w: FontWeight.w700, color: kText)),
                        const SizedBox(height: 4),
                        Text('Tap + New Batch to record production',
                            style: _ts(12, color: kSubtext))]))
                    : RefreshIndicator(color: kPrimary, onRefresh: _fetch,
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                          itemCount: _batches.length,
                          itemBuilder: (_, i) => _buildCard(_batches[i])))),
      ])),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: _showAddBatch,
        backgroundColor: kPrimary, foregroundColor: Colors.white, elevation: 4,
        icon: const Icon(Icons.add_rounded, size: 22),
        label: Text('New Batch', style: _ts(13, w: FontWeight.w600,
            color: Colors.white))),
    );
  }

  Widget _stat(String label, String value, IconData icon, Color fg, Color bg) =>
      Expanded(child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(height: 5),
          Text(value, style: _ts(14, w: FontWeight.w800, color: fg)),
          Text(label, style: _ts(9, color: fg.withOpacity(0.7)))])));

  Widget _buildCard(Map<String, dynamic> b) {
    final made = b['dateMade'] as DateTime?, exp = b['expiryDate'] as DateTime?;
    final st = _expStatus(exp), qty = b['quantity'] as int;
    final isExpired = st == _Exp.expired;

    return Opacity(opacity: isExpired ? 0.55 : 1.0,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: Colors.white, borderRadius: BorderRadius.circular(14),
          border: Border.all(color: st == _Exp.expired ? kRed.withOpacity(0.25)
              : st == _Exp.soon ? kOrange.withOpacity(0.25) : kDivider),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.04),
              blurRadius: 8, offset: const Offset(0, 2))]),
        child: Padding(padding: const EdgeInsets.all(14),
          child: Row(children: [
            Container(width: 48, height: 48,
              decoration: BoxDecoration(
                  color: isExpired ? const Color(0xFFF0F1F3) : kBlueBg,
                  borderRadius: BorderRadius.circular(12)),
              child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(made != null ? _mo[made.month] : '—',
                    style: _ts(9, w: FontWeight.w700,
                        color: isExpired ? kSubtext : kBlue)),
                Text(made != null ? '${made.day}' : '—',
                    style: _ts(17, w: FontWeight.w800,
                        color: isExpired ? kSubtext : kPrimary))])),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Row(children: [
                Text('$qty pcs', style: _ts(15, w: FontWeight.w700, color: kText)),
                const SizedBox(width: 8),
                if (isExpired) _chip('EXPIRED', kRedBg, kRed)]),
              if (made != null) ...[const SizedBox(height: 3),
                Text('Made ${_fmtDay(made)}', style: _ts(11, color: kSubtext))],
              const SizedBox(height: 6),
              _chip(_expText(exp), _expBg(st), _expFg(st))])),
            GestureDetector(onTap: () => _confirmDelete(b['id'] as String, made),
              child: Container(padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(color: kRedBg,
                    borderRadius: BorderRadius.circular(8)),
                child: const Icon(Icons.delete_outline_rounded, size: 17, color: kRed))),
          ]))));
  }
}