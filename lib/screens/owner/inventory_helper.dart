import 'dart:html' as html;
import 'dart:convert';
import 'dart:typed_data';
import 'package:csv/csv.dart';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

// ── Constants ─────────────────────────────────────────────────────────────────
const Color kPrimary  = Color(0xFF355872);
const Color kSurface  = Color(0xFFF7F8FA);
const Color kText     = Color(0xFF1A2535);
const Color kSubtext  = Color(0xFF8A96A3);
const Color kDivider  = Color(0xFFECEEF1);
const Color kGreen    = Color(0xFF2ECC71);
const Color kGreenBg  = Color(0xFFE8FDF2);
const Color kOrange   = Color(0xFFE67E22);
const Color kOrangeBg = Color(0xFFFEF3E8);
const Color kRed      = Color(0xFFE74C3C);
const Color kRedBg    = Color(0xFFFEEBE9);
const Color kBlue     = Color(0xFF1D6FA4);
const Color kBlueBg   = Color(0xFFE8F2FA);
const Color kAccent   = Color(0xFF4A90D9);
const Color kAccentBg = Color(0xFFEBF4FF);
// ── Typography ────────────────────────────────────────────────────────────────
TextStyle ts(double size, {FontWeight w = FontWeight.normal, Color? color}) =>
    TextStyle(fontSize: size, fontWeight: w, color: color, fontFamily: 'Poppins');

// ── Formatters ────────────────────────────────────────────────────────────────
const mo = ['','Jan','Feb','Mar','Apr','May','Jun',
             'Jul','Aug','Sep','Oct','Nov','Dec'];

String fmtDay(DateTime d) => '${mo[d.month]} ${d.day}, ${d.year}';

String fmtQty(num v) =>
    v == v.truncate() ? v.toInt().toString() : v.toStringAsFixed(1);

// UI version — uses special chars, fine for display only
String fmtDateTime(DateTime dt) {
  final h  = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final ap = dt.hour < 12 ? 'AM' : 'PM';
  return '${mo[dt.month]} ${dt.day} · $h:${dt.minute.toString().padLeft(2, '0')} $ap';
}

// CSV/Excel safe version — NO special unicode chars
String fmtDateTimeCsv(DateTime dt) {
  final h  = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final ap = dt.hour < 12 ? 'AM' : 'PM';
  return '${mo[dt.month]} ${dt.day}, ${dt.year} $h:${dt.minute.toString().padLeft(2, '0')} $ap';
}

// Safe string — strips em dash and other non-ASCII for CSV
String csvSafe(String s) => s
    .replaceAll('\u2014', '-')  
    .replaceAll('\u2013', '-')  
    .replaceAll('\u00B7', '.')  
    .replaceAll('\u20B1', 'PHP')
    .replaceAll('\u2019', "'")  
    .replaceAll('\u2018', "'")  
    .replaceAll('\u201C', '"')  
    .replaceAll('\u201D', '"'); 

String reasonLabel(String r) => const {
  'damaged':    'Damaged',
  'expired':    'Expired',
  'disposed':   'Disposed',  
  'correction': 'Correction',
  'restock':    'Restock',
  'other':      'Other',
}[r] ?? r;

// ── Expiry ────────────────────────────────────────────────────────────────────
enum ExpStatus { fresh, soon, expired, none }

ExpStatus expStatus(DateTime? d) {
  if (d == null) return ExpStatus.none;
  final diff = d.difference(DateUtils.dateOnly(DateTime.now())).inDays;
  if (diff < 0)  return ExpStatus.expired;
  if (diff <= 1) return ExpStatus.soon;
  return ExpStatus.fresh;
}

Color expBg(ExpStatus s) => switch (s) {
  ExpStatus.expired => kRedBg,
  ExpStatus.soon    => kOrangeBg,
  ExpStatus.fresh   => kGreenBg,
  ExpStatus.none    => const Color(0xFFF0F1F3),
};

Color expFg(ExpStatus s) => switch (s) {
  ExpStatus.expired => kRed,
  ExpStatus.soon    => kOrange,
  ExpStatus.fresh   => kGreen,
  ExpStatus.none    => kSubtext,
};

String expText(DateTime? d) {
  if (d == null) return 'No expiry';
  final diff = d.difference(DateUtils.dateOnly(DateTime.now())).inDays;
  if (diff < 0)  return 'Expired ${-diff}d ago';
  if (diff == 0) return 'Expires today';
  if (diff == 1) return 'Expires tomorrow';
  return 'Exp ${fmtDay(d)}';
}

