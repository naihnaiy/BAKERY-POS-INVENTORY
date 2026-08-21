import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../main.dart';

// ── Shared constants ──────────────────────────────────────────────────────────
const Color kExpRed      = Color(0xFFB91C1C);
const Color kExpRedBg    = Color(0xFFFFEEEE);
const Color kExpGreen    = Color(0xFF1B7E4B);
const Color kExpGreenBg  = Color(0xFFE6F4ED);
const Color kExpOrange   = Color(0xFFCC5500);
const Color kExpOrangeBg = Color(0xFFFFF0E6);
const Color kExpBlue     = Color(0xFF1D6FA4);
const Color kExpBlueBg   = Color(0xFFE8F2FA);
const Color kExpSurface  = Color(0xFFF7F8FA);
const Color kExpDivider  = Color(0xFFECEEF1);
const Color kExpText     = Color(0xFF1A2535);
const Color kExpSubtext  = Color(0xFF8A96A3);
const Color kExpBorder   = Color(0xFFECEEF1);

final _sb = Supabase.instance.client;

TextStyle expTs(double size,
    {FontWeight w = FontWeight.normal, Color? color}) =>
    TextStyle(fontSize: size, fontWeight: w, color: color, fontFamily: 'Poppins');

Widget expCard({required Widget child, Color? border, VoidCallback? onTap}) =>
    GestureDetector(
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: border ?? kExpBorder, width: border != null ? 1.2 : 1),
            boxShadow: [
              BoxShadow(
                  color: Colors.grey.shade100,
                  blurRadius: 4,
                  offset: const Offset(0, 2))
            ]),
        padding: const EdgeInsets.all(14),
        child: child,
      ),
    );

Widget expChip(String label, Color bg, Color fg) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(label, style: expTs(10, w: FontWeight.w600, color: fg)));

Widget expEmpty(IconData icon, String title, String sub) =>
    Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 64, height: 64,
          decoration: const BoxDecoration(color: kExpRedBg, shape: BoxShape.circle),
          child: Icon(icon, size: 28, color: kExpRed)),
      const SizedBox(height: 14),
      Text(title, style: expTs(15, w: FontWeight.w700, color: kExpText)),
      const SizedBox(height: 4),
      Text(sub, style: expTs(12, color: kExpSubtext)),
    ]));

void expSnack(BuildContext ctx, String msg, {bool isError = false}) {
  ScaffoldMessenger.of(ctx).showSnackBar(SnackBar(
    content: Text(msg, style: expTs(13)),
    backgroundColor: isError ? kExpRed : kExpGreen,
    behavior: SnackBarBehavior.floating,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 12)));
}

const _mo = ['','Jan','Feb','Mar','Apr','May','Jun',
    'Jul','Aug','Sep','Oct','Nov','Dec'];
String _fmtDate(DateTime d) => '${_mo[d.month]} ${d.day}, ${d.year}';
String _fmtShort(DateTime d) => '${_mo[d.month]} ${d.day}';
String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2,'0')}-${d.day.toString().padLeft(2,'0')}';

InputDecoration expDeco(String hint, {String? prefix}) => InputDecoration(
    hintText: hint,
    prefixText: prefix,
    hintStyle: expTs(12, color: Colors.grey.shade400),
    prefixStyle: expTs(13, color: Colors.black54),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    filled: true,
    fillColor: Colors.white,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: Colors.grey.shade300)),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
        borderSide: BorderSide(color: Colors.grey.shade300)),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: kPrimary, width: 1.5)));

// ── Date filter enum ──────────────────────────────────────────────────────────
enum _DateFilter { today, thisWeek, thisMonth, threeMonths, custom }

extension _DateFilterExt on _DateFilter {
  String get label {
    switch (this) {
      case _DateFilter.today:       return 'Today';
      case _DateFilter.thisWeek:    return 'This Week';
      case _DateFilter.thisMonth:   return 'This Month';
      case _DateFilter.threeMonths: return '3 Months';
      case _DateFilter.custom:      return 'Custom';
    }
  }
  IconData get icon {
    switch (this) {
      case _DateFilter.today:       return Icons.today_outlined;
      case _DateFilter.thisWeek:    return Icons.view_week_outlined;
      case _DateFilter.thisMonth:   return Icons.calendar_month_outlined;
      case _DateFilter.threeMonths: return Icons.date_range_outlined;
      case _DateFilter.custom:      return Icons.tune_outlined;
    }
  }
}

