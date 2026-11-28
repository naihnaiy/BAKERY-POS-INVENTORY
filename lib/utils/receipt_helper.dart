import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../models.dart';
import '../main.dart';

const String kStoreName    = 'RenJoy Bakery';
const String kStoreAddress = '123 Bakery Street, Taguig City, Metro Manila';
const String kStoreTel     = 'Tel: (02) 8123-4567';
const String kStoreTagline = 'Freshly Baked with Love Every Day';
const String kStoreTin     = 'TIN: 123-456-789-000 VAT Registered';
const String kThankYou     = 'Thank you for your purchase!\nPlease come again. 🍞';

// ─── PDF / Print ─────────────────────────────────────────────────────────────

Future<void> printOrPreviewReceipt(BuildContext context, BakeryTransaction tx) async {
  final doc  = pw.Document();
  final fmt  = NumberFormat.currency(symbol: '\u20b1', decimalDigits: 2);
  final dFmt = DateFormat('MMM d, yyyy  h:mm a');

  doc.addPage(
    pw.Page(
      pageFormat: const PdfPageFormat(80 * PdfPageFormat.mm, double.infinity, marginAll: 6 * PdfPageFormat.mm),
      build: (pw.Context ctx) {
        return pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.center,
          children: [
            // ── Header ──────────────────────────────────────────────
            pw.Text(kStoreName,
                style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 2),
            pw.Text(kStoreAddress,
                style: const pw.TextStyle(fontSize: 8), textAlign: pw.TextAlign.center),
            pw.Text(kStoreTel, style: const pw.TextStyle(fontSize: 8)),
            pw.Text(kStoreTagline,
                style: const pw.TextStyle(fontSize: 8), textAlign: pw.TextAlign.center),
            pw.SizedBox(height: 2),
            pw.Text(kStoreTin, style: const pw.TextStyle(fontSize: 7)),
            pw.SizedBox(height: 6),
            _pDivider(),
            // ── Tx info ─────────────────────────────────────────────
            _pRow('Cashier:', tx.cashierName),
            _pRow('Date:', dFmt.format(tx.transactedAt)),
            _pRow('Ref #:', tx.id.substring(0, 8).toUpperCase()),
            _pRow('Payment:', tx.paymentMethod),
            if (tx.cardLast4 != null) _pRow('Card:', '****  ****  ****  ${tx.cardLast4}'),
            _pDivider(),
            // ── Items header ─────────────────────────────────────────
            pw.Row(children: [
              pw.Expanded(flex: 4, child: _ph('ITEM')),
              pw.Expanded(child: _ph('QTY', align: pw.TextAlign.center)),
              pw.Expanded(child: _ph('PRICE', align: pw.TextAlign.right)),
              pw.Expanded(child: _ph('AMT', align: pw.TextAlign.right)),
            ]),
            _pDivider(),
            // ── Items ────────────────────────────────────────────────
            ...tx.items.map((item) => pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 2),
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text(item.productName, style: const pw.TextStyle(fontSize: 8)),
                pw.Row(children: [
                  pw.Expanded(flex: 4, child: pw.SizedBox()),
                  pw.Expanded(child: pw.Text('x${item.quantity}',
                      style: const pw.TextStyle(fontSize: 8), textAlign: pw.TextAlign.center)),
                  pw.Expanded(child: pw.Text(_amt(item.unitPrice, fmt),
                      style: const pw.TextStyle(fontSize: 8), textAlign: pw.TextAlign.right)),
                  pw.Expanded(child: pw.Text(_amt(item.subtotal, fmt),
                      style: const pw.TextStyle(fontSize: 8), textAlign: pw.TextAlign.right)),
                ]),
              ]),
            )),
            _pDivider(),
            // ── Totals ───────────────────────────────────────────────
            _pRow('Subtotal:', fmt.format(tx.subtotalAmount)),
            if (tx.discountAmount > 0) ...[ 
              _pRow('Discount (${tx.discountCode ?? ''}):', '- ${fmt.format(tx.discountAmount)}'),
              _pRow('After Discount:', fmt.format(tx.totalAmount)),
            ],
            _pRow('VAT Base (excl.):', fmt.format(tx.totalAmount - tx.vatAmount)),
            _pRow('VAT 12%:', fmt.format(tx.vatAmount)),
            pw.SizedBox(height: 3),
            _pDivider(),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('TOTAL DUE:', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
                pw.Text(fmt.format(tx.totalAmount),
                    style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
              ],
            ),
            _pDivider(),
            if (tx.paymentMethod == 'Cash') ...[ 
              _pRow('Cash Received:', fmt.format(tx.amountPaid)),
              _pRow('Change:', fmt.format(tx.changeAmount)),
            ] else if (tx.paymentMethod == 'Card') ...[
              _pRow('Card Payment:', fmt.format(tx.totalAmount)),
              if (tx.cardLast4 != null) _pRow('Card No.:', '****  ****  ****  ${tx.cardLast4}'),
            ] else ...[
              _pRow('${tx.paymentMethod} Payment:', fmt.format(tx.totalAmount)),
            ],
            _pDivider(),
            pw.SizedBox(height: 8),
            pw.Text(kThankYou,
                style: const pw.TextStyle(fontSize: 8), textAlign: pw.TextAlign.center),
            pw.SizedBox(height: 4),
            pw.Text('--- End of Receipt ---',
                style: const pw.TextStyle(fontSize: 7), textAlign: pw.TextAlign.center),
            pw.SizedBox(height: 12),
          ],
        );
      },
    ),
  );

  await Printing.layoutPdf(onLayout: (_) async => doc.save());
}

