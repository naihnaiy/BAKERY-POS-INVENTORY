// ignore: avoid_web_libraries_in_flutter
import 'dart:html' as html;
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:excel/excel.dart' as xl;
import 'package:printing/printing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'inventory_product.dart';
import 'inventory_material.dart';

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

// UI display only — contains special chars, do NOT use in CSV
String fmtDateTime(DateTime dt) {
  final h  = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final ap = dt.hour < 12 ? 'AM' : 'PM';
  return '${mo[dt.month]} ${dt.day} · $h:${dt.minute.toString().padLeft(2, '0')} $ap';
}

// CSV/Excel safe — no special unicode chars
String fmtDateTimeCsv(DateTime dt) {
  final h  = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final ap = dt.hour < 12 ? 'AM' : 'PM';
  return '${mo[dt.month]} ${dt.day}, ${dt.year} '
      '$h:${dt.minute.toString().padLeft(2, '0')} $ap';
}

// Strips problematic unicode from CSV cells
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
          child: Text('$count',
              style: ts(10, w: FontWeight.w700, color: color)))]));

Widget ivDetailRow(String label, String value) => Padding(
  padding: const EdgeInsets.only(bottom: 10),
  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
    SizedBox(width: 58, child: Text(label, style: ts(12, color: kSubtext))),
    Expanded(child: Text(value,
        style: ts(12, w: FontWeight.w600, color: kText)))]));

InputDecoration ivDeco(String hint) => InputDecoration(
  hintText: hint, hintStyle: ts(12, color: kSubtext),
  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: kDivider)),
  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: kDivider)),
  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10),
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
    id:          r['id']         as String,
    productId:   r['product_id'] as String,
    productName: csvSafe(r['products']?['name']  as String? ?? '-'),
    reason:      r['reason']     as String? ?? 'other',
    qtyChange:   ((r['qty_change'] ?? 0) as num).toDouble(),
    notes:       r['notes']      as String?,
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
    id:           r['id']               as String,
    materialId:   r['raw_material_id']  as String,
    materialName: csvSafe(r['raw_materials']?['name'] as String? ?? '-'),
    movementType: r['movement_type']    as String? ?? 'other',
    qtyChange:    ((r['qty_change'] ?? 0) as num).toDouble(),
    notes:        r['notes']            as String?,
    createdAt:    DateTime.tryParse(r['created_at'] as String? ?? '') ?? DateTime.now(),
    performedBy:  csvSafe(r['profiles']?['full_name'] as String? ?? '-'),
  );
}

// ── Export Helpers ────────────────────────────────────────────────────────────
String buildCsvString(List<List<dynamic>> rows) {
  final safe = rows.map((row) =>
    row.map((cell) => cell is String ? csvSafe(cell) : cell).toList()
  ).toList();
  // Manual CSV building to avoid any encoding issues
  return safe.map((row) => row.map((cell) {
    final s = '$cell';
    if (s.contains(',') || s.contains('"') || s.contains('\n')) {
      return '"${s.replaceAll('"', '""')}"';
    }
    return s;
  }).join(',')).join('\r\n');
}

void downloadCsv(String csvString, String filename) {
  final Uint8List bytes = Uint8List.fromList([
    0xEF, 0xBB, 0xBF, // UTF-8 BOM
    ...utf8.encode(csvString),
  ]);
  final blob = html.Blob([bytes], 'text/csv');
  final url  = html.Url.createObjectUrlFromBlob(blob);
  html.AnchorElement(href: url)
    ..setAttribute('download', filename)
    ..click();
  html.Url.revokeObjectUrl(url);
}

