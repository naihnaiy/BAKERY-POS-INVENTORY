import 'dart:html' as html;
import 'dart:convert';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:excel/excel.dart' as xl;
import 'package:printing/printing.dart';
import 'inventory_product.dart';
import 'inventory_material.dart';
import '../../main.dart';


// ── Constants (match main.dart palette) ──────────────────────────────────
const Color _kPrimary  = kPrimary;       // Color(0xFF42A5F5) Soft Sky Blue
const Color _kSurface  = kSurface;       // Color(0xFFF1F7FF)
const Color _kText     = kTextDark;      // Color(0xFF334155)
const Color _kSubtext  = kTextMid;       // Color(0xFF64748B)
const Color _kDivider  = Color(0xFFE2E8F0);
const Color _kGreen    = kSuccess;       // Color(0xFF66BB6A)
const Color _kGreenBg  = Color(0xFFE8F5E9);
const Color _kRed      = kError;         // Color(0xFFEF5350)
const Color _kRedBg    = Color(0xFFFFEBEE);
const Color _kBlue     = kPrimaryDark;   // Color(0xFF1E88E5)
const Color _kBlueBg   = Color(0xFFE3F2FD);
const Color kBorder = Color(0xFFE0E0E0); // light grey border
TextStyle _ts(double size, {FontWeight w = FontWeight.normal, Color? color}) =>
    TextStyle(fontSize: size, fontWeight: w, color: color);

// ── Screen ────────────────────────────────────────────────────────────────────
class OwnerInventoryScreen extends StatefulWidget {
  const OwnerInventoryScreen({super.key});
  @override
  State<OwnerInventoryScreen> createState() => _OwnerInventoryScreenState();
}

class _OwnerInventoryScreenState extends State<OwnerInventoryScreen> {
  bool _showProducts = true;
  bool _exporting    = false;

  final _prodKey = GlobalKey<InventoryProductViewState>();
  final _matKey  = GlobalKey<InventoryMaterialViewState>();

  List<Map<String, Object>> get _tabs =>
      _showProducts ? InventoryProductView.tabItems : InventoryMaterialView.tabItems;

  Color get _activeColor =>  _kPrimary;

