import 'dart:typed_data';
import 'package:flutter/material.dart';
import '../../widgets/app_logo.dart';
import 'package:printing/printing.dart';
import '../../models/entities.dart';
import '../../models/payment_models.dart';
import '../../services/store_repository.dart';
import '../../services/payment_files.dart';
import '../../services/payment_receipt_pdf.dart';
import '../../utils/formatters.dart';
import '../../widgets/feedback.dart';

class ReceiptView extends StatefulWidget {
  const ReceiptView({super.key, required this.repo, required this.receiptId});
  final StoreRepository repo;
  final String receiptId;
  @override
  State<ReceiptView> createState() => _ReceiptViewState();
}

class _ReceiptViewState extends State<ReceiptView> {
  late final receipts = widget.repo.watchPaymentReceipt(widget.receiptId);
  Future<Uint8List>? pdf;
  bool busy = false;
  Future<void> action(PaymentReceipt receipt, String action) async {
    setState(() => busy = true);
    try {
      final bytes = await (pdf ??= PaymentReceiptPdf.build(receipt));
      if (action == 'print') {
        await Printing.layoutPdf(
            onLayout: (_) async => bytes, name: receipt.number);
      }
      if (action == 'share') {
        await Printing.sharePdf(
            bytes: bytes, filename: '${receipt.number}.pdf');
      }
      if (action == 'save') {
        final saved = await PaymentFiles.savePdf(bytes, receipt.number);
        if (mounted && saved != null) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Receipt PDF saved.')));
        }
      }
    } catch (error) {
      pdf = null;
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(paymentErrorText(error))));
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      appBar: AppBar(title: const Text('Digital receipt')),
      body: StreamBuilder<PaymentReceipt?>(
          stream: receipts,
          builder: (context, snapshot) {
            if (snapshot.hasError) {
              return const Center(
                  child: Text(
                      'Unable to load receipt. Check your connection and access.'));
            }
            if (!snapshot.hasData) {
              return Center(
                  child: snapshot.connectionState == ConnectionState.waiting
                      ? const CircularProgressIndicator()
                      : const Text('Receipt not found.'));
            }
            final receipt = snapshot.data!;
            return ListView(padding: const EdgeInsets.all(20), children: [
              Center(
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 700),
                      child: Card(
                          child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    const Center(
                                        child:
                                            AppLogo(size: 160, wordmark: true)),
                                    const SizedBox(height: 12),
                                    Text('AgriTrack Pro',
                                        textAlign: TextAlign.center,
                                        style: Theme.of(context)
                                            .textTheme
                                            .headlineSmall),
                                    Text(receipt.businessName,
                                        textAlign: TextAlign.center),
                                    const Center(
                                        child: Chip(
                                            label: Text('PAID'),
                                            avatar:
                                                Icon(Icons.verified_outlined))),
                                    SelectableText(
                                        'Receipt number: ${receipt.number}\nOrder ID: ${receipt.orderId}\nCustomer: ${receipt.customerName}\nPayment method: ${receipt.method}\nGCash reference: ${receipt.reference}\nConfirmed: ${stamp(receipt.confirmedAt.toUtc())} UTC\nVerified by: ${receipt.verifiedBy}'),
                                    const Divider(height: 32),
                                    for (final item in receipt.items)
                                      Padding(
                                          padding:
                                              const EdgeInsets.only(bottom: 12),
                                          child: Text(
                                              '${item['name']}\n${item['quantity']} × ${peso(n(item['price']).toDouble())} = ${peso(n(item['subtotal']).toDouble())}')),
                                    const Divider(),
                                    Text('Subtotal: ${peso(receipt.total)}'),
                                    Text(
                                        'Total amount paid: ${peso(receipt.total)}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleLarge),
                                    const SizedBox(height: 20),
                                    Text(
                                        'Thank you for supporting ${receipt.businessName}!'),
                                    const SizedBox(height: 20),
                                    Wrap(
                                        spacing: 10,
                                        runSpacing: 10,
                                        children: [
                                          OutlinedButton.icon(
                                              onPressed: busy
                                                  ? null
                                                  : () =>
                                                      action(receipt, 'print'),
                                              icon: const Icon(
                                                  Icons.print_outlined),
                                              label:
                                                  const Text('Print Receipt')),
                                          FilledButton.icon(
                                              onPressed: busy
                                                  ? null
                                                  : () =>
                                                      action(receipt, 'save'),
                                              icon: const Icon(
                                                  Icons.download_outlined),
                                              label:
                                                  const Text('Download PDF')),
                                          OutlinedButton.icon(
                                              onPressed: busy
                                                  ? null
                                                  : () =>
                                                      action(receipt, 'share'),
                                              icon: const Icon(
                                                  Icons.share_outlined),
                                              label:
                                                  const Text('Share Receipt')),
                                        ]),
                                    if (busy) const LinearProgressIndicator(),
                                  ]))))),
            ]);
          }));
}
