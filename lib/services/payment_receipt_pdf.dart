import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import '../app/app_assets.dart';
import '../models/entities.dart';
import '../models/payment_models.dart';
import '../utils/formatters.dart';

class PaymentReceiptPdf {
  static Future<Uint8List> build(PaymentReceipt receipt) async {
    final regular =
        pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    final bold =
        pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Bold.ttf'));
    final logoData = await rootBundle.load(AppAssets.logo);
    final logo = pw.MemoryImage(logoData.buffer
        .asUint8List(logoData.offsetInBytes, logoData.lengthInBytes));
    final document = pw.Document(
        title: 'Payment receipt ${receipt.number}',
        author: receipt.businessName);
    const green = PdfColor.fromInt(0xff166534);
    pw.Widget detail(String label, String value) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 7),
        child:
            pw.Text('$label: $value', style: const pw.TextStyle(fontSize: 10)));
    document.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
        maxPages: 30,
        header: (_) => pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 20),
            child: pw.Row(children: [
              pw.Image(logo, width: 100, height: 100),
              pw.SizedBox(width: 14),
              pw.Expanded(
                  child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                    pw.Text('AgriTrack Pro',
                        style: pw.TextStyle(
                            color: green,
                            fontSize: 22,
                            fontWeight: pw.FontWeight.bold)),
                    pw.Text(receipt.businessName,
                        style: const pw.TextStyle(fontSize: 12)),
                  ])),
              pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                      horizontal: 16, vertical: 8),
                  decoration: pw.BoxDecoration(
                      color: PdfColors.green50,
                      borderRadius: pw.BorderRadius.circular(8)),
                  child: pw.Text('PAID',
                      style: pw.TextStyle(
                          color: green, fontWeight: pw.FontWeight.bold))),
            ])),
        footer: (context) => pw.Padding(
            padding: const pw.EdgeInsets.only(top: 16),
            child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(receipt.number,
                      style: const pw.TextStyle(fontSize: 8)),
                  pw.Text('Page ${context.pageNumber} of ${context.pagesCount}',
                      style: const pw.TextStyle(fontSize: 8)),
                ])),
        build: (_) => [
              pw.Text('Digital payment receipt',
                  style: pw.TextStyle(
                      fontSize: 18, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 16),
              detail('Receipt number', receipt.number),
              detail('Order ID', receipt.orderId),
              detail('Customer', receipt.customerName),
              detail('Payment confirmed',
                  '${stamp(receipt.confirmedAt.toUtc())} UTC'),
              detail('Payment method', receipt.method),
              detail('GCash reference number', receipt.reference),
              detail('Verified by', receipt.verifiedBy),
              pw.SizedBox(height: 16),
              pw.TableHelper.fromTextArray(
                  headers: ['Product', 'Quantity', 'Unit price', 'Subtotal'],
                  data: receipt.items
                      .map((item) => [
                            item['name'],
                            '${item['quantity']} ${item['unit'] ?? ''}',
                            peso(n(item['price']).toDouble()),
                            peso(n(item['subtotal']).toDouble())
                          ])
                      .toList(),
                  headerStyle: pw.TextStyle(
                      color: PdfColors.white, fontWeight: pw.FontWeight.bold),
                  headerDecoration: const pw.BoxDecoration(color: green),
                  cellStyle: const pw.TextStyle(fontSize: 10),
                  cellPadding: const pw.EdgeInsets.all(9),
                  columnWidths: {
                    0: const pw.FlexColumnWidth(3),
                    1: const pw.FlexColumnWidth(1.4),
                    2: const pw.FlexColumnWidth(1.5),
                    3: const pw.FlexColumnWidth(1.5)
                  },
                  cellAlignments: {
                    1: pw.Alignment.centerRight,
                    2: pw.Alignment.centerRight,
                    3: pw.Alignment.centerRight
                  }),
              pw.SizedBox(height: 18),
              pw.Align(
                  alignment: pw.Alignment.centerRight,
                  child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.end,
                      children: [
                        pw.Text('Subtotal: ${peso(receipt.total)}'),
                        pw.SizedBox(height: 8),
                        pw.Text('Total amount paid: ${peso(receipt.total)}',
                            style: pw.TextStyle(
                                fontSize: 16,
                                color: green,
                                fontWeight: pw.FontWeight.bold)),
                      ])),
              pw.SizedBox(height: 30),
              pw.Divider(color: PdfColors.grey300),
              pw.Text('Thank you for supporting ${receipt.businessName}!',
                  style: pw.TextStyle(
                      color: green, fontWeight: pw.FontWeight.bold)),
              pw.SizedBox(height: 8),
              pw.Text(
                  'Payment was manually verified by the owner. Keep this receipt for your records.',
                  style: const pw.TextStyle(fontSize: 10)),
            ]));
    return document.save();
  }
}
