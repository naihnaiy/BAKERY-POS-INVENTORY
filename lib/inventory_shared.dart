// ignore: avoid_web_libraries_in_flutter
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
const Color kGreen    = Color(0xFF1B7E4B);
const Color kGreenBg  = Color(0xFFE6F4ED);
const Color kOrange   = Color(0xFFCC5500);
const Color kOrangeBg = Color(0xFFFFF0E6);
const Color kRed      = Color(0xFFB91C1C);
const Color kRedBg    = Color(0xFFFFEEEE);
const Color kBlue     = Color(0xFF1D6FA4);
const Color kBlueBg   = Color(0xFFE8F2FA);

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
    .replaceAll('\u2014', '-')   // em dash —
    .replaceAll('\u2013', '-')   // en dash –
    .replaceAll('\u00B7', '.')   // middle dot ·
    .replaceAll('\u20B1', 'PHP') // peso sign ₱
    .replaceAll('\u2019', "'")   // right single quote '
    .replaceAll('\u2018', "'")   // left single quote '
    .replaceAll('\u201C', '"')   // left double quote "
    .replaceAll('\u201D', '"');  // right double quote "

String reasonLabel(String r) => const {
  'damaged':    'Damaged',
  'expired':    'Expired',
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

Widget ivAdjToggle(bool isAdd, ValueChanged<bool> onChanged) => Container(
  decoration: BoxDecoration(
      color: kSurface, borderRadius: BorderRadius.circular(10)),
  padding: const EdgeInsets.all(3),
  child: Row(children: [
    Expanded(child: GestureDetector(onTap: () => onChanged(false),
      child: AnimatedContainer(duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
            color: !isAdd ? kRed : Colors.transparent,
            borderRadius: BorderRadius.circular(8)),
        child: Text('- Deduct', textAlign: TextAlign.center,
            style: ts(13, w: FontWeight.w600,
                color: !isAdd ? Colors.white : kSubtext))))),
    Expanded(child: GestureDetector(onTap: () => onChanged(true),
      child: AnimatedContainer(duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
            color: isAdd ? kGreen : Colors.transparent,
            borderRadius: BorderRadius.circular(8)),
        child: Text('+ Add', textAlign: TextAlign.center,
            style: ts(13, w: FontWeight.w600,
                color: isAdd ? Colors.white : kSubtext)))))]));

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

/// Converts List<List<dynamic>> rows to a proper UTF-8 CSV string.
/// Always run all string values through [csvSafe] before passing rows here.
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