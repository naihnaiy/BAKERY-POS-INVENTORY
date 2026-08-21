import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// ── Constants ─────────────────────────────────────────────────────────────────
const Color kExpPrimary  = Color(0xFF355872);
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

final _sb = Supabase.instance.client;

TextStyle _ts(double size, {FontWeight w = FontWeight.normal, Color? color}) =>
    TextStyle(fontSize: size, fontWeight: w, color: color, fontFamily: 'Poppins');

Widget _label(String t) =>
    Text(t, style: _ts(12, w: FontWeight.w600, color: Colors.black54));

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
            borderSide: const BorderSide(color: kExpPrimary, width: 1.5))));

Widget _field(TextEditingController c, String hint, {int maxLines = 1}) =>
    TextField(
      controller: c, maxLines: maxLines, style: _ts(13),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: _ts(12, color: Colors.grey.shade400),
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300)),
        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
            borderSide: BorderSide(color: Colors.grey.shade300)),
        focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
            borderSide: const BorderSide(color: kExpPrimary, width: 1.5))));
const _months = ['','Jan','Feb','Mar','Apr','May','Jun',
    'Jul','Aug','Sep','Oct','Nov','Dec'];
String _fmtDate(DateTime d) => '${_months[d.month]} ${d.day}, ${d.year}';
String _iso(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2,'0')}-${d.day.toString().padLeft(2,'0')}';