// ── Real Excel Builder ────────────────────────────────────────────────────────
Uint8List buildExcelBytes({
  required String title,
  required List<List<dynamic>> rows,
}) {
  final excel  = xl.Excel.createExcel();
  final sheet  = excel['Inventory'];
  excel.delete('Sheet1');

  // ── Styles
  final titleStyle = xl.CellStyle(
    bold: true,
    fontSize: 14,
    fontColorHex: xl.ExcelColor.fromHexString('#FFFFFF'),
    backgroundColorHex: xl.ExcelColor.fromHexString('#1A3A4A'),
  );
  final sectionStyle = xl.CellStyle(
    bold: true,
    fontSize: 11,
    fontColorHex: xl.ExcelColor.fromHexString('#FFFFFF'),
    backgroundColorHex: xl.ExcelColor.fromHexString('#355872'),
  );
  final headerStyle = xl.CellStyle(
    bold: true,
    fontSize: 10,
    fontColorHex: xl.ExcelColor.fromHexString('#FFFFFF'),
    backgroundColorHex: xl.ExcelColor.fromHexString('#4A90B8'),
    horizontalAlign: xl.HorizontalAlign.Center,
  );
  final evenRowStyle = xl.CellStyle(
    fontSize: 10,
    backgroundColorHex: xl.ExcelColor.fromHexString('#F0F4F7'),
  );
  final oddRowStyle = xl.CellStyle(
    fontSize: 10,
    backgroundColorHex: xl.ExcelColor.fromHexString('#FFFFFF'),
  );

  int rowIndex = 0;

  // ── Title row at the top
  sheet.cell(xl.CellIndex.indexByColumnRow(
      columnIndex: 0, rowIndex: rowIndex))
    ..value = xl.TextCellValue(title)
    ..cellStyle = titleStyle;
  sheet.setRowHeight(rowIndex, 28);
  rowIndex++;

  // blank row after title
  rowIndex++;

  // ── Track whether next row is a section title, header, or data
  // Sections start with a single-cell row (section title)
  // followed by a multi-cell header row
  // followed by data rows
  // separated by empty rows

  bool nextIsHeader = false;
  int dataRowCount  = 0;
  int maxCols       = 0;

  for (final row in rows) {
    // Empty row — spacer between sections
    if (row.isEmpty) {
      rowIndex++;
      nextIsHeader  = false;
      dataRowCount  = 0;
      continue;
    }

    // Single cell row = section title
    if (row.length == 1) {
      final label = row.first.toString();
      sheet.cell(xl.CellIndex.indexByColumnRow(
          columnIndex: 0, rowIndex: rowIndex))
        ..value = xl.TextCellValue(label)
        ..cellStyle = sectionStyle;
      // Merge across columns (up to maxCols or 9)
      final mergeEnd = maxCols > 0 ? maxCols - 1 : 8;
      if (mergeEnd > 0) {
        sheet.merge(
          xl.CellIndex.indexByColumnRow(
              columnIndex: 0, rowIndex: rowIndex),
          xl.CellIndex.indexByColumnRow(
              columnIndex: mergeEnd, rowIndex: rowIndex),
        );
      }
      sheet.setRowHeight(rowIndex, 22);
      rowIndex++;
      nextIsHeader = true;
      dataRowCount = 0;
      continue;
    }

    // Multi-cell row after section title = column headers
    if (nextIsHeader) {
      maxCols = row.length;
      for (int c = 0; c < row.length; c++) {
        sheet.cell(xl.CellIndex.indexByColumnRow(
            columnIndex: c, rowIndex: rowIndex))
          ..value = xl.TextCellValue(row[c].toString())
          ..cellStyle = headerStyle;
      }
      sheet.setRowHeight(rowIndex, 22);
      rowIndex++;
      nextIsHeader = false;
      dataRowCount = 0;
      continue;
    }

    // Data rows — alternating colors
    final style = dataRowCount % 2 == 0 ? evenRowStyle : oddRowStyle;
    for (int c = 0; c < row.length; c++) {
      final cell = sheet.cell(xl.CellIndex.indexByColumnRow(
          columnIndex: c, rowIndex: rowIndex));
      final val = row[c];
      if (val is int) {
        cell.value = xl.IntCellValue(val);
      } else if (val is double) {
        cell.value = xl.DoubleCellValue(val);
      } else {
        cell.value = xl.TextCellValue(val.toString());
      }
      cell.cellStyle = style;
    }
    sheet.setRowHeight(rowIndex, 18);
    rowIndex++;
    dataRowCount++;
  }

  // ── Column widths
  final widths = [12.0, 22.0, 16.0, 10.0, 8.0, 14.0, 14.0, 14.0, 14.0];
  for (int c = 0; c < widths.length; c++) {
    sheet.setColumnWidth(c, widths[c]);
  }

  final bytes = excel.encode();
  return Uint8List.fromList(bytes!);
}
void downloadExcel(String csvString, String filename) {
  // This is now unused — use downloadExcelBytes instead
  final Uint8List bytes = Uint8List.fromList([
    0xEF, 0xBB, 0xBF,
    ...utf8.encode(csvString),
  ]);
  final blob = html.Blob([bytes], 'application/vnd.ms-excel');
  final url  = html.Url.createObjectUrlFromBlob(blob);
  html.AnchorElement(href: url)
    ..setAttribute('download', filename)
    ..click();
  html.Url.revokeObjectUrl(url);
}