  // ── Export ──────────────────────────────────────────────────────────────────
  void _showExportDialog() {
  DateTime? batchStart, batchEnd;
  String _fmt(DateTime d) =>
      '${const ['','Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'][d.month]} ${d.day}, ${d.year}';

  Future<({DateTime start, DateTime end})?> _pickRange(BuildContext ctx) async {
    DateTime? s, e;
    final now = DateTime.now();
    await showDialog<void>(
      context: ctx,
      builder: (dCtx) => StatefulBuilder(builder: (dCtx, setD) {
        Future<void> pick(bool isStart) async {
          final picked = await showDatePicker(
            context: dCtx,
            initialDate: isStart ? (s ?? now) : (e ?? now),
            firstDate: DateTime(2020),
            lastDate: now,
            builder: (c, child) => Theme(
              data: Theme.of(c).copyWith(
                  colorScheme: const ColorScheme.light(primary: _kPrimary)),
              child: child!,
            ),
          );
          if (picked != null) setD(() => isStart ? s = picked : e = picked);
        }
        return AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          title: Text('Select Date Range', style: _ts(15, w: FontWeight.w700, color: _kText)),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Expanded(child: GestureDetector(
                onTap: () => pick(true),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _kSurface, borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: s != null ? _kPrimary : _kDivider)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('From', style: _ts(10, color: _kSubtext)),
                    const SizedBox(height: 4),
                    Text(s != null ? _fmt(s!) : 'Any',
                        style: _ts(12, w: FontWeight.w600,
                            color: s != null ? _kText : _kSubtext)),
                  ]),
                ),
              )),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Icon(Icons.arrow_forward_rounded, size: 16, color: Colors.grey),
              ),
              Expanded(child: GestureDetector(
                onTap: () => pick(false),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _kSurface, borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: e != null ? _kPrimary : _kDivider)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('To', style: _ts(10, color: _kSubtext)),
                    const SizedBox(height: 4),
                    Text(e != null ? _fmt(e!) : 'Any',
                        style: _ts(12, w: FontWeight.w600,
                            color: e != null ? _kText : _kSubtext)),
                  ]),
                ),
              )),
            ]),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dCtx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: s != null && e != null ? () => Navigator.pop(dCtx) : null,
              style: ElevatedButton.styleFrom(backgroundColor: _kPrimary),
              child: const Text('Apply', style: TextStyle(color: Colors.white)),
            ),
          ],
        );
      }),
    );
    if (s != null && e != null) return (start: s!, end: e!);
    return null;
  }

  showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(builder: (ctx, setS) {
      Widget _dateChip(String label, DateTime? start, DateTime? end,
          VoidCallback onTap, VoidCallback onClear) {
        final hasFilter = start != null && end != null;
        return GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: hasFilter ? _kBlueBg : _kSurface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: hasFilter ? _kBlue : _kDivider),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.calendar_today_outlined, size: 12,
                  color: hasFilter ? _kBlue : _kSubtext),
              const SizedBox(width: 5),
              Text(
                hasFilter ? '${_fmt(start!)} – ${_fmt(end!)}' : label,
                style: _ts(11, w: FontWeight.w600,
                    color: hasFilter ? _kBlue : _kSubtext),
              ),
              if (hasFilter) ...[
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: onClear,
                  child: const Icon(Icons.close_rounded, size: 13, color: Colors.grey),
                ),
              ],
            ]),
          ),
        );
      }

      return AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(
            _showProducts ? 'Export Products Inventory' : 'Export Raw Materials Inventory',
            style: _ts(16, w: FontWeight.w700, color: _kText),
          ),
          const SizedBox(height: 2),
          Text('Optionally filter by date before exporting',
              style: _ts(12, color: _kSubtext)),
        ]),
        content: SizedBox(
          width: 420,
          child: Column(mainAxisSize: MainAxisSize.min, children: [

        Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: _kDivider),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withAlpha(18), blurRadius: 14, spreadRadius: 1, offset: const Offset(0, 5)),
                    BoxShadow(color: Colors.black.withAlpha(8),blurRadius: 4, offset: const Offset(0, 2)),
                  ]),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Date Filters', style: _ts(12, w: FontWeight.w700, color: _kText)),
                const SizedBox(height: 12),
                Row(children: [
                  const Icon(Icons.layers_outlined, size: 14, color: Colors.grey),
                  const SizedBox(width: 6),
                  Text(
                    _showProducts ? 'Expiry Monitor & Batches' : 'Stock Movement Log',
                    style: _ts(11, w: FontWeight.w600, color: _kSubtext),
                  ),
                ]),
                const SizedBox(height: 8),
                _dateChip(
                  'All dates', batchStart, batchEnd,
                  () async {
                    final r = await _pickRange(ctx);
                    if (r != null) setS(() { batchStart = r.start; batchEnd = r.end; });
                  },
                  () => setS(() { batchStart = null; batchEnd = null; }),
                ),
              ]),
            ),
            const SizedBox(height: 14),
            // ── Export format options ────────────────────────────────────
            _exportOption(
              icon: Icons.picture_as_pdf_rounded, color: _kRed, bg: _kRedBg,
              label: 'Export as PDF', sub: 'Best for printing & sharing',
              onTap: () {
                Navigator.pop(ctx);
                _exportPdf(
                    batchStart: batchStart, batchEnd: batchEnd,
                );
              },
            ),
            const SizedBox(height: 10),
            _exportOption(
              icon: Icons.table_rows_rounded, color: _kGreen, bg: _kGreenBg,
              label: 'Export as CSV', sub: 'Compatible with Excel & Sheets',
              onTap: () {
                Navigator.pop(ctx);
                _exportCsv(
                    batchStart: batchStart, batchEnd: batchEnd,
                );
              },
            ),
            const SizedBox(height: 10),
            _exportOption(
              icon: Icons.grid_on_rounded, color: _kBlue, bg: _kBlueBg,
              label: 'Export as Excel (.xlsx)',
              sub: 'Formatted spreadsheet with colors',
              onTap: () {
                Navigator.pop(ctx);
                _exportExcel(
                    batchStart: batchStart, batchEnd: batchEnd,
                );
              },
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        ],
      );
    }),
  );
}

  Widget _exportOption({
    required IconData icon, required Color color, required Color bg,
    required String label, required String sub, required VoidCallback onTap,
  }) =>
      GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: _kDivider),
              boxShadow: [
                BoxShadow(color: Colors.black.withAlpha(18), blurRadius: 14, spreadRadius: 1, offset: const Offset(0, 5)),
                BoxShadow(color: Colors.black.withAlpha(8), blurRadius: 4, offset: const Offset(0, 2)),
              ]),
          child: Row(children: [
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 14),
            Expanded(child: Column(
                crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: _ts(13, w: FontWeight.w700, color: _kText)),
              Text(sub,   style: _ts(11, color: _kSubtext)),
            ])),
            Icon(Icons.chevron_right_rounded, color: _kSubtext, size: 20),
          ]),
        ),
      );

    Future<void> _exportCsv({
      DateTime? batchStart, DateTime? batchEnd,
      DateTime? logStart, DateTime? logEnd,
    }) async {
      setState(() => _exporting = true);
      try {
        final rows = _showProducts
             ? _prodKey.currentState!.buildCsvRows(
                _prodKey.currentState!.buildProductMapsForExport(),
                _prodKey.currentState!.buildBatchMapsForExport(),
                _prodKey.currentState!.buildLogForExport(),
                batchStart: batchStart, batchEnd: batchEnd,
                logStart: logStart, logEnd: logEnd,
              )
            : _matKey.currentState!.buildCsvRows(logStart: batchStart, logEnd: batchEnd);
        final name = _showProducts ? 'products_inventory' : 'materials_inventory';
        _downloadCsv(_buildCsvString(rows),
            '${name}_${DateTime.now().millisecondsSinceEpoch}.csv');
        _snack('CSV downloaded!');
      } catch (e) { _snack('Export failed: $e', isError: true); }
      finally { setState(() => _exporting = false); }
    }

    Future<void> _exportExcel({
      DateTime? batchStart, DateTime? batchEnd,
      DateTime? logStart, DateTime? logEnd,
    }) async {
      setState(() => _exporting = true);
      try {
        final rows = _showProducts
            ? _prodKey.currentState!.buildCsvRows(
                _prodKey.currentState!.buildProductMapsForExport(),
                _prodKey.currentState!.buildBatchMapsForExport(),
                _prodKey.currentState!.buildLogForExport(),
                batchStart: batchStart, batchEnd: batchEnd,
                logStart: logStart, logEnd: logEnd,
              )
            : _matKey.currentState!.buildCsvRows(logStart: batchStart, logEnd: batchEnd);
        final name = _showProducts ? 'products_inventory' : 'materials_inventory';
        final bytes = _buildExcelBytes(
          title: _showProducts ? 'Products Inventory' : 'Raw Materials Inventory',
          rows: rows,
        );
        _downloadExcelBytes(bytes,
            '${name}_${DateTime.now().millisecondsSinceEpoch}.xlsx');
        _snack('Excel downloaded!');
      } catch (e) { _snack('Export failed: $e', isError: true); }
      finally { setState(() => _exporting = false); }
    }

    Future<void> _exportPdf({
      DateTime? batchStart, DateTime? batchEnd,
      DateTime? logStart, DateTime? logEnd,
    }) async {
      setState(() => _exporting = true);
      try {
        final pdf = _showProducts
          ? _prodKey.currentState!.buildPdf(
              _prodKey.currentState!.buildProductMapsForExport(),
              _prodKey.currentState!.buildBatchMapsForExport(),
              _prodKey.currentState!.buildLogForExport(),
              batchStart: batchStart, batchEnd: batchEnd,
              logStart: logStart, logEnd: logEnd,
            )
          : _matKey.currentState!.buildPdf(logStart: batchStart, logEnd: batchEnd);
        final name = _showProducts ? 'products_inventory' : 'materials_inventory';
        await Printing.sharePdf(
            bytes: await pdf.save(),
            filename: '${name}_${DateTime.now().millisecondsSinceEpoch}.pdf');
      } catch (e) { _snack('PDF failed: $e', isError: true); }
      finally { setState(() => _exporting = false); }
    }

  void _snack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg, style: _ts(13)),
      backgroundColor: isError ? _kRed : _kGreen,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    ));
  }

  // ── Build ────────────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _kSurface,
        appBar: AppBar(
            backgroundColor: _kPrimary,
            automaticallyImplyLeading: false,
            title: const Text(
              'Inventory',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
            actions: [
                _exporting
                    ? const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16, vertical: 18),
                        child: SizedBox(
                          width: 20, height: 20,
                          child: CircularProgressIndicator(
                              color: Colors.white, strokeWidth: 2),
                        ),
                      )
                    : Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: TextButton.icon(
                          onPressed: _showExportDialog,
                          icon: const Icon(
                            Icons.download_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                          label: const Text(
                            'Export',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                            ),
                          ),
                          style: TextButton.styleFrom(
                            backgroundColor: Colors.white.withOpacity(0.2),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(20),
                              side: BorderSide(color: Colors.white.withOpacity(0.4)),
                            ),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                          ),
                        ),
                      ),
              ],

          ),
           body: Column(children: [
              Container(
                color: Colors.white,
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [

                  Container(
                    decoration: BoxDecoration(
                        color: _kSurface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: _kDivider),
                        boxShadow: [
                          BoxShadow(
                              color: Colors.black.withAlpha(15),
                              blurRadius: 10,
                              spreadRadius: 1,
                              offset: const Offset(0, 4)),
                        ]),
                    padding: const EdgeInsets.all(3),
                    child: Row(children: [
                      Expanded(child: GestureDetector(
                        onTap: () => setState(() => _showProducts = true),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          decoration: BoxDecoration(
                              color: _showProducts ? _kPrimary : Colors.transparent,
                              borderRadius: BorderRadius.circular(10)),
                          child: Row(mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                            Icon(Icons.shopping_bag_outlined, size: 14,
                                color: _showProducts ? Colors.white : _kSubtext),
                            const SizedBox(width: 5),
                            Text('Products',
                                style: _ts(12, w: FontWeight.w600,
                                    color: _showProducts ? Colors.white : _kSubtext)),
                          ]),
                        ),
                      )),
                      Expanded(child: GestureDetector(
                        onTap: () => setState(() => _showProducts = false),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          decoration: BoxDecoration(
                              color: !_showProducts ? _kPrimary : Colors.transparent,
                              borderRadius: BorderRadius.circular(10)),
                          child: Row(mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                            Icon(Icons.science_outlined, size: 14,
                                color: !_showProducts ? Colors.white : _kSubtext),
                            const SizedBox(width: 5),
                            Text('Raw Materials',
                                style: _ts(12, w: FontWeight.w600,
                                    color: !_showProducts ? Colors.white : _kSubtext)),
                          ]),
                        ),
                      )),
                    ]),
                  ),
                  const SizedBox(height: 12),

                  Builder(builder: (ctx) {
                    final currentIndex = _showProducts
                        ? (_prodKey.currentState?.tabCtrl.index ?? 0)
                        : (_matKey.currentState?.tabCtrl.index ?? 0);
                    return Row(children: List.generate(_tabs.length, (i) {
                      final selected = currentIndex == i;
                      final tab = _tabs[i];
                      return Expanded(child: GestureDetector(
                        onTap: () {
                          if (_showProducts) {
                            _prodKey.currentState?.tabCtrl.animateTo(i);
                          } else {
                            _matKey.currentState?.tabCtrl.animateTo(i);
                          }
                          setState(() {}); // ← rebuilds entire screen including _tabs
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                              border: Border(bottom: BorderSide(
                                  color: selected ? _activeColor : Colors.transparent,
                                  width: 2.5))),
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Icon(tab['icon'] as IconData, size: 18,
                                color: selected ? _activeColor : _kSubtext),
                            const SizedBox(height: 3),
                            Text(tab['label'] as String,
                                style: _ts(10,
                                    w: selected ? FontWeight.w700 : FontWeight.normal,
                                    color: selected ? _activeColor : _kSubtext)),
                          ]),
                        ),
                      ));
                    }));
                  }),
                ]),
              ),

              // ── Content area ─────────────────────────────────────────────────
              Expanded(child: IndexedStack(
                index: _showProducts ? 0 : 1,
                children: [
                  InventoryProductView(key: _prodKey),
                  InventoryMaterialView(key: _matKey),
                ],
              )),
            ]),
                );
              }
            }