// ── Shared Widgets ────────────────────────────────────────────────────────────
Widget ivChip(String label, Color bg, Color fg) => Container(
  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
  decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
  child: Text(label, style: ts(10, w: FontWeight.w600, color: fg)));

Widget ivImg(String? url, {double size = 48}) => Container(
  width: size, height: size,
  decoration: BoxDecoration(
      color: const Color(0xFFF0F1F3),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: kDivider)),
  child: url != null
      ? ClipRRect(borderRadius: BorderRadius.circular(10),
          child: Image.network(url, fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Icon(
                  Icons.broken_image_outlined,
                  color: kSubtext, size: size * 0.38)))
      : Icon(Icons.image_outlined, color: kSubtext, size: size * 0.38));

Widget ivEmpty(IconData icon, String title, String sub) =>
    Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
      Container(width: 64, height: 64,
        decoration: const BoxDecoration(color: kBlueBg, shape: BoxShape.circle),
        child: Icon(icon, size: 28, color: kBlue)),
      const SizedBox(height: 14),
      Text(title, style: ts(15, w: FontWeight.w700, color: kText)),
      const SizedBox(height: 4),
      Text(sub, style: ts(12, color: kSubtext), textAlign: TextAlign.center)]));

Widget ivCard({required Widget child, Color? border, VoidCallback? onTap}) =>
    GestureDetector(onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border ?? kDivider),
          boxShadow: [BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 8, offset: const Offset(0, 2))]),
        child: Padding(padding: const EdgeInsets.all(12), child: child)));

Widget ivSectionHeader(String emoji, String title, int count, Color color) =>
    Padding(
      padding: const EdgeInsets.only(bottom: 10, top: 4),
      child: Row(children: [
        Text(emoji, style: const TextStyle(fontSize: 14)),
        const SizedBox(width: 6),
        Text(title, style: ts(13, w: FontWeight.w700, color: color)),
        const SizedBox(width: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              borderRadius: BorderRadius.circular(20)),
          child: Text('$count', style: ts(10, w: FontWeight.w700, color: color)))]));

Widget ivDetailRow(String label, String value) => Padding(
  padding: const EdgeInsets.only(bottom: 10),
  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    SizedBox(width: 58, child: Text(label, style: ts(12, color: kSubtext))),
    Expanded(child: Text(value, style: ts(12, w: FontWeight.w600, color: kText)))]));

InputDecoration ivDeco(String hint) => InputDecoration(
  hintText: hint, hintStyle: ts(12, color: kSubtext),
  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
  border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: kDivider)),
  enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: kDivider)),
  focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: kPrimary, width: 1.5)));

// REPLACE ivAdjToggle in inventory_helper.dart
Widget ivAdjToggle(bool isAdd, ValueChanged<bool> onChanged) =>
    Row(children: [
      Expanded(child: GestureDetector(
        onTap: () => onChanged(false),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: !isAdd ? kRedBg : Colors.white,
            borderRadius: const BorderRadius.horizontal(left: Radius.circular(10)),
            border: Border.all(color: !isAdd ? kRed : kDivider, width: 1.5),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.remove_rounded, color: !isAdd ? kRed : kSubtext, size: 16),
            const SizedBox(width: 6),
            Text('Deduct', style: ts(13, w: FontWeight.w600,
                color: !isAdd ? kRed : kSubtext)),
          ]),
        ),
      )),
      Expanded(child: GestureDetector(
        onTap: () => onChanged(true),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isAdd ? kGreenBg : Colors.white,
            borderRadius: const BorderRadius.horizontal(right: Radius.circular(10)),
            border: Border.all(color: isAdd ? kGreen : kDivider, width: 1.5),
          ),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(Icons.add_rounded, color: isAdd ? kGreen : kSubtext, size: 16),
            const SizedBox(width: 6),
            Text('Add', style: ts(13, w: FontWeight.w600,
                color: isAdd ? kGreen : kSubtext)),
          ]),
        ),
      )),
    ]);

Widget ivReasonDropdown(String value, List<Map<String, String>> items,
    ValueChanged<String?> onChanged) =>
    Container(height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
          border: Border.all(color: kDivider),
          borderRadius: BorderRadius.circular(10)),
      child: DropdownButtonHideUnderline(child: DropdownButton<String>(
        value: value, isExpanded: true,
        icon: const Icon(Icons.keyboard_arrow_down_rounded,
            size: 18, color: kSubtext),
        style: ts(13, color: kText),
        items: items.map((r) => DropdownMenuItem(
            value: r['value'],
            child: Text(r['label']!, style: ts(13, color: kText)))).toList(),
        onChanged: onChanged)));

