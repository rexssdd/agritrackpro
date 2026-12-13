import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../app/app_assets.dart';
import '../models/entities.dart';
import '../utils/formatters.dart';

class FinancialReportPdf {
  static Future<Uint8List> build({
    required String period,
    required List<Sale> sales,
    required List<Expense> expenses,
    List<Sale> previousSales = const [],
    List<Expense> previousExpenses = const [],
  }) async {
    final regular =
        pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf'));
    final bold =
        pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Bold.ttf'));
    final logoData = await rootBundle.load(AppAssets.logo);
    final logo = pw.MemoryImage(logoData.buffer
        .asUint8List(logoData.offsetInBytes, logoData.lengthInBytes));
    const green = PdfColor.fromInt(0xff166534);
    final revenue = sales.fold<double>(0, (total, sale) => total + sale.total);
    final hasCosts = sales.every((sale) => sale.costRecorded);
    final cost = sales.fold<double>(0, (total, sale) => total + sale.cost);
    final expensesTotal =
        expenses.fold<double>(0, (total, expense) => total + expense.amount);
    final netProfit = revenue - cost - expensesTotal;
    final fileDate = DateTime.now().toIso8601String().substring(0, 10);
    final document = pw.Document(
      title: 'AgriTrackPro $period financial report',
      author: 'AgriTrackPro',
    );

    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        theme: pw.ThemeData.withFont(base: regular, bold: bold),
        maxPages: 30,
        header: (_) => pw.Padding(
          padding: const pw.EdgeInsets.only(bottom: 18),
          child: pw.Row(
            children: [
              pw.Image(logo, width: 62, height: 62),
              pw.SizedBox(width: 12),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'AgriTrackPro',
                    style: pw.TextStyle(
                      color: green,
                      fontSize: 21,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                  pw.Text('Administrator financial report'),
                ],
              ),
            ],
          ),
        ),
        footer: (context) => pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text('Generated $fileDate',
                style: const pw.TextStyle(fontSize: 8)),
            pw.Text(
              'Page ${context.pageNumber} of ${context.pagesCount}',
              style: const pw.TextStyle(fontSize: 8),
            ),
          ],
        ),
        build: (_) => [
          pw.Text(
            'Sales and profit report',
            style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          pw.Text('Reporting period: $period'),
          pw.SizedBox(height: 12),
          pw.Text('Comparison with previous period',
              style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
          pw.TableHelper.fromTextArray(
            headers: ['Metric', 'Current', 'Previous'],
            data: [
              [
                'Revenue',
                peso(revenue),
                peso(previousSales.fold<double>(0, (a, b) => a + b.total))
              ],
              [
                'Expenses',
                peso(expensesTotal),
                peso(previousExpenses.fold<double>(0, (a, b) => a + b.amount))
              ],
              ['Transactions', '${sales.length}', '${previousSales.length}'],
            ],
            headerDecoration: const pw.BoxDecoration(color: green),
            headerStyle: pw.TextStyle(
                color: PdfColors.white, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 18),
          pw.TableHelper.fromTextArray(
            headers: ['Metric', 'Amount'],
            data: [
              ['Revenue', peso(revenue)],
              ['Cost of goods', hasCosts ? peso(cost) : 'Unavailable'],
              ['Operating expenses', peso(expensesTotal)],
              ['Gross profit', hasCosts ? peso(revenue - cost) : 'Unavailable'],
              [
                'Estimated net profit',
                hasCosts ? peso(netProfit) : 'Unavailable'
              ],
            ],
            headerStyle: pw.TextStyle(
                color: PdfColors.white, fontWeight: pw.FontWeight.bold),
            headerDecoration: const pw.BoxDecoration(color: green),
            cellStyle: const pw.TextStyle(fontSize: 10),
            cellPadding: const pw.EdgeInsets.all(8),
            cellAlignments: {1: pw.Alignment.centerRight},
          ),
          pw.SizedBox(height: 20),
          pw.Text(
            'Completed sales (${sales.length})',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          if (sales.isEmpty)
            pw.Text('No completed sales were recorded for this period.')
          else
            pw.TableHelper.fromTextArray(
              headers: ['Date', 'Customer', 'Method', 'Amount'],
              data: sales
                  .map((sale) => [
                        stamp(sale.createdAt),
                        sale.customer.isEmpty
                            ? 'Walk-in customer'
                            : sale.customer,
                        sale.method,
                        peso(sale.total),
                      ])
                  .toList(),
              headerStyle: pw.TextStyle(
                  color: PdfColors.white, fontWeight: pw.FontWeight.bold),
              headerDecoration: const pw.BoxDecoration(color: green),
              cellStyle: const pw.TextStyle(fontSize: 8),
              cellPadding: const pw.EdgeInsets.all(6),
              cellAlignments: {3: pw.Alignment.centerRight},
            ),
          pw.SizedBox(height: 20),
          pw.Text(
            'Operating expenses (${expenses.length})',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          if (expenses.isEmpty)
            pw.Text('No operating expenses were recorded for this period.')
          else
            pw.TableHelper.fromTextArray(
              headers: ['Date', 'Description', 'Category', 'Amount'],
              data: expenses
                  .map((expense) => [
                        stamp(expense.createdAt),
                        expense.description,
                        expense.category,
                        peso(expense.amount),
                      ])
                  .toList(),
              headerStyle: pw.TextStyle(
                  color: PdfColors.white, fontWeight: pw.FontWeight.bold),
              headerDecoration: const pw.BoxDecoration(color: green),
              cellStyle: const pw.TextStyle(fontSize: 8),
              cellPadding: const pw.EdgeInsets.all(6),
              cellAlignments: {3: pw.Alignment.centerRight},
            ),
          pw.SizedBox(height: 20),
          pw.Text(
            'This report is an operational estimate based on recorded sales, product costs, and expenses. It is not an audited financial statement.',
            style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
          ),
        ],
      ),
    );
    return document.save();
  }
}