// ── Export helpers (self-contained so no dependency on inventory.dart) ────────
String _csvSafe(String s) => s
    .replaceAll('\u2014', '-').replaceAll('\u2013', '-')
    .replaceAll('\u00B7', '.').replaceAll('\u20B1', 'PHP')
    .replaceAll('\u2019', "'").replaceAll('\u2018', "'")
    .replaceAll('\u201C', '"').replaceAll('\u201D', '"');

String _buildCsvString(List<List<dynamic>> rows) {
  final safe = rows.map((row) =>
    row.map((cell) => cell is String ? _csvSafe(cell) : cell).toList()
  ).toList();
  return safe.map((row) => row.map((cell) {
    final s = '$cell';
    if (s.contains(',') || s.contains('"') || s.contains('\n')) {
      return '"${s.replaceAll('"', '""')}"';
    }
    return s;
  }).join(',')).join('\r\n');
}

void _downloadCsv(String csvString, String filename) {
  final bytes = Uint8List.fromList([
    0xEF, 0xBB, 0xBF, ...utf8.encode(csvString),
  ]);
  final blob = html.Blob([bytes], 'text/csv');
  final url  = html.Url.createObjectUrlFromBlob(blob);
  html.AnchorElement(href: url)
    ..setAttribute('download', filename)
    ..click();
  html.Url.revokeObjectUrl(url);
}