Widget ivAdjActions(bool saving, VoidCallback onApply, VoidCallback onCancel) =>
    Row(children: [
      Expanded(child: OutlinedButton(onPressed: onCancel,
        style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
            side: const BorderSide(color: kDivider),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10))),
        child: Text('Cancel', style: ts(14, color: kSubtext)))),
      const SizedBox(width: 12),
      Expanded(child: ElevatedButton(onPressed: saving ? null : onApply,
        style: ElevatedButton.styleFrom(
            backgroundColor: kPrimary, foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 14),
            elevation: 0,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10))),
        child: saving
            ? const SizedBox(width: 18, height: 18,
                child: CircularProgressIndicator(
                    color: Colors.white, strokeWidth: 2))
            : Text('Apply', style: ts(14, w: FontWeight.w600))))]);

// ── Models ────────────────────────────────────────────────────────────────────
class ProdAdj {
  final String id, productId, productName, reason, performedBy;
  final double qtyChange;
  final String? notes;
  final DateTime createdAt;

  const ProdAdj({
    required this.id, required this.productId, required this.productName,
    required this.reason, required this.qtyChange, required this.createdAt,
    required this.performedBy, this.notes,
  });

  factory ProdAdj.from(Map<String, dynamic> r) => ProdAdj(
    id:          r['id']          as String,
    productId:   r['product_id']  as String,
    productName: csvSafe(r['products']?['name'] as String? ?? '-'),
    reason:      r['reason']      as String? ?? 'other',
    qtyChange:   ((r['qty_change'] ?? 0) as num).toDouble(),
    notes:       r['notes']       as String?,
    createdAt:   DateTime.tryParse(r['created_at'] as String? ?? '') ?? DateTime.now(),
    performedBy: csvSafe(r['profiles']?['full_name'] as String? ?? '-'),
  );
}

class MatAdj {
  final String id, materialId, materialName, movementType, performedBy;
  final double qtyChange;
  final String? notes;
  final DateTime createdAt;

  const MatAdj({
    required this.id, required this.materialId, required this.materialName,
    required this.movementType, required this.qtyChange, required this.createdAt,
    required this.performedBy, this.notes,
  });

  factory MatAdj.from(Map<String, dynamic> r) => MatAdj(
    id:           r['id']                as String,
    materialId:   r['raw_material_id']   as String,
    materialName: csvSafe(r['raw_materials']?['name'] as String? ?? '-'),
    movementType: r['movement_type']     as String? ?? 'other',
    qtyChange:    ((r['qty_change'] ?? 0) as num).toDouble(),
    notes:        r['notes']             as String?,
    createdAt:    DateTime.tryParse(r['created_at'] as String? ?? '') ?? DateTime.now(),
    performedBy:  csvSafe(r['profiles']?['full_name'] as String? ?? '-'),
  );
}

// ── Export Helpers ────────────────────────────────────────────────────────────

String buildCsvString(List<List<dynamic>> rows) {
  // Sanitize every cell
  final safe = rows.map((row) =>
    row.map((cell) => cell is String ? csvSafe(cell) : cell).toList()
  ).toList();
  return const ListToCsvConverter().convert(safe);
}

void downloadCsv(String csvString, String filename) {
  final Uint8List bytes = Uint8List.fromList([
    0xEF, 0xBB, 0xBF, // UTF-8 BOM so Excel opens correctly
    ...utf8.encode(csvString),
  ]);
  final blob = html.Blob([bytes], 'text/csv');
  final url  = html.Url.createObjectUrlFromBlob(blob);
  html.AnchorElement(href: url)
    ..setAttribute('download', filename)
    ..click();
  html.Url.revokeObjectUrl(url);
}

void downloadExcel(String csvString, String filename) {
  final Uint8List bytes = Uint8List.fromList([
    0xEF, 0xBB, 0xBF, // UTF-8 BOM
    ...utf8.encode(csvString),
  ]);
  // Use .xls extension with tab-separated for true Excel compatibility
  final blob = html.Blob([bytes], 'application/vnd.ms-excel');
  final url  = html.Url.createObjectUrlFromBlob(blob);
  html.AnchorElement(href: url)
    ..setAttribute('download', filename)
    ..click();
  html.Url.revokeObjectUrl(url);
}

