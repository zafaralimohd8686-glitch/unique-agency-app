import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

const _navy = PdfColor(0.06, 0.18, 0.35);
const _gold = PdfColor(0.93, 0.68, 0.22);
const _pale = PdfColor(0.94, 0.96, 0.99);
const _line = PdfColor(0.78, 0.82, 0.88);

String _text(dynamic v) => v?.toString().trim() ?? '';
double _number(dynamic v) {
  final n = v is num ? v.toDouble() : double.tryParse(_text(v));
  return n != null && n.isFinite ? n : 0;
}
String _money(dynamic v) => 'Rs. ${_number(v).toStringAsFixed(2)}';
String _date(dynamic v) {
  DateTime? date;
  if (v is DateTime) {
    date = v;
  } else if (v is String) {
    date = DateTime.tryParse(v);
  } else if (v != null) {
    try { date = v.toDate() as DateTime; } catch (_) {}
  }
  if (date == null) return 'Not recorded';
  final local = date.toLocal();
  return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}  ${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
}

Future<Uint8List> makeAgencyInvoicePdf({
  required Map<String, dynamic> order,
  required String orderId,
}) async {
  final pdf = pw.Document();
  final invoice = _text(order['invoiceNumber']);
  final shop = _text(order['shopName']);
  final owner = _text(order['retailerName']);
  final raw = order['items'];
  final items = raw is List ? raw.whereType<Map>().toList() : <Map>[];
  final total = _number(order['totalAmount']);
  final paid = _number(order['amountPaid']);
  final balance = order['balanceDue'] == null ? total - paid : _number(order['balanceDue']);
  final revised = order['invoiceRevision'] != null && _number(order['invoiceRevision']) > 0;
  pw.Widget bold(String value, {double size = 11, PdfColor color = _navy}) =>
    pw.Text(value, style: pw.TextStyle(fontSize: size, fontWeight: pw.FontWeight.bold, color: color));
  pw.Widget label(String name, String value) => pw.Padding(
    padding: const pw.EdgeInsets.only(bottom: 4),
    child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
      pw.SizedBox(width: 67, child: pw.Text(name, style: const pw.TextStyle(fontSize: 9, color: _navy))),
      pw.Expanded(child: pw.Text(value.isEmpty ? 'Not recorded' : value,
        style: const pw.TextStyle(fontSize: 10))),
    ]),
  );
  pw.Widget totalRow(String title, double amount, {bool emphasis = false}) =>
    pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      color: emphasis ? _navy : _pale,
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        bold(title, color: emphasis ? PdfColors.white : _navy),
        bold(_money(amount), size: emphasis ? 13 : 11,
          color: emphasis ? PdfColors.white : _navy),
      ]),
    );
  final rows = List.generate(items.length, (index) {
    final item = items[index];
    final qty = _number(item['quantity']);
    final rate = _number(item['unitPrice']);
    return [
      '${index + 1}', _text(item['productName']), _text(item['brandName']),
      qty == qty.roundToDouble() ? qty.toStringAsFixed(0) : qty.toString(),
      _money(rate), _money(item['lineTotal'] ?? qty * rate),
    ];
  });
  pdf.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(28),
    maxPages: 100,
    header: (context) => pw.Column(children: [
      pw.Container(
        padding: const pw.EdgeInsets.all(14),
        color: _navy,
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              bold('UNIQUE AGENCY', size: 23, color: PdfColors.white),
              pw.SizedBox(height: 5),
              pw.Text('Arsapally, Nizamabad, Telangana', style: const pw.TextStyle(color: PdfColors.white, fontSize: 10)),
              pw.Text('Mobile: +91 8686999094  |  GSTIN: 36DBMPM5366K1ZZ', style: const pw.TextStyle(color: PdfColors.white, fontSize: 9)),
            ],
          )),
          pw.SizedBox(width: 12),
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            bold(revised ? 'REVISED LEDGER COPY' : 'SALES INVOICE', size: 13, color: _gold),
            pw.SizedBox(height: 6),
            pw.Text(invoice.isEmpty ? 'No invoice number' : '#$invoice',
              style: const pw.TextStyle(color: PdfColors.white, fontSize: 11)),
          ]),
        ]),
      ),
      pw.Container(height: 3, color: _gold),
      pw.SizedBox(height: 12),
    ]),
    footer: (context) => pw.Column(children: [
      pw.Divider(color: _line),
      pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('Thank you for your business!', style: const pw.TextStyle(fontSize: 9, color: _navy)),
        pw.Text('Page ${context.pageNumber} of ${context.pagesCount}', style: const pw.TextStyle(fontSize: 9)),
      ]),
    ]),
    build: (context) => [
      pw.Container(
        padding: const pw.EdgeInsets.all(12),
        decoration: pw.BoxDecoration(color: _pale, border: pw.Border.all(color: _line)),
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            bold('BILL TO'), pw.SizedBox(height: 5),
            if (shop.isNotEmpty) bold(shop, size: 14),
            if (owner.isNotEmpty) pw.Text(owner),
            pw.Text(_text(order['retailerAddress'])),
            pw.Text('Mobile: ${_text(order['retailerMobile'])}', style: const pw.TextStyle(fontSize: 10)),
          ])),
          pw.SizedBox(width: 16),
          pw.Expanded(child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            bold('INVOICE DETAILS'), pw.SizedBox(height: 5),
            label('Invoice No.', invoice),
            label('Order No.', _text(order['orderNumber']).isEmpty ? orderId : _text(order['orderNumber'])),
            label('Bill date', _date(order['finalBillAt'] ?? order['billedAt'])),
            label('Payment', _text(order['paymentStatus'])),
          ])),
        ]),
      ),
      pw.SizedBox(height: 14),
      pw.TableHelper.fromTextArray(
        headers: ['#', 'Product', 'Brand', 'Qty', 'Rate', 'Amount'],
        data: rows,
        headerStyle: const pw.TextStyle(color: PdfColors.white, fontSize: 10, fontWeight: pw.FontWeight.bold),
        headerDecoration: const pw.BoxDecoration(color: _navy),
        cellStyle: const pw.TextStyle(fontSize: 9),
        cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 7),
        border: pw.TableBorder.all(color: _line, width: 0.5),
        oddRowDecoration: const pw.BoxDecoration(color: _pale),
        cellAlignments: {0: pw.Alignment.center, 3: pw.Alignment.centerRight,
          4: pw.Alignment.centerRight, 5: pw.Alignment.centerRight},
        columnWidths: {0: const pw.FixedColumnWidth(24), 1: const pw.FlexColumnWidth(3),
          2: const pw.FlexColumnWidth(2), 3: const pw.FixedColumnWidth(36),
          4: const pw.FixedColumnWidth(78), 5: const pw.FixedColumnWidth(92)},
      ),
      pw.SizedBox(height: 14),
      pw.Align(alignment: pw.Alignment.centerRight, child: pw.Container(
        width: 245,
        decoration: pw.BoxDecoration(border: pw.Border.all(color: _line)),
        child: pw.Column(children: [
          totalRow('Total amount', total),
          totalRow('Amount paid', paid),
          totalRow('BALANCE DUE', balance, emphasis: true),
        ]),
      )),
      if (revised) pw.Padding(
        padding: const pw.EdgeInsets.only(top: 8),
        child: pw.Text('Revised ledger copy. Retain the original invoice and applicable credit/debit notes.',
          style: const pw.TextStyle(fontSize: 9))),
      pw.SizedBox(height: 18),
      pw.Container(
        decoration: pw.BoxDecoration(border: pw.Border.all(color: _line)),
        child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Container(color: _navy, width: double.infinity,
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            child: bold('RETAILER / DELIVERY ACKNOWLEDGEMENT', color: PdfColors.white)),
          pw.Padding(padding: const pw.EdgeInsets.all(12), child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('Goods received:  (  ) In full     (  ) Shortage / damage noted', style: const pw.TextStyle(fontSize: 10)),
              pw.SizedBox(height: 12),
              pw.Text('Remarks: __________________________________________________________'),
              pw.SizedBox(height: 8),
              pw.Text('________________________________________________________________'),
              pw.SizedBox(height: 15),
              pw.Row(children: [
                pw.Expanded(child: pw.Text('Received by: _____________________')),
                pw.SizedBox(width: 12),
                pw.Expanded(child: pw.Text('Date / time: _____________________')),
              ]),
              pw.SizedBox(height: 34),
              pw.Row(children: [
                pw.Expanded(child: pw.Column(children: [
                  pw.Container(height: 1, color: _line),
                  pw.SizedBox(height: 5), bold('Retailer signature / stamp'),
                ])),
                pw.SizedBox(width: 24),
                pw.Expanded(child: pw.Column(children: [
                  pw.Container(height: 1, color: _line),
                  pw.SizedBox(height: 5), bold('Authorized signatory / Unique Agency'),
                ])),
              ]),
            ],
          )),
        ]),
      ),
    ],
  ));
  return pdf.save();
}
