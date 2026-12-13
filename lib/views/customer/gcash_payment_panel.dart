import 'package:flutter/material.dart';
import '../../models/entities.dart';
import '../../services/payment_files.dart';
import '../../services/store_repository.dart';
import '../../utils/formatters.dart';
import '../../widgets/feedback.dart';
import '../../widgets/payment_image.dart';

class GcashPaymentPanel extends StatefulWidget {
  const GcashPaymentPanel({super.key, required this.repo, required this.order});
  final StoreRepository repo;
  final CustomerOrder order;
  @override
  State<GcashPaymentPanel> createState() => _GcashPaymentPanelState();
}

class _GcashPaymentPanelState extends State<GcashPaymentPanel> {
  final form = GlobalKey<FormState>();
  final reference = TextEditingController();
  final amount = TextEditingController();
  late final instructions =
      widget.repo.watchPaymentInstructions(widget.order.id);
  String image = '';
  String? requestId;
  bool busy = false, locked = false;
  @override
  void dispose() {
    reference.dispose();
    amount.dispose();
    super.dispose();
  }

  void message(String text) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  Future<void> choose() async {
    try {
      final selected = await PaymentFiles.pickImage();
      if (mounted && selected != null) setState(() => image = selected);
    } catch (error) {
      if (mounted) message(paymentErrorText(error));
    }
  }

  Future<void> submit() async {
    if (!form.currentState!.validate()) return;
    if (image.isEmpty) {
      message('Upload your successful GCash transaction screenshot.');
      return;
    }
    setState(() {
      busy = true;
      locked = true;
    });
    requestId ??= widget.repo.newRequestId();
    try {
      await widget.repo.submitGcashPayment(
          widget.order.id, reference.text.trim(), image,
          requestId: requestId!, amount: double.parse(amount.text.trim()));
      if (mounted) message('Payment submitted. Pending owner verification.');
    } catch (error) {
      if (mounted) {
        message(paymentErrorText(error));
        setState(() {
          locked = paymentNeedsRetry(error);
          if (!locked) requestId = null;
        });
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Card(
      child: Padding(
          padding: const EdgeInsets.all(20),
          child: Form(
              key: form,
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Pay with GCash',
                        style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 12),
                    const Text(
                        '1. Save or scan the QR below in your GCash app.\n2. Pay the exact amount and check the receiving account.\n3. Enter the amount and reference number, then upload your successful transaction screenshot.'),
                    const SizedBox(height: 16),
                    StreamBuilder(
                        stream: instructions,
                        builder: (context, snapshot) {
                          if (snapshot.hasError) {
                            return const Text(
                                'Unable to load payment instructions. Check your connection.');
                          }
                          if (!snapshot.hasData) {
                            return const LinearProgressIndicator();
                          }
                          final data = snapshot.data!;
                          final encoded = data['imageBase64'] as String? ?? '';
                          return Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text('Account: ${data['accountName']}'),
                                Text('Mobile: ${data['mobileNumber']}'),
                                Text(
                                    'Amount payable: ${peso(widget.order.total)}',
                                    style:
                                        Theme.of(context).textTheme.titleLarge),
                                const SizedBox(height: 12),
                                if (encoded.isNotEmpty)
                                  PaymentImage(encoded)
                                else
                                  const Text(
                                      'QR unavailable. Contact the owner before paying.'),
                                OutlinedButton.icon(
                                    onPressed: busy || encoded.isEmpty
                                        ? null
                                        : () async {
                                            try {
                                              final saved =
                                                  await PaymentFiles.saveQr(
                                                      encoded, widget.order.id);
                                              if (mounted && saved != null) {
                                                message(
                                                    'QR code saved. Open GCash and choose it in the scanner.');
                                              }
                                            } catch (error) {
                                              if (mounted) {
                                                message(
                                                    paymentErrorText(error));
                                              }
                                            }
                                          },
                                    icon: const Icon(Icons.download_outlined),
                                    label: const Text('Save QR Code')),
                              ]);
                        }),
                    const SizedBox(height: 20),
                    if (image.isNotEmpty) PaymentImage(image),
                    OutlinedButton.icon(
                        onPressed: busy || locked ? null : choose,
                        icon: const Icon(Icons.add_photo_alternate_outlined),
                        label: Text(image.isEmpty
                            ? 'Upload payment screenshot'
                            : 'Replace payment screenshot')),
                    const SizedBox(height: 12),
                    TextFormField(
                        controller: reference,
                        enabled: !busy && !locked,
                        maxLength: 40,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                            labelText: 'GCash reference number'),
                        validator: (value) => RegExp(r'^\d{10,32}$').hasMatch(
                                (value ?? '').replaceAll(RegExp(r'[\s-]'), ''))
                            ? null
                            : 'Enter the numeric reference (10–32 digits)'),
                    TextFormField(
                        controller: amount,
                        enabled: !busy && !locked,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration:
                            const InputDecoration(labelText: 'Amount paid (₱)'),
                        validator: (value) {
                          final paid = double.tryParse(value?.trim() ?? '');
                          if (paid == null || !paid.isFinite || paid <= 0) {
                            return 'Enter the amount paid';
                          }
                          if ((paid * 100).roundToDouble() !=
                              (widget.order.total * 100).roundToDouble()) {
                            return 'Enter the exact amount shown on the order';
                          }
                          return null;
                        }),
                    const Text(
                        'Only the owner can verify payment. Never send passwords, OTPs, or MPINs.'),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                        onPressed: busy ? null : submit,
                        icon: const Icon(Icons.send_outlined),
                        label: Text(busy
                            ? 'Submitting…'
                            : locked
                                ? 'Retry payment submission'
                                : 'Submit Payment')),
                  ]))));
}