Future<void> sharePdf(pw.Document pdf, String filename) async =>
    Printing.sharePdf(bytes: await pdf.save(), filename: filename);

pw.TableBorder get pdfTableBorder =>
    const pw.TableBorder(bottom: pw.BorderSide(color: PdfColors.grey300));

pw.TextStyle pdfHeader() =>
    pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white);

// ── Log Date Filter ───────────────────────────────────────────────────────────
enum LogDateFilter { today, thisWeek, thisMonth, threeMonths, custom }

extension LogDateFilterExt on LogDateFilter {
  String get label {
    switch (this) {
      case LogDateFilter.today:       return 'Today';
      case LogDateFilter.thisWeek:    return 'This Week';
      case LogDateFilter.thisMonth:   return 'This Month';
      case LogDateFilter.threeMonths: return '3 Months';
      case LogDateFilter.custom:      return 'Custom';
    }
  }
}

// ── Date range resolver ───────────────────────────────────────────────────────
({DateTime start, DateTime end}) logDateRange(
  LogDateFilter filter, {
  DateTime? customStart,
  DateTime? customEnd,
}) {
  final now   = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  switch (filter) {
    case LogDateFilter.today:
      return (start: today, end: today);
    case LogDateFilter.thisWeek:
      return (start: today.subtract(Duration(days: today.weekday - 1)), end: today);
    case LogDateFilter.thisMonth:
      return (start: DateTime(now.year, now.month, 1), end: today);
    case LogDateFilter.threeMonths:
      return (start: DateTime(now.year, now.month - 2, 1), end: today);
    case LogDateFilter.custom:
      return (start: customStart ?? today, end: customEnd ?? today);
  }
}

// ── Reusable date filter chips widget ─────────────────────────────────────────
Widget logDateFilterChips({
  required LogDateFilter selected,
  DateTime? customStart,
  DateTime? customEnd,
  required ValueChanged<LogDateFilter> onChanged,
  required VoidCallback onCustomTap,
  Color accentColor = kPrimary,
}) {
  String _fmt(DateTime d) {
    const mo = ['','Jan','Feb','Mar','Apr','May','Jun',
                 'Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${mo[d.month]} ${d.day}';
  }

  return SizedBox(
    height: 36,
    child: ListView(
      scrollDirection: Axis.horizontal,
      children: LogDateFilter.values.map((f) {
        final isSelected = selected == f;
        final isCustom   = f == LogDateFilter.custom;
        final label = isCustom && isSelected &&
            customStart != null && customEnd != null
            ? '${_fmt(customStart)} – ${_fmt(customEnd)}'
            : f.label;
        return Padding(
          padding: const EdgeInsets.only(right: 8),
          child: GestureDetector(
            onTap: () => isCustom ? onCustomTap() : onChanged(f),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: isSelected ? accentColor : Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(
                    color: isSelected ? accentColor : kDivider,
                    width: isSelected ? 0 : 1.2),
                boxShadow: isSelected
                    ? [BoxShadow(color: accentColor.withOpacity(0.25),
                        blurRadius: 8, offset: const Offset(0, 3))]
                    : [],
              ),
              child: Text(label,
                  style: ts(12,
                      w: isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected ? Colors.white : kSubtext)),
            ),
          ),
        );
      }).toList(),
    ),
  );
}