// ── Screen ────────────────────────────────────────────────────────────────────
class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});
  @override State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  List<Map<String, dynamic>> _expenses   = [];
  List<Map<String, dynamic>> _categories = [];
  bool _loading = true;
  String? _error;

  // Summary
  double _todayTotal  = 0;
  double _weekTotal   = 0;
  double _monthTotal  = 0;

  @override
  void initState() { super.initState(); _init(); }
  Future<void> _init() async {
    await _fetchCategories();
    await _fetchExpenses();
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
            .order('created_at', ascending: false));

      final now   = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final weekStart = today.subtract(Duration(days: today.weekday - 1));
      final monthStart = DateTime(now.year, now.month, 1);

      double todayT = 0, weekT = 0, monthT = 0;

      final mapped = rows.map((r) {
        final amount = ((r['amount'] ?? 0) as num).toDouble();
        final date   = DateTime.tryParse(r['expense_date'] as String? ?? '') ?? today;
        final dOnly  = DateTime(date.year, date.month, date.day);
        if (!dOnly.isBefore(today))      todayT  += amount;
        if (!dOnly.isBefore(weekStart))  weekT   += amount;
        if (!dOnly.isBefore(monthStart)) monthT  += amount;
        return {
          'id':          r['id'],
          'amount':      amount,
          'category':    r['expense_categories']?['name'] ?? 'Uncategorized',
          'description': r['description'] ?? '',
          'date':        date,
        };
      }).toList();

      setState(() {
        _expenses   = mapped;
        _todayTotal = todayT;
        _weekTotal  = weekT;
        _monthTotal = monthT;
        _loading    = false;
        _error      = null;
      });
    } catch (e) {
      setState(() { _error = 'Failed to load: $e'; _loading = false; });
    }
  }

  // ── Category CRUD ─────────────────────────────────────────────────────────
  Future<String?> _categoryId(String name) async {
    final res = await _sb.from('expense_categories')
        .select('id').eq('name', name)
        .eq('owner_id', _sb.auth.currentUser!.id).maybeSingle();
    if (res != null) return res['id'] as String;
    try {
      return (await _sb.from('expense_categories').insert({
        'name':     name,
        'owner_id': _sb.auth.currentUser!.id,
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
      _snack('Category "$name" deleted', Colors.green);
    } catch (e) {
      _snack('Cannot delete — category may be in use', Colors.orange);
    }
  }

  // ── Expense CRUD ──────────────────────────────────────────────────────────
  Future<void> _saveExpense(Map<String, dynamic> d) async {
    try {
      final catId = await _categoryId(d['category'] as String);
      await _sb.from('expenses').insert({
        'amount':       d['amount'],
        'category_id':  catId,
        'description':  d['description'],
        'expense_date': d['date'],
        'owner_id':     _sb.auth.currentUser!.id,
      });
      await _fetchExpenses();
    } catch (e) { _snack('Failed to save: $e', Colors.red); }
  }

  Future<void> _updateExpense(String id, Map<String, dynamic> d) async {
    try {
      final catId = await _categoryId(d['category'] as String);
      await _sb.from('expenses').update({
        'amount':       d['amount'],
        'category_id':  catId,
        'description':  d['description'],
        'expense_date': d['date'],
      }).eq('id', id);
      await _fetchExpenses();
    } catch (e) { _snack('Failed to update: $e', Colors.red); }
  }

  Future<void> _deleteExpense(String id) async {
    try {
      await _sb.from('expenses').delete().eq('id', id);
      await _fetchExpenses();
    } catch (e) { _snack('Failed to delete: $e', Colors.red); }
  }

  void _snack(String msg, Color color) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: _ts(13)), backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12)));
  }

  // ── Manage Categories Dialog ──────────────────────────────────────────────
  void _showManageCategories({required StateSetter setModal}) {
    showDialog<void>(context: context,
      builder: (ctx) => StatefulBuilder(builder: (ctx, setCat) {
        final ctrl = TextEditingController();
        return AlertDialog(
          backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('Manage Categories', style: _ts(16, w: FontWeight.bold)),
          content: SizedBox(width: double.maxFinite,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Row(children: [
                Expanded(child: TextField(
                  controller: ctrl, style: _ts(13),
                  decoration: InputDecoration(
                    hintText: 'e.g. Utilities',
                    hintStyle: _ts(12, color: Colors.grey.shade400),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10)),
                    focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: const BorderSide(
                            color: kExpPrimary, width: 1.5))),
                  onSubmitted: (val) async {
                    if (val.trim().isNotEmpty) {
                      await _sb.from('expense_categories').insert({
                        'name':     val.trim(),
                        'owner_id': _sb.auth.currentUser!.id,
                      });
                      await _fetchCategories();
                      setCat(() {}); setModal(() {}); ctrl.clear();
                    }
                  })),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: () async {
                    if (ctrl.text.trim().isNotEmpty) {
                      await _sb.from('expense_categories').insert({
                        'name':     ctrl.text.trim(),
                        'owner_id': _sb.auth.currentUser!.id,
                      });
                      await _fetchCategories();
                      setCat(() {}); setModal(() {}); ctrl.clear();
                    }
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: kExpPrimary, foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 12),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10)),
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
                        style: _ts(13, color: Colors.grey.shade400)))
                    : ListView.builder(
                        shrinkWrap: true,
                        itemCount: _categories.length,
                        itemBuilder: (_, i) {
                          final cat = _categories[i];
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                                horizontal: 4),
                            leading: Container(width: 36, height: 36,
                              decoration: BoxDecoration(
                                  color: kExpBlueBg,
                                  borderRadius: BorderRadius.circular(8)),
                              child: const Icon(Icons.label_outline,
                                  color: kExpBlue, size: 18)),
                            title: Text(cat['name'] as String, style: _ts(13)),
                            trailing: GestureDetector(
                              onTap: () => showDialog<void>(context: ctx,
                                builder: (confirm) => AlertDialog(
                                  backgroundColor: Colors.white,
                                  surfaceTintColor: Colors.transparent,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(14)),
                                  title: Text('Delete Category',
                                      style: _ts(15, w: FontWeight.bold)),
                                  content: Text(
                                    'Delete "${cat['name']}"?\n'
                                    'Expenses using this will become Uncategorized.',
                                    style: _ts(13, color: Colors.black54)),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(confirm),
                                      child: Text('Cancel',
                                          style: _ts(13,
                                              color: Colors.grey.shade600))),
                                    ElevatedButton(
                                      onPressed: () async {
                                        Navigator.pop(confirm);
                                        await _deleteCategory(
                                            cat['id'] as String,
                                            cat['name'] as String);
                                        setCat(() {}); setModal(() {});
                                      },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: Colors.red.shade600,
                                        foregroundColor: Colors.white,
                                        elevation: 0,
                                        shape: RoundedRectangleBorder(
                                            borderRadius:
                                                BorderRadius.circular(8))),
                                      child: Text('Delete', style: _ts(13))),
                                  ])),
                              child: Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                    color: Colors.red.shade50,
                                    borderRadius: BorderRadius.circular(8)),
                                child: Icon(Icons.delete_outline, size: 16,
                                    color: Colors.red.shade400))));
                        })),
            ])),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              style: ElevatedButton.styleFrom(
                backgroundColor: kExpPrimary, foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10))),
              child: Text('Done', style: _ts(13, w: FontWeight.w600))),
          ]);
      }));
  }

  // ── Add/Edit Expense Dialog ───────────────────────────────────────────────
  void _showExpenseDialog({Map<String, dynamic>? existing}) {
    final isEdit    = existing != null;
    final amountC   = TextEditingController(
        text: isEdit ? (existing['amount'] as double).toStringAsFixed(2) : '');
    final descC     = TextEditingController(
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
                colorScheme: const ColorScheme.light(primary: kExpPrimary),
                textTheme: Theme.of(c).textTheme.apply(fontFamily: 'Poppins')),
              child: child!));
          if (picked != null) setS(() => date = picked);
        }

        return Dialog(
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
                  decoration: BoxDecoration(color: kExpRedBg,
                      borderRadius: BorderRadius.circular(12)),
                  child: const Icon(Icons.money_off_rounded,
                      color: kExpRed, size: 22)),
                const SizedBox(width: 12),
                Text(isEdit ? 'Edit Expense' : 'Add Expense',
                    style: _ts(18, w: FontWeight.bold)),
              ]),
              const SizedBox(height: 20),

              // Amount
              _label('Amount'), const SizedBox(height: 6),
              _numField(amountC, '0.00', prefix: '₱'),
              const SizedBox(height: 16),

              // Category + Manage
              Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                _label('Category'),
                GestureDetector(
                  onTap: () => _showManageCategories(setModal: setS),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.settings_outlined, size: 13,
                        color: kExpPrimary.withOpacity(0.8)),
                    const SizedBox(width: 4),
                    Text('Manage', style: _ts(11, w: FontWeight.w600,
                        color: kExpPrimary)
                        .copyWith(decoration: TextDecoration.underline)),
                  ])),
              ]),
              const SizedBox(height: 6),
              Container(
                height: 44, padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.shade300),
                    borderRadius: BorderRadius.circular(10)),
                child: DropdownButtonHideUnderline(child: DropdownButton<String>(
                  value: _categories.any((c) => c['name'] == category)
                      ? category : null,
                  hint: Text('Select category',
                      style: _ts(12, color: Colors.grey.shade400)),
                  isExpanded: true,
                  icon: const Icon(Icons.keyboard_arrow_down, size: 18),
                  style: _ts(13, color: Colors.black87),
                  items: _categories.map((c) => DropdownMenuItem(
                      value: c['name'] as String,
                      child: Text(c['name'] as String, style: _ts(13)))).toList(),
                  onChanged: (v) => setS(() => category = v),
                ))),
              const SizedBox(height: 16),

              // Date
              _label('Date'), const SizedBox(height: 6),
              GestureDetector(
                onTap: pickDate,
                child: Container(
                  height: 44, padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(10),
                      color: Colors.grey.shade50),
                  child: Row(children: [
                    Icon(Icons.calendar_today_outlined, size: 16,
                        color: Colors.grey.shade500),
                    const SizedBox(width: 8),
                    Expanded(child: Text(_fmtDate(date),
                        style: _ts(13, color: Colors.black87))),
                    Icon(Icons.edit_calendar_outlined, size: 14,
                        color: Colors.grey.shade400),
                  ]))),
              const SizedBox(height: 16),

              // Description
              _label('Description (optional)'), const SizedBox(height: 6),
              _field(descC, 'e.g. Monthly electricity bill', maxLines: 2),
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
                    final amount = double.tryParse(amountC.text.trim()) ?? 0;
                    if (amount <= 0) {
                      _snack('Enter a valid amount', Colors.orange); return;
                    }
                    if (category == null) {
                      _snack('Please select a category', Colors.orange); return;
                    }
                    setS(() => saving = true);
                    final data = {
                      'amount':      amount,
                      'category':    category!,
                      'description': descC.text.trim(),
                      'date':        _iso(date),
                    };
                    if (isEdit) {
                      await _updateExpense(existing['id'] as String, data);
                    } else {
                      await _saveExpense(data);
                    }
                    if (ctx.mounted) Navigator.pop(ctx);
                  },
                  style: ElevatedButton.styleFrom(
                      backgroundColor: kExpPrimary, foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10)),
                      elevation: 0),
                  child: saving
                      ? const SizedBox(height: 18, width: 18,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : Text(isEdit ? 'Update' : 'Save Expense',
                          style: _ts(14, w: FontWeight.w600)))),
              ]),
            ])));
      }));
  }

  void _confirmDelete(String id, double amount, String category) =>
      showDialog<void>(context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: Colors.white, surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('Delete Expense', style: _ts(16, w: FontWeight.bold)),
          content: Text(
            'Delete ₱${amount.toStringAsFixed(2)} ($category)?\nThis cannot be undone.',
            style: _ts(13, color: Colors.black54)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx),
                child: Text('Cancel', style: _ts(13, color: Colors.grey.shade600))),
            ElevatedButton(
              onPressed: () async { Navigator.pop(ctx); await _deleteExpense(id); },
              style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.red.shade600,
                  foregroundColor: Colors.white, elevation: 0,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8))),
              child: Text('Delete', style: _ts(13))),
          ]));

  // ── Build ─────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color(0xFFF5F5F5),
    body: SafeArea(child: Column(children: [

      // Header
      Container(color: Colors.white,
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            GestureDetector(onTap: () => Navigator.pop(context),
              child: const Padding(padding: EdgeInsets.only(right: 10),
                child: Icon(Icons.arrow_back_ios_new_rounded, size: 18,
                    color: kExpText))),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
                children: [
              Text('Expenses', style: _ts(24, w: FontWeight.w800, color: kExpText)
                  .copyWith(letterSpacing: -0.5)),
              Text('Track your bakery costs',
                  style: _ts(12, color: kExpSubtext)),
            ])),
            // Add button
            GestureDetector(
              onTap: () => _showExpenseDialog(),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: kExpPrimary,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [BoxShadow(color: kExpPrimary.withOpacity(0.25),
                        blurRadius: 8, offset: const Offset(0, 3))]),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  const Icon(Icons.add_rounded, color: Colors.white, size: 16),
                  const SizedBox(width: 4),
                  Text('Add', style: _ts(12, w: FontWeight.w600, color: Colors.white)),
                ]))),
          ]),
          const SizedBox(height: 16),

          // Summary cards
          Row(children: [
            _summaryCard('Today',      _todayTotal,  kExpRed,    kExpRedBg),
            const SizedBox(width: 8),
            _summaryCard('This Week',  _weekTotal,   kExpOrange, kExpOrangeBg),
            const SizedBox(width: 8),
            _summaryCard('This Month', _monthTotal,  kExpPrimary, kExpBlueBg),
          ]),
        ])),

      // List
      Expanded(child: _loading
          ? const Center(child: CircularProgressIndicator(color: kExpPrimary))
          : _error != null
              ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_error!, style: _ts(13, color: Colors.red)),
                  const SizedBox(height: 12),
                  ElevatedButton(onPressed: _fetchExpenses,
                      style: ElevatedButton.styleFrom(
                          backgroundColor: kExpPrimary),
                      child: Text('Retry', style: _ts(13, color: Colors.white))),
                ]))
              : _expenses.isEmpty
                  ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 64, height: 64,
                        decoration: const BoxDecoration(
                            color: kExpRedBg, shape: BoxShape.circle),
                        child: const Icon(Icons.money_off_rounded,
                            size: 28, color: kExpRed)),
                      const SizedBox(height: 14),
                      Text('No expenses yet',
                          style: _ts(15, w: FontWeight.w700, color: kExpText)),
                      const SizedBox(height: 4),
                      Text('Tap Add to record your first expense',
                          style: _ts(12, color: kExpSubtext)),
                    ]))
                  : RefreshIndicator(color: kExpPrimary, onRefresh: _fetchExpenses,
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                        itemCount: _expenses.length,
                        itemBuilder: (_, i) => _expenseCard(_expenses[i])))),
    ])),
  );

  // ── Summary Card ──────────────────────────────────────────────────────────
  Widget _summaryCard(String label, double amount, Color fg, Color bg) =>
      Expanded(child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: _ts(10, w: FontWeight.w600, color: fg.withOpacity(0.8))),
          const SizedBox(height: 4),
          Text('₱${amount >= 1000 ? '${(amount / 1000).toStringAsFixed(1)}k'
              : amount.toStringAsFixed(2)}',
              style: _ts(15, w: FontWeight.w800, color: fg),
              maxLines: 1, overflow: TextOverflow.ellipsis),
        ])));

  // ── Expense Card ──────────────────────────────────────────────────────────
  Widget _expenseCard(Map<String, dynamic> e) {
    final amount      = e['amount'] as double;
    final category    = e['category'] as String;
    final description = e['description'] as String;
    final date        = e['date'] as DateTime;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [BoxShadow(color: Colors.grey.shade200,
              blurRadius: 6, offset: const Offset(0, 3))]),
      child: Padding(padding: const EdgeInsets.all(14),
        child: Row(children: [
          // Date badge
          Container(width: 46, height: 46,
            decoration: BoxDecoration(color: kExpRedBg,
                borderRadius: BorderRadius.circular(12)),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(_months[date.month], style: _ts(9, w: FontWeight.w700,
                  color: kExpRed)),
              Text('${date.day}', style: _ts(16, w: FontWeight.w800,
                  color: kExpRed)),
            ])),
          const SizedBox(width: 12),

          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Text(category, style: _ts(14, w: FontWeight.bold, color: kExpText)),
            if (description.isNotEmpty) ...[
              const SizedBox(height: 3),
              Text(description, style: _ts(12, color: kExpSubtext),
                  maxLines: 1, overflow: TextOverflow.ellipsis),
            ],
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: kExpBlueBg,
                  borderRadius: BorderRadius.circular(20)),
              child: Text(_fmtDate(date),
                  style: _ts(10, w: FontWeight.w600, color: kExpBlue))),
          ])),

          const SizedBox(width: 8),
          Text('₱${amount.toStringAsFixed(2)}',
              style: _ts(15, w: FontWeight.w800, color: kExpRed)),
          const SizedBox(width: 4),

          PopupMenuButton<String>(
            padding: EdgeInsets.zero,
            icon: Icon(Icons.more_vert, size: 20, color: Colors.grey.shade400),
            color: Colors.white, surfaceTintColor: Colors.transparent,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            onSelected: (v) {
              if (v == 'edit')   _showExpenseDialog(existing: e);
              if (v == 'delete') _confirmDelete(e['id'] as String, amount, category);
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'edit', child: Row(children: [
                Icon(Icons.edit_outlined, size: 16, color: kExpPrimary),
                const SizedBox(width: 8),
                Text('Edit', style: _ts(13))])),
              PopupMenuItem(value: 'delete', child: Row(children: [
                Icon(Icons.delete_outline, size: 16, color: Colors.red.shade400),
                const SizedBox(width: 8),
                Text('Delete', style: _ts(13, color: Colors.red.shade400))])),
            ]),
        ])));
  }
}