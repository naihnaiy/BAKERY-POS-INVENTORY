import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';
import 'inventory.dart';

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
  bool _loading = true;
  String? _error;

  @override
  void initState() { super.initState(); _fetchAll(); }

  Future<void> _fetchAll() => _fetch();

  Future<void> _fetch() async {
    setState(() => _loading = true);
    try {
      final rows = List<Map<String, dynamic>>.from(
        await _sb.from('production_records')
            .select('id, quantity_produced, waste_quantity, recorded_at, expiry_date')
            .eq('product_id', widget.productId)
            .eq('is_disposed', false)
            .order('recorded_at', ascending: false));
      setState(() {
        _batches = rows.map((r) => {
          'id': r['id'],
          // Net quantity, same as bakerym2's ProductionBatch.netProduced
          'quantity': ((r['quantity_produced'] ?? 0) as num).toInt() -
                      ((r['waste_quantity']    ?? 0) as num).toInt(),
          'dateMade':   r['recorded_at'] != null ? DateTime.tryParse(r['recorded_at'].toString())  : null,
          'expiryDate': r['expiry_date'] != null ? DateTime.tryParse(r['expiry_date'].toString())  : null,
        }).toList();
        _loading = false; _error = null;
      });
    } catch (e) { setState(() { _error = '$e'; _loading = false; }); }
  }

  Future<void> _save(int qty, DateTime dateMade, DateTime? expiryDate) async {
    try {
      // bakerym2 stores the recorder's display name as plain text on the
      // record (not a foreign key), so look it up the same way.
      final profile = await _sb.from('profiles')
          .select('full_name')
          .eq('id', _sb.auth.currentUser!.id)
          .maybeSingle();
      final recordedBy = profile?['full_name'] as String? ?? 'Staff';

      await _sb.from('production_records').insert({
        'id':                const Uuid().v4(),
        'product_id':        widget.productId,
        'product_name':      widget.productName,
        'quantity_produced': qty,
        'waste_quantity':    0,
        'production_cost':   0,
        'recorded_by':       recordedBy,
        'notes':             '',
        'batch_type':        'fresh',
        'recorded_at':       dateMade.toIso8601String(),
        if (expiryDate != null) 'expiry_date': _iso(expiryDate),
      });

      // bakerym2 doesn't rely on a DB trigger for stock — it always calls
      // this RPC directly after inserting a production record.
      await _sb.rpc('adjust_stock', params: {
        'p_product_id': widget.productId,
        'p_qty_change': qty,
      });

      await _fetch();
      _snack('Batch saved — stock updated');

    } catch (e) { _snack('Failed: $e', isError: true); }
  }

  Future<void> _delete(String id) async {
    try {
      // bakerym2 has no delete flow for production records (it only ever
      // marks waste via autoExpireOldBatches), so deleting here would
      // silently leave stock out of sync unless we reverse it ourselves.
      final batch = _batches.firstWhere((b) => b['id'] == id,
          orElse: () => const {});
      final qty = batch['quantity'] as int? ?? 0;
      // Delete first so a failed delete doesn't leave stock already reduced.
      await _sb.from('production_records').delete().eq('id', id);
      if (qty != 0) {
        await _sb.rpc('adjust_stock', params: {
          'p_product_id': widget.productId,
          'p_qty_change': -qty,
        });
      }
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