void _downloadExcelBytes(Uint8List bytes, String filename) {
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

Uint8List _buildExcelBytes({
  required String title,
  required List<List<dynamic>> rows,
}) {
  final excel  = xl.Excel.createExcel();
  final sheet  = excel['Inventory'];
  excel.delete('Sheet1');

  final titleStyle = xl.CellStyle(
    bold: true, fontSize: 14,
    fontColorHex: xl.ExcelColor.fromHexString('#FFFFFF'),
    backgroundColorHex: xl.ExcelColor.fromHexString('#1A3A4A'),
  );
  final sectionStyle = xl.CellStyle(
    bold: true, fontSize: 11,
    fontColorHex: xl.ExcelColor.fromHexString('#FFFFFF'),
    backgroundColorHex: xl.ExcelColor.fromHexString('#355872'),
  );
  final headerStyle = xl.CellStyle(
    bold: true, fontSize: 10,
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

  int rowIndex    = 0;
  bool nextIsHeader = false;
  int dataRowCount  = 0;
  int maxCols       = 0;

  sheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIndex))
    ..value = xl.TextCellValue(title)
    ..cellStyle = titleStyle;
  sheet.setRowHeight(rowIndex, 28);
  rowIndex += 2;

  for (final row in rows) {
    if (row.isEmpty) {
      rowIndex++; nextIsHeader = false; dataRowCount = 0; continue;
    }
    if (row.length == 1) {
      final label = row.first.toString();
      sheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIndex))
        ..value = xl.TextCellValue(label)
        ..cellStyle = sectionStyle;
      final mergeEnd = maxCols > 0 ? maxCols - 1 : 8;
      if (mergeEnd > 0) {
        sheet.merge(
          xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: rowIndex),
          xl.CellIndex.indexByColumnRow(columnIndex: mergeEnd, rowIndex: rowIndex),
        );
      }
      sheet.setRowHeight(rowIndex, 22);
      rowIndex++; nextIsHeader = true; dataRowCount = 0; continue;
    }
    if (nextIsHeader) {
      maxCols = row.length;
      for (int c = 0; c < row.length; c++) {
        sheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: rowIndex))
          ..value = xl.TextCellValue(row[c].toString())
          ..cellStyle = headerStyle;
      }
      sheet.setRowHeight(rowIndex, 22);
      rowIndex++; nextIsHeader = false; dataRowCount = 0; continue;
    }
    final style = dataRowCount % 2 == 0 ? evenRowStyle : oddRowStyle;
    for (int c = 0; c < row.length; c++) {
      final cell = sheet.cell(
          xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: rowIndex));
      final val = row[c];
      if (val is int)         cell.value = xl.IntCellValue(val);
      else if (val is double) cell.value = xl.DoubleCellValue(val);
      else                    cell.value = xl.TextCellValue(val.toString());
      cell.cellStyle = style;
    }
    sheet.setRowHeight(rowIndex, 18);
    rowIndex++; dataRowCount++;
  }

  for (int c = 0; c < 9; c++) {
    sheet.setColumnWidth(c,
        [12.0, 22.0, 16.0, 10.0, 8.0, 14.0, 14.0, 14.0, 14.0][c]);
  }

  return Uint8List.fromList(excel.encode()!);
}