// ─────────────────────────────────────────────────────────────────────────────
class OwnerExpensesScreen extends StatefulWidget {
  const OwnerExpensesScreen({super.key});
  @override State<OwnerExpensesScreen> createState() => _OwnerExpensesScreenState();
}

class _OwnerExpensesScreenState extends State<OwnerExpensesScreen> {

  List<Map<String, dynamic>> _expenses   = [];
  List<Map<String, dynamic>> _categories = [];
  bool _loading = true;

  _DateFilter _dateFilter = _DateFilter.thisMonth;
  DateTime? _customStart;
  DateTime? _customEnd;

  String _searchQuery = '';
  String _catFilter   = 'All categories';

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    await _fetchCategories();
    await _fetchExpenses();
  }

  // ── Date range ────────────────────────────────────────────────────────────
  (DateTime start, DateTime end) _dateRange() {
    final now   = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    switch (_dateFilter) {
      case _DateFilter.today:
        return (today, today);
      case _DateFilter.thisWeek:
        return (today.subtract(Duration(days: today.weekday - 1)), today);
      case _DateFilter.thisMonth:
        return (DateTime(now.year, now.month, 1), today);
      case _DateFilter.threeMonths:
        return (DateTime(now.year, now.month - 2, 1), today);
      case _DateFilter.custom:
        return (_customStart ?? today, _customEnd ?? today);
    }
  }

  bool _inRange(DateTime d) {
    final (start, end) = _dateRange();
    final dOnly = DateTime(d.year, d.month, d.day);
    return !dOnly.isBefore(start) && !dOnly.isAfter(end);
  }

  double _rangeTotal(DateTime start, DateTime end) => _expenses.where((e) {
    final d = e['date'] as DateTime;
    final dOnly = DateTime(d.year, d.month, d.day);
    return !dOnly.isBefore(start) && !dOnly.isAfter(end);
  }).fold(0.0, (s, e) => s + (e['amount'] as double));

  double get _periodTotal => _expenses
      .where((e) => _inRange(e['date'] as DateTime))
      .fold(0.0, (s, e) => s + (e['amount'] as double));

  double get _todayTotal {
    final t = DateTime.now(); final today = DateTime(t.year, t.month, t.day);
    return _rangeTotal(today, today);
  }
  double get _weekTotal {
    final t = DateTime.now(); final today = DateTime(t.year, t.month, t.day);
    return _rangeTotal(today.subtract(Duration(days: today.weekday - 1)), today);
  }
  double get _monthTotal {
    final t = DateTime.now(); final today = DateTime(t.year, t.month, t.day);
    return _rangeTotal(DateTime(t.year, t.month, 1), today);
  }

  // ── Fetch ─────────────────────────────────────────────────────────────────
  Future<void> _fetchCategories() async {
    try {
      final res = await _sb.from('expense_categories')
          .select('id, name')
          .eq('owner_id', _sb.auth.currentUser!.id)
          .order('name');
      if (res is List) setState(() => _categories = List<Map<String, dynamic>>.from(res));
    } catch (e) { debugPrint('Category fetch: $e'); }
  }

  Future<void> _fetchExpenses() async {
    setState(() => _loading = true);
    try {
      final rows = List<Map<String, dynamic>>.from(
          await _sb.from('expenses')
              .select('id, amount, description, expense_date, created_at, expense_categories(name)')
              .eq('owner_id', _sb.auth.currentUser!.id)
              .order('expense_date', ascending: false)
              .order('created_at',   ascending: false));

      final now   = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final mapped = rows.map((r) {
        final amount = ((r['amount'] ?? 0) as num).toDouble();
        final date   = DateTime.tryParse(r['expense_date'] as String? ?? '') ?? today;
        return <String, dynamic>{
          'id':          r['id'],
          'amount':      amount,
          'category':    r['expense_categories']?['name'] as String? ?? 'Uncategorized',
          'description': r['description'] as String? ?? '',
          'date':        date,
        };
      }).toList();

      setState(() { _expenses = mapped; _loading = false; });
    } catch (e) {
      setState(() => _loading = false);
      if (mounted) expSnack(context, 'Failed to load: $e', isError: true);
    }
  }

  // ── Filtered list ─────────────────────────────────────────────────────────
  List<Map<String, dynamic>> _filtered() => _expenses.where((e) {
    final inRange = _inRange(e['date'] as DateTime);
    final matchQ  = _searchQuery.isEmpty ||
        (e['category'] as String).toLowerCase().contains(_searchQuery.toLowerCase()) ||
        (e['description'] as String).toLowerCase().contains(_searchQuery.toLowerCase());
    final matchC  = _catFilter == 'All categories' || e['category'] == _catFilter;
    return inRange && matchQ && matchC;
  }).toList();

  List<String> _catOptions() {
    final cats = _expenses.map((e) => e['category'] as String).toSet().toList()..sort();
    return ['All categories', ...cats];
  }

  // ── Custom date range — modal bottom sheet ────────────────────────────────
  Future<void> _showCustomRangePicker() async {
    DateTime? tempStart = _customStart;
    DateTime? tempEnd   = _customEnd;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
        Future<void> pickStart() async {
          final picked = await showDatePicker(
            context: ctx,
            initialDate: tempStart ?? DateTime.now(),
            firstDate: DateTime(2020),
            lastDate: DateTime.now(),
            builder: (c, child) => Theme(
              data: Theme.of(c).copyWith(
                  colorScheme: const ColorScheme.light(primary: kPrimary)),
              child: child!));
          if (picked != null) setSheet(() => tempStart = picked);
        }

        Future<void> pickEnd() async {
          final picked = await showDatePicker(
            context: ctx,
            initialDate: tempEnd ?? DateTime.now(),
            firstDate: tempStart ?? DateTime(2020),
            lastDate: DateTime.now(),
            initialEntryMode: DatePickerEntryMode.input,  
            builder: (c, child) => Theme(
              data: Theme.of(c).copyWith(
                  colorScheme: const ColorScheme.light(primary: kPrimary)),
               child: SizedBox(width: 100, height: 100, child: child!)));
          if (picked != null) setSheet(() => tempEnd = picked);
        }

      return Dialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          insetPadding: const EdgeInsets.symmetric(horizontal: 450, vertical: 120),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [

              // Title
              Row(children: [
                Container(width: 38, height: 38,
                  decoration: BoxDecoration(
                      color: kExpBlueBg, borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.tune_outlined, color: kExpBlue, size: 18)),
                const SizedBox(width: 12),
                Text('Custom Date Range', style: expTs(16, w: FontWeight.w700, color: kExpText)),
              ]),
              const SizedBox(height: 20),

              // From / To pickers
              Row(children: [
                Expanded(child: GestureDetector(
                  onTap: pickStart,
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: kExpSurface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: tempStart != null ? kPrimary : kExpBorder,
                          width: tempStart != null ? 1.5 : 1)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('From', style: expTs(10, w: FontWeight.w600, color: kExpSubtext)),
                      const SizedBox(height: 6),
                      Row(children: [
                        Icon(Icons.calendar_today_outlined, size: 14,
                            color: tempStart != null ? kPrimary : kExpSubtext),
                        const SizedBox(width: 6),
                        Text(
                          tempStart != null ? _fmtShort(tempStart!) : 'Select date',
                          style: expTs(13, w: FontWeight.w600,
                              color: tempStart != null ? kExpText : kExpSubtext)),
                      ]),
                    ]),
                  ),
                )),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Icon(Icons.arrow_forward_rounded, color: kExpSubtext, size: 18)),
                Expanded(child: GestureDetector(
                  onTap: pickEnd,
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: kExpSurface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: tempEnd != null ? kPrimary : kExpBorder,
                          width: tempEnd != null ? 1.5 : 1)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('To', style: expTs(10, w: FontWeight.w600, color: kExpSubtext)),
                      const SizedBox(height: 6),
                      Row(children: [
                        Icon(Icons.calendar_today_outlined, size: 14,
                            color: tempEnd != null ? kPrimary : kExpSubtext),
                        const SizedBox(width: 6),
                        Text(
                          tempEnd != null ? _fmtShort(tempEnd!) : 'Select date',
                          style: expTs(13, w: FontWeight.w600,
                              color: tempEnd != null ? kExpText : kExpSubtext)),
                      ]),
                    ]),
                  ),
                )),
              ]),
              const SizedBox(height: 20),

              Divider(color: kExpDivider),
              const SizedBox(height: 12),

              Align(alignment: Alignment.centerLeft,
                  child: Text('Quick presets', style: expTs(11, w: FontWeight.w600, color: kExpSubtext))),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                _presetChip(setSheet, 'Last 7 days', () {
                  final now = DateTime.now();
                  tempStart = now.subtract(const Duration(days: 6)); tempEnd = now;
                }),
                _presetChip(setSheet, 'Last 14 days', () {
                  final now = DateTime.now();
                  tempStart = now.subtract(const Duration(days: 13)); tempEnd = now;
                }),
                _presetChip(setSheet, 'Last 30 days', () {
                  final now = DateTime.now();
                  tempStart = now.subtract(const Duration(days: 29)); tempEnd = now;
                }),
                _presetChip(setSheet, 'Last month', () {
                  final now = DateTime.now();
                  tempStart = DateTime(now.year, now.month - 1, 1);
                  tempEnd   = DateTime(now.year, now.month, 0);
                }),
              ]),
              const SizedBox(height: 24),

              Row(children: [
                Expanded(child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: BorderSide(color: Colors.grey.shade300),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                  child: Text('Cancel', style: expTs(14, color: Colors.black54)))),
                const SizedBox(width: 12),
                Expanded(child: ElevatedButton(
                  onPressed: tempStart != null && tempEnd != null ? () {
                    setState(() {
                      _customStart = tempStart;
                      _customEnd   = tempEnd;
                      _dateFilter  = _DateFilter.custom;
                    });
                    Navigator.pop(ctx);
                  } : null,
                  style: ElevatedButton.styleFrom(
                      backgroundColor: kPrimary, foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      elevation: 0),
                  child: Text('Apply Range', style: expTs(14, w: FontWeight.w600)))),
            ]),
            ]),   // closes Column's children list
          ),      // closes Padding
        );        // closes Dialog
      }),         // closes StatefulBuilder's builder
    );            // closes showDialog
  }               // closes _showCustomRangePicker

  Widget _presetChip(StateSetter setSheet, String label, VoidCallback onSet) =>
      GestureDetector(
        onTap: () => setSheet(onSet),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
              color: kExpBlueBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: kExpBlue.withOpacity(0.3))),
          child: Text(label, style: expTs(11, w: FontWeight.w600, color: kExpBlue))));

  // ── Category CRUD ─────────────────────────────────────────────────────────
  Future<String?> _categoryId(String name) async {
    final res = await _sb.from('expense_categories')
        .select('id').eq('name', name)
        .eq('owner_id', _sb.auth.currentUser!.id).maybeSingle();
    if (res != null) return res['id'] as String;
    try {
      return (await _sb.from('expense_categories').insert({
        'name': name, 'owner_id': _sb.auth.currentUser!.id,
      }).select('id').single())['id'] as String;
    } on PostgrestException catch (e) {
      if (e.code == '23505') {
        final existing = await _sb.from('expense_categories')
            .select('id').eq('name', name).single();
        return existing['id'] as String;
      }
      rethrow;
    }
  }

  Future<void> _deleteCategory(String id, String name) async {
    try {
      await _sb.from('expense_categories').delete().eq('id', id);
      await _fetchCategories();
      if (mounted) expSnack(context, 'Category "$name" deleted');
    } catch (_) {
      if (mounted) expSnack(context, 'Cannot delete — category may be in use', isError: true);
    }
  }

  // ── Expense CRUD ──────────────────────────────────────────────────────────
  Future<void> _saveExpense(Map<String, dynamic> d) async {
    try {
      final catId = await _categoryId(d['category'] as String);
      await _sb.from('expenses').insert({
        'amount': d['amount'], 'category_id': catId,
        'description': d['description'], 'expense_date': d['date'],
        'owner_id': _sb.auth.currentUser!.id,
      });
      await _fetchExpenses();
      if (mounted) expSnack(context, 'Expense saved');
    } catch (e) {
      if (mounted) expSnack(context, 'Failed to save: $e', isError: true);
    }
  }

  Future<void> _updateExpense(String id, Map<String, dynamic> d) async {
    try {
      final catId = await _categoryId(d['category'] as String);
      await _sb.from('expenses').update({
        'amount': d['amount'], 'category_id': catId,
        'description': d['description'], 'expense_date': d['date'],
      }).eq('id', id);
      await _fetchExpenses();
      if (mounted) expSnack(context, 'Expense updated');
    } catch (e) {
      if (mounted) expSnack(context, 'Failed to update: $e', isError: true);
    }
  }

  Future<void> _deleteExpense(String id) async {
    try {
      await _sb.from('expenses').delete().eq('id', id);
      await _fetchExpenses();
      if (mounted) expSnack(context, 'Expense deleted');
    } catch (e) {
      if (mounted) expSnack(context, 'Failed to delete: $e', isError: true);
    }
  }

  // ── Summary card ──────────────────────────────────────────────────────────
  Widget _summaryCard(String label, double amount, Color fg, Color bg) =>
      Expanded(child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: expTs(10, w: FontWeight.w600, color: fg.withOpacity(0.8))),
          const SizedBox(height: 4),
          Text(
            amount >= 1000
                ? '₱${(amount / 1000).toStringAsFixed(1)}k'
                : '₱${amount.toStringAsFixed(2)}',
            style: expTs(15, w: FontWeight.w800, color: fg),
            maxLines: 1, overflow: TextOverflow.ellipsis),
        ])));

  // ── Beautiful date filter chip ────────────────────────────────────────────
  Widget _dateChip(_DateFilter f) {
    final selected = _dateFilter == f;
    final isCustom = f == _DateFilter.custom;
    String label = f.label;
    if (isCustom && _customStart != null && _customEnd != null && selected) {
      label = '${_fmtShort(_customStart!)} – ${_fmtShort(_customEnd!)}';
    }

    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () async {
          if (isCustom) await _showCustomRangePicker();
          else setState(() => _dateFilter = f);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? kPrimary : Colors.white,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
                color: selected ? kPrimary : kExpBorder, width: selected ? 0 : 1.2),
            boxShadow: selected
                ? [BoxShadow(color: kPrimary.withOpacity(0.25),
                    blurRadius: 8, offset: const Offset(0, 3))]
                : [],
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(f.icon, size: 13, color: selected ? Colors.white : kExpSubtext),
            const SizedBox(width: 5),
            Text(label,
                style: expTs(12,
                    w: selected ? FontWeight.w700 : FontWeight.w500,
                    color: selected ? Colors.white : kExpSubtext)),
            if (isCustom && selected) ...[
              const SizedBox(width: 4),
              const Icon(Icons.edit_outlined, size: 11, color: Colors.white70),
            ],
          ]),
        ),
      ),
    );
  }

  // ── Category filter dropdown (assertion-safe) ─────────────────────────────
  Widget _filterDropdown({
    required String value,
    required List<String> items,
    required IconData icon,
    required ValueChanged<String?> onChanged,
  }) {
    final safeValue = items.contains(value) ? value : items.first;
    return Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: kExpBorder)),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: safeValue,
          dropdownColor: Colors.white,
          style: expTs(12, color: kExpText),
          icon: const Icon(Icons.keyboard_arrow_down_rounded, color: kExpSubtext, size: 16),
          isDense: true,
          items: items.map((s) => DropdownMenuItem(
              value: s,
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 14, color: kExpSubtext),
                const SizedBox(width: 4),
                Text(s, style: expTs(12, color: kExpText)),
              ]))).toList(),
          onChanged: onChanged,
        ),
      ),
    );
  }

  // ── Manage Categories Dialog ──────────────────────────────────────────────
  void _showManageCategories({required StateSetter setModal}) {
    showDialog<void>(context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setCat) {
        final ctrl = TextEditingController();
        return AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 450, vertical: 120),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('Manage Categories', style: expTs(16, w: FontWeight.bold)),
          content: SizedBox(width: double.maxFinite,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Expanded(child: TextField(
                  controller: ctrl, style: expTs(13),
                  decoration: expDeco('e.g. Utilities'),
                  onSubmitted: (val) async {
                    if (val.trim().isEmpty) return;
                    await _sb.from('expense_categories').insert(
                        {'name': val.trim(), 'owner_id': _sb.auth.currentUser!.id});
                    await _fetchCategories();
                    setCat(() {}); setModal(() {}); ctrl.clear();
                  })),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () async {
                    if (ctrl.text.trim().isEmpty) return;
                    await _sb.from('expense_categories').insert(
                        {'name': ctrl.text.trim(), 'owner_id': _sb.auth.currentUser!.id});
                    await _fetchCategories();
                    setCat(() {}); setModal(() {}); ctrl.clear();
                  },
                  style: ElevatedButton.styleFrom(
                      backgroundColor: kPrimary, foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      elevation: 0),
                  child: const Icon(Icons.add, size: 20)),
              ]),
              const SizedBox(height: 12),
              const Divider(),
              const SizedBox(height: 4),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: _categories.isEmpty
                    ? Center(child: Text('No categories yet',
                        style: expTs(13, color: Colors.grey.shade400)))
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: _categories.length,
                        itemBuilder: (_, i) {
                          final cat = _categories[i];
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                            leading: Container(width: 36, height: 36,
                              decoration: BoxDecoration(
                                  color: kExpBlueBg, borderRadius: BorderRadius.circular(8)),
                              child: const Icon(Icons.label_outline, color: kExpBlue, size: 18)),
                            title: Text(cat['name'] as String, style: expTs(13)),
                            trailing: GestureDetector(
                              onTap: () => showDialog<void>(context: ctx,
                                builder: (confirm) => AlertDialog(
                                  backgroundColor: Colors.white,
                                  surfaceTintColor: Colors.transparent,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14)),
                                  title: Text('Delete Category',
                                      style: expTs(15, w: FontWeight.bold)),
                                  content: Text(
                                    'Delete "${cat['name']}"?\nExpenses using this will become Uncategorized.',
                                    style: expTs(13, color: Colors.black54)),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(confirm),
                                      child: Text('Cancel',
                                          style: expTs(13, color: Colors.grey.shade600))),
                                    ElevatedButton(
                                      onPressed: () async {
                                        Navigator.pop(confirm);
                                        await _deleteCategory(
                                            cat['id'] as String, cat['name'] as String);
                                        setCat(() {}); setModal(() {});
                                      },
                                      style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.red.shade600,
                                          foregroundColor: Colors.white,
                                          elevation: 0,
                                          shape: RoundedRectangleBorder(
                                              borderRadius: BorderRadius.circular(8))),
                                      child: Text('Delete', style: expTs(13))),
                                  ])),
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                    color: Colors.red.shade50,
                                    borderRadius: BorderRadius.circular(8)),
                                child: Icon(Icons.delete_outline,
                                    size: 16, color: Colors.red.shade400))));
                        })),
            ])),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                  backgroundColor: kPrimary, foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
              child: Text('Done', style: expTs(13, w: FontWeight.w600))),
          ]);
      }));
  }

  // ── Add / Edit Dialog ─────────────────────────────────────────────────────
  void _showExpenseDialog({Map<String, dynamic>? existing}) {
    final isEdit  = existing != null;
    final amountC = TextEditingController(
        text: isEdit ? (existing['amount'] as double).toStringAsFixed(2) : '');
    final descC   = TextEditingController(
        text: isEdit ? existing['description'] as String : '');
    String? category = isEdit ? existing['category'] as String : null;
    DateTime date    = isEdit ? existing['date'] as DateTime : DateTime.now();
    bool saving      = false;

    showDialog<void>(context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
        Future<void> pickDate() async {
          final picked = await showDatePicker(
            context: ctx,
            initialDate: date,
            firstDate: DateTime(2020),
            lastDate: DateTime.now().add(const Duration(days: 1)),
            builder: (c, child) => Theme(
              data: Theme.of(c).copyWith(
                  colorScheme: const ColorScheme.light(primary: kPrimary),
                  textTheme: Theme.of(c).textTheme.apply(fontFamily: 'Poppins')),
              child: child!));
          if (picked != null) setS(() => date = picked);
        }

        return Dialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          insetPadding: const EdgeInsets.symmetric(horizontal: 400, vertical: 60),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
            child: Column(mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start, children: [

              Row(children: [
                Container(width: 42, height: 42,
                  decoration: BoxDecoration(
                      color: kExpRedBg, borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.receipt_long_outlined, color: kExpRed, size: 20)),
                const SizedBox(width: 12),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(isEdit ? 'Edit Expense' : 'Add Expense',
                      style: expTs(16, w: FontWeight.w700, color: kExpText)),
                  if (isEdit && (existing['description'] as String).isNotEmpty)
                    Text(existing['description'] as String,
                        style: expTs(12, color: kExpSubtext), overflow: TextOverflow.ellipsis),
                ])),
              ]),
              const SizedBox(height: 14),

              Text('Amount (₱)', style: expTs(12, w: FontWeight.w600, color: kExpSubtext)),
              const SizedBox(height: 6),
              TextField(
                controller: amountC,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}'))],
                style: expTs(14, w: FontWeight.w700, color: kExpText),
                decoration: expDeco('0.00', prefix: '₱'),
              ),
              const SizedBox(height: 14),

              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                Text('Category', style: expTs(12, w: FontWeight.w600, color: kExpSubtext)),
                GestureDetector(
                  onTap: () => _showManageCategories(setModal: setS),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.settings_outlined, size: 13, color: kPrimary.withOpacity(0.8)),
                    const SizedBox(width: 4),
                    Text('Manage',
                        style: expTs(11, w: FontWeight.w600, color: kPrimary)
                            .copyWith(decoration: TextDecoration.underline)),
                  ])),
              ]),
              const SizedBox(height: 6),
              Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade300),
                    borderRadius: BorderRadius.circular(10)),
                child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                  value: _categories.any((c) => c['name'] == category) ? category : null,
                  hint: Text('Select category', style: expTs(12, color: Colors.grey.shade400)),
                  isExpanded: true,
                  icon: const Icon(Icons.keyboard_arrow_down, size: 18),
                  style: expTs(13, color: Colors.black87),
                  items: _categories.map((c) => DropdownMenuItem(
                      value: c['name'] as String,
                      child: Text(c['name'] as String, style: expTs(13)))).toList(),
                  onChanged: (v) => setS(() => category = v),
                ))),
              const SizedBox(height: 14),

              Text('Date', style: expTs(12, w: FontWeight.w600, color: kExpSubtext)),
              const SizedBox(height: 6),
              GestureDetector(
                onTap: pickDate,
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(10),
                      color: Colors.grey.shade50),
                  child: Row(children: [
                    Icon(Icons.calendar_today_outlined, size: 16, color: Colors.grey.shade500),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_fmtDate(date), style: expTs(13, color: Colors.black87))),
                    Icon(Icons.edit_calendar_outlined, size: 14, color: Colors.grey.shade400),
                  ]))),
              const SizedBox(height: 14),

              Text('Notes (optional)', style: expTs(12, w: FontWeight.w600, color: kExpSubtext)),
              const SizedBox(height: 6),
              TextField(
                controller: descC, maxLines: 2,
                style: expTs(13, color: kExpText),
                decoration: expDeco('e.g. Monthly electricity bill')),
              const SizedBox(height: 20),

              Row(children: [
                Expanded(child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx),
                  style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      side: BorderSide(color: Colors.grey.shade300),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                  child: Text('Cancel', style: expTs(14, color: Colors.black54)))),
                const SizedBox(width: 12),
                Expanded(child: ElevatedButton(
                  onPressed: saving ? null : () async {
                    final amount = double.tryParse(amountC.text.trim()) ?? 0;
                    if (amount <= 0) { expSnack(context, 'Enter a valid amount', isError: true); return; }
                    if (category == null) { expSnack(context, 'Please select a category', isError: true); return; }
                    setS(() => saving = true);
                    final data = {
                      'amount': amount, 'category': category!,
                      'description': descC.text.trim(), 'date': _iso(date),
                    };
                    if (isEdit) await _updateExpense(existing['id'] as String, data);
                    else        await _saveExpense(data);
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
                      : Text(isEdit ? 'Update' : 'Save', style: expTs(14, w: FontWeight.w600)))),
              ]),
            ])));
      }));
  }

  // ── Delete confirm ────────────────────────────────────────────────────────
  void _confirmDelete(String id, double amount, String category) =>
      showDialog<void>(context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('Delete Expense', style: expTs(16, w: FontWeight.bold)),
          content: Text(
            'Delete ₱${amount.toStringAsFixed(2)} ($category)?\nThis cannot be undone.',
            style: expTs(13, color: Colors.black54)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text('Cancel', style: expTs(13, color: Colors.grey.shade600))),
            ElevatedButton(
              onPressed: () async { Navigator.pop(ctx); await _deleteExpense(id); },
              style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red.shade600, foregroundColor: Colors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
              child: Text('Delete', style: expTs(13))),
          ]));

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final filtered = _filtered();

    return Scaffold(
      backgroundColor: kExpSurface,
      appBar: AppBar(
        backgroundColor: kPrimary,
        title: Text('Expenses',
            style: expTs(18, w: FontWeight.bold, color: Colors.white)),
        iconTheme: const IconThemeData(color: Colors.white),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _fetchExpenses),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showExpenseDialog(),
        backgroundColor: kPrimary,
        foregroundColor: Colors.white,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        icon: const Icon(Icons.add_rounded, size: 22),
        label: Text('Add Expense', style: expTs(13, w: FontWeight.w600, color: Colors.white)),
      ),
      body: Column(children: [

        // ── White top section ───────────────────────────────────────────────
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

            // Summary cards
            Row(children: [
              _summaryCard('Today',      _todayTotal, kExpRed,    kExpRedBg),
              const SizedBox(width: 8),
              _summaryCard('This Week',  _weekTotal,  kExpOrange, kExpOrangeBg),
              const SizedBox(width: 8),
              _summaryCard('This Month', _monthTotal, kPrimary,   kExpBlueBg),
            ]),
            const SizedBox(height: 14),

            // Date filter chips
            SizedBox(
              height: 36,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: _DateFilter.values.map(_dateChip).toList(),
              ),
            ),
            const SizedBox(height: 12),

            // Period total row
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                  color: kExpSurface,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: kExpBorder)),
              child: Row(children: [
                const Icon(Icons.receipt_outlined, size: 15, color: kExpSubtext),
                const SizedBox(width: 8),
                Expanded(child: Text(
                  _dateFilter == _DateFilter.custom && _customStart != null && _customEnd != null
                      ? '${_fmtShort(_customStart!)} – ${_fmtShort(_customEnd!)}'
                      : _dateFilter.label,
                  style: expTs(12, color: kExpSubtext))),
                Text('₱${_periodTotal.toStringAsFixed(2)}',
                    style: expTs(14, w: FontWeight.w800, color: kExpRed)),
              ]),
            ),
          ]),
        ),

        // ── Search + category filter ────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          child: Row(children: [
            Expanded(
              flex: 3,
              child: SizedBox(
                height: 40,
                child: TextField(
                  style: expTs(13, color: kExpText),
                  onChanged: (v) => setState(() => _searchQuery = v),
                  decoration: InputDecoration(
                    hintText: 'Search expenses...',
                    hintStyle: expTs(13, color: kExpSubtext),
                    prefixIcon: const Icon(Icons.search_rounded, color: kExpSubtext, size: 18),
                    filled: true, fillColor: Colors.white,
                    contentPadding: EdgeInsets.zero,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: kExpBorder)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: kExpBorder)),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(color: kPrimary, width: 1.5))),
                ),
              ),
            ),
            const SizedBox(width: 8),
            _filterDropdown(
              value: _catFilter,
              items: _catOptions(),
              icon: Icons.label_outline,
              onChanged: (v) => setState(() => _catFilter = v!),
            ),
          ]),
        ),

        // ── Expenses list ───────────────────────────────────────────────────
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator(color: kPrimary))
              : RefreshIndicator(
                  color: kPrimary,
                  onRefresh: _fetchExpenses,
                  child: filtered.isEmpty
                      ? expEmpty(Icons.search_off_rounded,
                          'No expenses found',
                          'Try adjusting your filter or date range')
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                          itemCount: filtered.length,
                          itemBuilder: (_, i) => _expenseCard(filtered[i]),
                        ),
                ),
        ),
      ]),
    );
  }

  // ── Expense Card ──────────────────────────────────────────────────────────
  Widget _expenseCard(Map<String, dynamic> e) {
    final amount   = e['amount']   as double;
    final category = e['category'] as String;
    final desc     = e['description'] as String;
    final date     = e['date'] as DateTime;

    return expCard(
      child: Row(children: [
        Container(width: 46, height: 46,
          decoration: BoxDecoration(color: kExpRedBg, borderRadius: BorderRadius.circular(12)),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            Text(_mo[date.month], style: expTs(9, w: FontWeight.w700, color: kExpRed)),
            Text('${date.day}',   style: expTs(16, w: FontWeight.w800, color: kExpRed)),
          ])),
        const SizedBox(width: 12),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(category,
                style: expTs(13, w: FontWeight.w700, color: kExpText))),
            expChip('₱${amount.toStringAsFixed(2)}', kExpRedBg, kExpRed),
          ]),
          if (desc.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(desc, style: expTs(11, color: kExpSubtext),
                maxLines: 1, overflow: TextOverflow.ellipsis),
          ],
          const SizedBox(height: 6),
          expChip(_fmtDate(date), kExpBlueBg, kExpBlue),
        ])),
        const SizedBox(width: 8),
        PopupMenuButton<String>(
          padding: EdgeInsets.zero,
          icon: Icon(Icons.more_vert, size: 20, color: Colors.grey.shade400),
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          onSelected: (v) {
            if (v == 'edit')   _showExpenseDialog(existing: e);
            if (v == 'delete') _confirmDelete(e['id'] as String, amount, category);
          },
          itemBuilder: (_) => [
            PopupMenuItem(value: 'edit',
                child: Row(children: [
              Icon(Icons.edit_outlined, size: 16, color: kPrimary),
              const SizedBox(width: 8),
              Text('Edit', style: expTs(13)),
            ])),
            PopupMenuItem(value: 'delete',
                child: Row(children: [
              Icon(Icons.delete_outline, size: 16, color: Colors.red.shade400),
              const SizedBox(width: 8),
              Text('Delete', style: expTs(13, color: Colors.red.shade400)),
            ])),
          ]),
      ]));
  }
}