String _amt(double v, NumberFormat fmt) => fmt.format(v).replaceAll('\u20b1', '');

pw.Widget _pDivider() => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Text('─' * 40, style: const pw.TextStyle(fontSize: 6)),
    );

pw.Widget _pRow(String label, String value) => pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text(label, style: const pw.TextStyle(fontSize: 8)),
        pw.Text(value, style: const pw.TextStyle(fontSize: 8)),
      ]),
    );

pw.Widget _ph(String t, {pw.TextAlign align = pw.TextAlign.left}) =>
    pw.Text(t, style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold), textAlign: align);

// ─── In-App Receipt Dialog ────────────────────────────────────────────────────

void showReceiptDialog(BuildContext context, BakeryTransaction tx) {
  showDialog(
    context: context,
    barrierDismissible: false,
    builder: (_) => ReceiptDialog(tx: tx),
  );
}

class ReceiptDialog extends StatelessWidget {
  final BakeryTransaction tx;
  const ReceiptDialog({super.key, required this.tx});

  @override
  Widget build(BuildContext context) {
    final fmt  = NumberFormat.currency(symbol: '₱', decimalDigits: 2);
    final dFmt = DateFormat('MMM d, yyyy  h:mm a');

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 380, maxHeight: 680),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Column(
          children: [
            // ── Blue header bar ────────────────────────────────────
            Container(
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
              decoration: const BoxDecoration(
                color: kPrimary,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.receipt_long, color: Colors.white, size: 28),
                  const SizedBox(width: 10),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('RECEIPT', style: TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                      Text('Ref: ${tx.id.substring(0, 8).toUpperCase()}',
                          style: const TextStyle(color: Colors.white70, fontSize: 11)),
                    ],
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white24,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(tx.paymentMethod,
                        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),
            // ── Scrollable body ────────────────────────────────────
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    // Store info
                    const Text(kStoreName, style: TextStyle(
                        fontSize: 16, fontWeight: FontWeight.bold, color: kPrimary)),
                    const SizedBox(height: 2),
                    const Text(kStoreAddress, style: TextStyle(fontSize: 11, color: kTextMid),
                        textAlign: TextAlign.center),
                    const Text(kStoreTel, style: TextStyle(fontSize: 10, color: kTextMid)),
                    const SizedBox(height: 4),
                    const Text(kStoreTin, style: TextStyle(fontSize: 9, color: Colors.grey)),
                    const SizedBox(height: 10),
                    _RcpDivider(),
                    // Transaction info
                    _RcpRow('Cashier:', tx.cashierName),
                    _RcpRow('Date:', dFmt.format(tx.transactedAt)),
                    if (tx.cardLast4 != null)
                      _RcpRow('Card No.:', '****  ****  ****  ${tx.cardLast4}'),
                    _RcpDivider(),
                    // Items header
                    const Row(children: [
                      Expanded(flex: 4, child: Text('ITEM', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: kPrimary))),
                      Expanded(child: Text('QTY', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: kPrimary), textAlign: TextAlign.center)),
                      Expanded(child: Text('TOTAL', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: kPrimary), textAlign: TextAlign.right)),
                    ]),
                    _RcpDivider(),
                    // Items
                    ...tx.items.map((item) => Padding(
                      padding: const EdgeInsets.symmetric(vertical: 3),
                      child: Row(children: [
                        Expanded(flex: 4, child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(item.productName, style: const TextStyle(fontSize: 12)),
                            Text('@ ${fmt.format(item.unitPrice)}', style: const TextStyle(fontSize: 10, color: Colors.grey)),
                          ],
                        )),
                        Expanded(child: Text('x${item.quantity}', style: const TextStyle(fontSize: 12), textAlign: TextAlign.center)),
                        Expanded(child: Text(fmt.format(item.subtotal), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500), textAlign: TextAlign.right)),
                      ]),
                    )),
                    _RcpDivider(),
                    // Totals
                    _RcpRow('Subtotal:', fmt.format(tx.subtotalAmount)),
                    if (tx.discountAmount > 0) ...[
                      _RcpRow(
                        'Discount${tx.discountCode != null ? " (${tx.discountCode})" : ""}:',
                        '- ${fmt.format(tx.discountAmount)}',
                        valueColor: Colors.green,
                      ),
                    ],
                    _RcpRow('VAT Base (excl.):', fmt.format(tx.totalAmount - tx.vatAmount)),
                    _RcpRow('VAT 12%:', fmt.format(tx.vatAmount)),
                    _RcpDivider(),
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('TOTAL DUE:', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17, color: kPrimary)),
                          Text(fmt.format(tx.totalAmount), style: const TextStyle(
                              fontWeight: FontWeight.bold, fontSize: 17, color: kPrimary)),
                        ],
                      ),
                    ),
                    _RcpDivider(),
                    if (tx.paymentMethod == 'Cash') ...[
                      _RcpRow('Cash Received:', fmt.format(tx.amountPaid)),
                      _RcpRow('Change:', fmt.format(tx.changeAmount), valueColor: kSuccess),
                    ] else if (tx.paymentMethod == 'Card') ...[
                      _RcpRow('Card Payment:', fmt.format(tx.totalAmount)),
                    ] else ...[
                      _RcpRow('${tx.paymentMethod}:', fmt.format(tx.totalAmount)),
                    ],
                    _RcpDivider(),
                    const SizedBox(height: 8),
                    const Text(kThankYou, style: TextStyle(
                        fontSize: 12, color: kTextMid, fontStyle: FontStyle.italic),
                        textAlign: TextAlign.center),
                    const SizedBox(height: 4),
                    const Text('--- End of Receipt ---',
                        style: TextStyle(fontSize: 10, color: Colors.grey)),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ),
            // ── Buttons ────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Navigator.pop(context);
                      printOrPreviewReceipt(context, tx);
                    },
                    icon: const Icon(Icons.print, color: kPrimary),
                    label: const Text('Print', style: TextStyle(color: kPrimary)),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: kPrimary),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () => Navigator.pop(context),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: kPrimary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: const Text('Done', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ]),
            ),
          ],
        ),
      ),
    );
  }
}

class _RcpDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) => const Padding(
        padding: EdgeInsets.symmetric(vertical: 6),
        child: Divider(height: 1, thickness: 1, color: Color(0xFFD6E3ED)),
      );
}

class _RcpRow extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  const _RcpRow(this.label, this.value, {this.valueColor});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: const TextStyle(fontSize: 12, color: kTextMid)),
            Text(value, style: TextStyle(
                fontSize: 12, fontWeight: FontWeight.w500,
                color: valueColor ?? kTextDark)),
          ],
        ),
      );
}