void downloadExcelBytes(Uint8List bytes, String filename) {
  final blob = html.Blob(
    [bytes],
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  );
  final url = html.Url.createObjectUrlFromBlob(blob);
  html.AnchorElement(href: url)
    ..setAttribute('download', filename)
    ..click();
  html.Url.revokeObjectUrl(url);
}

Future<void> sharePdf(pw.Document pdf, String filename) async =>
    Printing.sharePdf(bytes: await pdf.save(), filename: filename);

pw.TextStyle pdfHeader() =>
    pw.TextStyle(fontWeight: pw.FontWeight.bold, color: PdfColors.white);

// ── Screen ────────────────────────────────────────────────────────────────────
class InventoryScreen extends StatefulWidget {
  final ValueChanged<int>? onNavTap;
  const InventoryScreen({super.key, this.onNavTap});
  @override State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  bool _showProducts = true;
  bool _exporting    = false;

  final _prodKey = GlobalKey<InventoryProductViewState>();
  final _matKey  = GlobalKey<InventoryMaterialViewState>();

  List<Map<String, Object>> get _tabs =>
      _showProducts ? InventoryProductView.tabItems : InventoryMaterialView.tabItems;

  void _showExportDialog() {
    showModalBottomSheet<void>(
      context: context, backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 40, height: 4,
              decoration: BoxDecoration(
                  color: kDivider, borderRadius: BorderRadius.circular(2))),
          const SizedBox(height: 16),
          Text(_showProducts
              ? 'Export Products Inventory'
              : 'Export Raw Materials Inventory',
              style: ts(16, w: FontWeight.w700, color: kText)),
          const SizedBox(height: 4),
          Text('All tabs included', style: ts(12, color: kSubtext)),
          const SizedBox(height: 20),
          _exportOption(
              icon: Icons.picture_as_pdf_rounded, color: kRed, bg: kRedBg,
              label: 'Export as PDF', sub: 'Best for printing & sharing',
              onTap: () { Navigator.pop(ctx); _exportPdf(); }),
          const SizedBox(height: 10),
          _exportOption(
              icon: Icons.table_rows_rounded, color: kGreen, bg: kGreenBg,
              label: 'Export as CSV', sub: 'Compatible with Excel & Sheets',
              onTap: () { Navigator.pop(ctx); _exportCsv(); }),
          const SizedBox(height: 10),
          _exportOption(
              icon: Icons.grid_on_rounded, color: kBlue, bg: kBlueBg,
              label: 'Export as Excel (.xlsx)',
              sub: 'Formatted spreadsheet with colors',
              onTap: () { Navigator.pop(ctx); _exportExcel(); })
        ])));
  }

  Widget _exportOption({
    required IconData icon, required Color color, required Color bg,
    required String label, required String sub, required VoidCallback onTap,
  }) =>
      GestureDetector(onTap: onTap,
        child: Container(padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: kSurface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: kDivider)),
          child: Row(children: [
            Container(width: 44, height: 44,
                decoration: BoxDecoration(
                    color: bg, borderRadius: BorderRadius.circular(10)),
                child: Icon(icon, color: color, size: 22)),
            const SizedBox(width: 14),
            Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: ts(13, w: FontWeight.w700, color: kText)),
              Text(sub, style: ts(11, color: kSubtext))])),
            Icon(Icons.chevron_right_rounded, color: kSubtext, size: 20)])));

  Future<void> _exportCsv() async {
    setState(() => _exporting = true);
    try {
      final rows = _showProducts
          ? _prodKey.currentState!.buildCsvRows()
          : _matKey.currentState!.buildCsvRows();
      final name = _showProducts
          ? 'products_inventory' : 'materials_inventory';
      downloadCsv(buildCsvString(rows),
          '${name}_${DateTime.now().millisecondsSinceEpoch}.csv');
      _snack('CSV downloaded!');
    } catch (e) { _snack('Export failed: $e', isError: true); }
    finally { setState(() => _exporting = false); }
  }