// ── Reusable custom range picker dialog ───────────────────────────────────────
Future<({DateTime start, DateTime end})?> showLogCustomRangePicker(
  BuildContext context, {
  DateTime? initialStart,
  DateTime? initialEnd,
  Color accentColor = kPrimary,
}) async {
  final now = DateTime.now();
  DateTime? tempStart = initialStart;
  DateTime? tempEnd   = initialEnd;

  String _fmt(DateTime d) {
    const mo = ['','Jan','Feb','Mar','Apr','May','Jun',
                 'Jul','Aug','Sep','Oct','Nov','Dec'];
    return '${mo[d.month]} ${d.day}';
  }

  ({DateTime start, DateTime end})? result;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setSheet) {
      Future<void> pickStart() async {
        final picked = await showDatePicker(
          context: ctx,
          initialDate: tempStart ?? now,
          firstDate: DateTime(2020),
          lastDate: now,
          builder: (c, child) => Theme(
            data: Theme.of(c).copyWith(
                colorScheme: ColorScheme.light(primary: accentColor)),
            child: SizedBox(width: 320, height: 400, child: child!)));
        if (picked != null) setSheet(() => tempStart = picked);
      }

      Future<void> pickEnd() async {
        final picked = await showDatePicker(
          context: ctx,
          initialDate: tempEnd ?? now,
          firstDate: tempStart ?? DateTime(2020),
          lastDate: now,
          builder: (c, child) => Theme(
            data: Theme.of(c).copyWith(
                colorScheme: ColorScheme.light(primary: accentColor)),
            child: SizedBox(width: 320, height: 400, child: child!)));
        if (picked != null) setSheet(() => tempEnd = picked);
      }

      return Dialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        insetPadding: EdgeInsets.symmetric( horizontal: MediaQuery.of(context).size.width * 0.3, vertical: 120,),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Container(width: 38, height: 38,
                decoration: BoxDecoration(
                    color: kBlueBg, borderRadius: BorderRadius.circular(10)),
                child: const Icon(Icons.tune_outlined, color: kBlue, size: 18)),
              const SizedBox(width: 12),
              Text('Custom Date Range', style: ts(16, w: FontWeight.w700)),
            ]),
            const SizedBox(height: 20),
            Row(children: [
              Expanded(child: GestureDetector(
                onTap: pickStart,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: kSurface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: tempStart != null ? accentColor : kDivider,
                        width: tempStart != null ? 1.5 : 1)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('From', style: ts(10, w: FontWeight.w600, color: kSubtext)),
                    const SizedBox(height: 6),
                    Row(children: [
                      Icon(Icons.calendar_today_outlined, size: 14,
                          color: tempStart != null ? accentColor : kSubtext),
                      const SizedBox(width: 6),
                      Text(tempStart != null ? _fmt(tempStart!) : 'Select date',
                          style: ts(13, w: FontWeight.w600,
                              color: tempStart != null ? kText : kSubtext)),
                    ]),
                  ]),
                ),
              )),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Icon(Icons.arrow_forward_rounded, color: kSubtext, size: 18)),
              Expanded(child: GestureDetector(
                onTap: pickEnd,
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: kSurface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                        color: tempEnd != null ? accentColor : kDivider,
                        width: tempEnd != null ? 1.5 : 1)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('To', style: ts(10, w: FontWeight.w600, color: kSubtext)),
                    const SizedBox(height: 6),
                    Row(children: [
                      Icon(Icons.calendar_today_outlined, size: 14,
                          color: tempEnd != null ? accentColor : kSubtext),
                      const SizedBox(width: 6),
                      Text(tempEnd != null ? _fmt(tempEnd!) : 'Select date',
                          style: ts(13, w: FontWeight.w600,
                              color: tempEnd != null ? kText : kSubtext)),
                    ]),
                  ]),
                ),
              )),
            ]),
            const SizedBox(height: 20),
            const Divider(color: kDivider),
            const SizedBox(height: 12),
            Align(alignment: Alignment.centerLeft,
                child: Text('Quick presets',
                    style: ts(11, w: FontWeight.w600, color: kSubtext))),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              _presetChip('Last 7 days',  setSheet, () { tempStart = now.subtract(const Duration(days: 6));  tempEnd = now; }),
              _presetChip('Last 14 days', setSheet, () { tempStart = now.subtract(const Duration(days: 13)); tempEnd = now; }),
              _presetChip('Last 30 days', setSheet, () { tempStart = now.subtract(const Duration(days: 29)); tempEnd = now; }),
              _presetChip('Last month',   setSheet, () {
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
                    side: const BorderSide(color: kDivider),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12))),
                child: Text('Cancel', style: ts(14, color: kSubtext)))),
              const SizedBox(width: 12),
              Expanded(child: ElevatedButton(
                onPressed: tempStart != null && tempEnd != null ? () {
                  result = (start: tempStart!, end: tempEnd!);
                  Navigator.pop(ctx);
                } : null,
                style: ElevatedButton.styleFrom(
                    backgroundColor: accentColor, foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12)),
                    elevation: 0),
                child: Text('Apply Range', style: ts(14, w: FontWeight.w700)))),
            ]),
          ]),
        ),
      );
    }),
  );
  return result;
}

Widget _presetChip(String label, StateSetter setSheet, VoidCallback onSet) =>
    GestureDetector(
      onTap: () => setSheet(onSet),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
            color: kBlueBg,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: kBlue.withOpacity(0.3))),
        child: Text(label, style: ts(11, w: FontWeight.w600, color: kBlue))));