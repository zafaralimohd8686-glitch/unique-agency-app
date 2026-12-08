
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cross_file/cross_file.dart';

import 'package:thermal_printer_plus/thermal_printer.dart';
import 'package:thermal_printer_plus/esc_pos_utils_platform/esc_pos_utils_platform.dart';

class InvoiceScreen extends StatefulWidget {
  final String orderId;
  final Map<String, dynamic> orderData;

  const InvoiceScreen({
    super.key,
    required this.orderId,
    required this.orderData,
  });

  @override
  State<InvoiceScreen> createState() => _InvoiceScreenState();
}

class _InvoiceScreenState extends State<InvoiceScreen> {
  bool _loading = false;
  List<PrinterDevice> _printers = [];
  PrinterDevice? _selectedPrinter;
  PrinterType _printerType = PrinterType.bluetooth;

  static const String agencyName = 'UNIQUE AGENCY';
  static const String agencyAddress = 'Arsapally, Nizamabad, Telangana';
  static const String agencyPhone = '+91 8686999094';
  static const String gstNumber = '36DBMPM5366K1ZZ';

  double _number(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _money(dynamic value) => _number(value).toStringAsFixed(2);

  String get _invoiceNumber {
    return widget.orderData['invoiceNumber']?.toString() ??
        widget.orderData['orderNumber']?.toString() ??
        widget.orderId;
  }

  String get _retailerName =>
      widget.orderData['retailerName']?.toString() ?? 'Retailer';

  String get _retailerMobile =>
      widget.orderData['retailerMobile']?.toString() ?? '';

  String get _retailerAddress =>
      widget.orderData['retailerAddress']?.toString() ?? '';

  List<Map<String, dynamic>> get _items {
    final raw = widget.orderData['items'];
    if (raw is! List) return [];
    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  DateTime get _invoiceDate {
    final value = widget.orderData['createdAt'];
    if (value is DateTime) return value;
    if (value != null && value is! String) {
      try {
        return value.toDate() as DateTime;
      } catch (_) {}
    }
    return DateTime.now();
  }

  String get _dateText {
    final d = _invoiceDate;
    return '${d.day.toString().padLeft(2, '0')}/'
        '${d.month.toString().padLeft(2, '0')}/'
        '${d.year}';
  }

  Future<Uint8List> _makePdf() async {
    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(28),
        build: (context) {
          final rows = _items.map((item) {
            final quantity = _number(item['quantity']);
            final rate = _number(item['unitPrice']);
            final total = _number(item['lineTotal']);
            return [
              item['productName']?.toString() ?? '',
              item['brandName']?.toString() ?? '',
              quantity.toStringAsFixed(0),
              'Rs ${_money(rate)}',
              'Rs ${_money(total)}',
            ];
          }).toList();

          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Center(
                child: pw.Text(
                  agencyName,
                  style: pw.TextStyle(
                    fontSize: 22,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              pw.SizedBox(height: 5),
              pw.Center(child: pw.Text(agencyAddress)),
              pw.Center(child: pw.Text('Mobile: $agencyPhone')),
              pw.Center(
                child: pw.Text(
                  'GSTIN: $gstNumber',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
              ),
              pw.SizedBox(height: 16),
              pw.Divider(),
              pw.Center(
                child: pw.Text(
                  'TAX INVOICE',
                  style: pw.TextStyle(
                    fontSize: 16,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              pw.SizedBox(height: 12),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Expanded(
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('Bill To:',
                            style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                        pw.Text(_retailerName),
                        if (widget.orderData['shopName'] != null)
                          pw.Text(widget.orderData['shopName'].toString()),
                        if (_retailerAddress.isNotEmpty)
                          pw.Text(_retailerAddress),
                        if (_retailerMobile.isNotEmpty)
                          pw.Text('Mobile: $_retailerMobile'),
                      ],
                    ),
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text('Invoice No: $_invoiceNumber'),
                      pw.Text('Date: $_dateText'),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 18),
              pw.TableHelper.fromTextArray(
                headers: ['Product', 'Brand', 'Qty', 'Rate', 'Amount'],
                data: rows,
                headerStyle: pw.TextStyle(
                  fontWeight: pw.FontWeight.bold,
                  fontSize: 9,
                ),
                cellStyle: const pw.TextStyle(fontSize: 9),
                headerDecoration:
                    const pw.BoxDecoration(color: PdfColors.grey300),
                border: pw.TableBorder.all(
                  color: PdfColors.grey600,
                  width: 0.5,
                ),
                cellAlignment: pw.Alignment.centerLeft,
              ),
              pw.SizedBox(height: 16),
              pw.Align(
                alignment: pw.Alignment.centerRight,
                child: pw.Container(
                  width: 210,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.stretch,
                    children: [
                      _pdfAmountRow(
                        'Total Amount',
                        _money(widget.orderData['totalAmount']),
                      ),
                      _pdfAmountRow(
                        'Paid Amount',
                        _money(widget.orderData['amountPaid']),
                      ),
                      pw.Divider(),
                      _pdfAmountRow(
                        'Balance Due',
                        _money(widget.orderData['balanceDue']),
                        bold: true,
                      ),
                    ],
                  ),
                ),
              ),
              pw.Spacer(),
              pw.Divider(),
              pw.Center(
                child: pw.Text('Thank you for your business!'),
              ),
              pw.SizedBox(height: 5),
              pw.Center(
                child: pw.Text(
                  'For $agencyName',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                ),
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  pw.Widget _pdfAmountRow(
    String label,
    String amount, {
    bool bold = false,
  }) {
    final style = pw.TextStyle(
      fontSize: 10,
      fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
    );

    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 3),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: style),
          pw.Text('Rs $amount', style: style),
        ],
      ),
    );
  }

  Future<void> _previewAndPrintPdf() async {
    try {
      setState(() => _loading = true);
      final bytes = await _makePdf();
      await Printing.layoutPdf(
        onLayout: (_) async => bytes,
        name: 'Invoice_$_invoiceNumber.pdf',
      );
    } catch (e) {
      _showMessage('PDF Print Error: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sharePdf() async {
    try {
      setState(() => _loading = true);
      final bytes = await _makePdf();

      await Share.shareXFiles(
        [
          XFile.fromData(
            bytes,
            mimeType: 'application/pdf',
            name: 'Invoice_$_invoiceNumber.pdf',
          ),
        ],
        text: 'Unique Agency Invoice $_invoiceNumber',
      );
    } catch (e) {
      _showMessage('Share Error: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _scanPrinters() async {
    try {
      setState(() {
        _loading = true;
        _printers = [];
        _selectedPrinter = null;
      });

      final type = _printerType;
      final isBle = false;

      PrinterManager.instance
          .discovery(type: type, isBle: isBle)
          .listen(
        (device) {
          if (!mounted) return;
          setState(() {
            if (!_printers.any((p) => p.address == device.address)) {
              _printers.add(device);
            }
          });
        },
        onError: (error) {
          if (mounted) _showMessage('Printer search error: $error');
        },
        onDone: () {
          if (mounted) setState(() => _loading = false);
        },
      );
    } catch (e) {
      _showMessage('Printer search error: $e');
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _printThermal() async {
    if (_selectedPrinter == null) {
      _showMessage('Please scan and select a printer first.');
      return;
    }

    try {
      setState(() => _loading = true);

      final profile = await CapabilityProfile.load();
      final generator = Generator(PaperSize.mm58, profile);
      List<int> bytes = [];

      bytes += generator.text(
        agencyName,
        styles: const PosStyles(
          align: PosAlign.center,
          bold: true,
          height: PosTextSize.size2,
          width: PosTextSize.size2,
        ),
      );
      bytes += generator.text(
        agencyAddress,
        styles: const PosStyles(align: PosAlign.center),
      );
      bytes += generator.text(
        'Mobile: $agencyPhone',
        styles: const PosStyles(align: PosAlign.center),
      );
      bytes += generator.text(
        'GSTIN: $gstNumber',
        styles: const PosStyles(align: PosAlign.center, bold: true),
      );
      bytes += generator.hr();
      bytes += generator.text(
        'TAX INVOICE',
        styles: const PosStyles(align: PosAlign.center, bold: true),
      );
      bytes += generator.text('Invoice: $_invoiceNumber');
      bytes += generator.text('Date: $_dateText');
      bytes += generator.hr();
      bytes += generator.text('Customer: $_retailerName');
      if (_retailerMobile.isNotEmpty) {
        bytes += generator.text('Mobile: $_retailerMobile');
      }
      if (_retailerAddress.isNotEmpty) {
        bytes += generator.text(_retailerAddress);
      }
      bytes += generator.hr();

      for (final item in _items) {
        final name = item['productName']?.toString() ?? 'Product';
        final qty = _number(item['quantity']).toStringAsFixed(0);
        final rate = _money(item['unitPrice']);
        final total = _money(item['lineTotal']);

        bytes += generator.text(name, styles: const PosStyles(bold: true));
        bytes += generator.text('$qty x Rs $rate = Rs $total');
      }

      bytes += generator.hr();
      bytes += generator.text(
        'Total: Rs ${_money(widget.orderData['totalAmount'])}',
        styles: const PosStyles(bold: true),
      );
      bytes += generator.text(
        'Paid: Rs ${_money(widget.orderData['amountPaid'])}',
      );
      bytes += generator.text(
        'Balance: Rs ${_money(widget.orderData['balanceDue'])}',
        styles: const PosStyles(bold: true),
      );
      bytes += generator.hr();
      bytes += generator.text(
        'Thank you!',
        styles: const PosStyles(align: PosAlign.center),
      );
      bytes += generator.feed(3);
      bytes += generator.cut();

      if (_printerType == PrinterType.bluetooth) {
        await PrinterManager.instance.connect(
          type: PrinterType.bluetooth,
          model: BluetoothPrinterInput(
            name: _selectedPrinter!.name,
            address: _selectedPrinter!.address!,
            isBle: false,
            autoConnect: false,
          ),
        );
      } else if (_printerType == PrinterType.usb) {
        await PrinterManager.instance.connect(
          type: PrinterType.usb,
          model: UsbPrinterInput(
            name: _selectedPrinter!.name,
            productId: _selectedPrinter!.productId,
            vendorId: _selectedPrinter!.vendorId,
          ),
        );
      }

      await Future.delayed(const Duration(seconds: 2));
      await PrinterManager.instance.send(
        type: _printerType,
        bytes: bytes,
      );

      _showMessage('Print command sent. Check your printer.');
    } catch (e) {
      _showMessage('Thermal print error: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = _number(widget.orderData['totalAmount']);
    final paid = _number(widget.orderData['amountPaid']);
    final balance = _number(widget.orderData['balanceDue']);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Invoice'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        const Text(
                          agencyName,
                          style: TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(agencyAddress),
                        const Text('Mobile: $agencyPhone'),
                        const SizedBox(height: 4),
                        const Text(
                          'GSTIN: $gstNumber',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        const Divider(height: 24),
                        const Text(
                          'TAX INVOICE',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 12),
                        _detailRow('Invoice No.', _invoiceNumber),
                        _detailRow('Date', _dateText),
                        const Divider(),
                        _detailRow('Customer', _retailerName),
                        _detailRow('Mobile', _retailerMobile),
                        _detailRow('Address', _retailerAddress),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Products',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                ..._items.map((item) {
                  return Card(
                    child: ListTile(
                      title: Text(item['productName']?.toString() ?? ''),
                      subtitle: Text(
                        'Qty: ${item['quantity']}  |  Rate: Rs ${_money(item['unitPrice'])}',
                      ),
                      trailing: Text(
                        'Rs ${_money(item['lineTotal'])}',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  );
                }),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        _detailRow('Total Amount', 'Rs ${_money(total)}'),
                        _detailRow('Paid Amount', 'Rs ${_money(paid)}'),
                        const Divider(),
                        _detailRow(
                          'Balance Due',
                          'Rs ${_money(balance)}',
                          bold: true,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: _previewAndPrintPdf,
                  icon: const Icon(Icons.picture_as_pdf),
                  label: const Text('A4 PDF / Print'),
                ),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  onPressed: _sharePdf,
                  icon: const Icon(Icons.share),
                  label: const Text('Share Invoice on WhatsApp'),
                ),
                const SizedBox(height: 16),
                const Text(
                  '58mm Thermal Printer',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
                DropdownButtonFormField<PrinterType>(
                  value: _printerType,
                  decoration: const InputDecoration(
                    labelText: 'Printer Connection',
                    border: OutlineInputBorder(),
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: PrinterType.bluetooth,
                      child: Text('Bluetooth'),
                    ),
                    DropdownMenuItem(
                      value: PrinterType.usb,
                      child: Text('USB'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value == null) return;
                    setState(() {
                      _printerType = value;
                      _printers = [];
                      _selectedPrinter = null;
                    });
                  },
                ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _scanPrinters,
                  icon: const Icon(Icons.search),
                  label: const Text('Search Printers'),
                ),
                if (_printers.isNotEmpty)
                  DropdownButtonFormField<PrinterDevice>(
                    value: _selectedPrinter,
                    decoration: const InputDecoration(
                      labelText: 'Select Printer',
                      border: OutlineInputBorder(),
                    ),
                    items: _printers.map((printer) {
                      return DropdownMenuItem(
                        value: printer,
                        child: Text(
                          printer.name ?? printer.address ?? 'Printer',
                        ),
                      );
                    }).toList(),
                    onChanged: (value) {
                      setState(() => _selectedPrinter = value);
                    },
                  ),
                const SizedBox(height: 8),
                ElevatedButton.icon(
                  onPressed: _printThermal,
                  icon: const Icon(Icons.print),
                  label: const Text('Print 58mm Bill'),
                ),
                const SizedBox(height: 20),
                const Center(
                  child: Text('Thank you for your business!'),
                ),
              ],
            ),
    );
  }

  Widget _detailRow(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value.isEmpty ? '-' : value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