Future<void> _exportExcel() async {
  setState(() => _exporting = true);
  try {
    final rows = _showProducts
        ? _prodKey.currentState!.buildCsvRows()
        : _matKey.currentState!.buildCsvRows();
    final name = _showProducts
        ? 'products_inventory' : 'materials_inventory';
    final bytes = buildExcelBytes(
      title: _showProducts ? 'Products Inventory' : 'Raw Materials Inventory',
      rows: rows,
    );
    downloadExcelBytes(bytes, '${name}_${DateTime.now().millisecondsSinceEpoch}.xlsx');
    _snack('Excel downloaded!');
  } catch (e) { _snack('Export failed: $e', isError: true); }
  finally { setState(() => _exporting = false); }
}

  Future<void> _exportPdf() async {
    setState(() => _exporting = true);
    try {
      final pdf  = _showProducts
          ? _prodKey.currentState!.buildPdf()
          : _matKey.currentState!.buildPdf();
      final name = _showProducts
          ? 'products_inventory' : 'materials_inventory';
      await sharePdf(pdf,
          '${name}_${DateTime.now().millisecondsSinceEpoch}.pdf');
    } catch (e) { _snack('PDF failed: $e', isError: true); }
    finally { setState(() => _exporting = false); }
  }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: ts(13)),
      backgroundColor: isError ? kRed : kGreen,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12)));
  }

  @override
  Widget build(BuildContext context) {
    final activeColor = _showProducts ? kPrimary : kGreen;
    return Scaffold(
      backgroundColor: kSurface,
      body: SafeArea(child: Column(children: [
        Container(color: Colors.white,
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            Row(children: [
              GestureDetector(onTap: () => Navigator.of(context).pop(),
                child: Padding(padding: const EdgeInsets.only(right: 10),
                  child: Icon(Icons.arrow_back_ios_new_rounded,
                      size: 18, color: kText))),
              Expanded(child: Text('Inventory',
                  style: ts(24, w: FontWeight.w800, color: kText)
                      .copyWith(letterSpacing: -0.5))),
              GestureDetector(
                onTap: _exporting ? null : _showExportDialog,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: activeColor,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [BoxShadow(
                          color: activeColor.withOpacity(0.25),
                          blurRadius: 8, offset: const Offset(0, 3))]),
                  child: _exporting
                      ? const SizedBox(width: 16, height: 16,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2))
                      : Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.download_rounded,
                              color: Colors.white, size: 15),
                          const SizedBox(width: 5),
                          Text('Export', style: ts(12,
                              w: FontWeight.w600,
                              color: Colors.white))])))]),
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(color: kSurface,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: kDivider)),
              padding: const EdgeInsets.all(3),
              child: Row(children: [
                Expanded(child: GestureDetector(
                  onTap: () => setState(() => _showProducts = true),
                  child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                          color: _showProducts ? kPrimary : Colors.transparent,
                          borderRadius: BorderRadius.circular(10)),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                        Icon(Icons.shopping_bag_outlined, size: 14,
                            color: _showProducts ? Colors.white : kSubtext),
                        const SizedBox(width: 5),
                        Text('Products', style: ts(12, w: FontWeight.w600,
                            color: _showProducts
                                ? Colors.white : kSubtext))])))),
                Expanded(child: GestureDetector(
                  onTap: () => setState(() => _showProducts = false),
                  child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 9),
                      decoration: BoxDecoration(
                          color: !_showProducts ? kGreen : Colors.transparent,
                          borderRadius: BorderRadius.circular(10)),
                      child: Row(mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                        Icon(Icons.science_outlined, size: 14,
                            color: !_showProducts ? Colors.white : kSubtext),
                        const SizedBox(width: 5),
                        Text('Raw Materials', style: ts(12,
                            w: FontWeight.w600,
                            color: !_showProducts
                                ? Colors.white : kSubtext))])))),
              ])),
            const SizedBox(height: 12),
            StatefulBuilder(builder: (ctx, setTab) {
              final currentIndex = _showProducts
                  ? (_prodKey.currentState?.tabCtrl.index ?? 0)
                  : (_matKey.currentState?.tabCtrl.index ?? 0);
              return Row(children: List.generate(4, (i) {
                final selected = currentIndex == i;
                final tab = _tabs[i];
                return Expanded(child: GestureDetector(
                  onTap: () {
                    if (_showProducts) {
                      _prodKey.currentState?.tabCtrl.animateTo(i);
                    } else {
                      _matKey.currentState?.tabCtrl.animateTo(i);
                    }
                    setTab(() {});
                  },
                  child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      decoration: BoxDecoration(border: Border(bottom: BorderSide(
                          color: selected ? activeColor : Colors.transparent,
                          width: 2.5))),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(tab['icon'] as IconData, size: 18,
                            color: selected ? activeColor : kSubtext),
                        const SizedBox(height: 3),
                        Text(tab['label'] as String, style: ts(10,
                            w: selected ? FontWeight.w700 : FontWeight.normal,
                            color: selected ? activeColor : kSubtext))]))));
              }));
            }),
          ])),
       Expanded(child: Stack(children: [
          if (_showProducts)
            InventoryProductView(key: _prodKey)
          else
            InventoryMaterialView(key: _matKey),
        ])),
      ])),
    );
  }
}