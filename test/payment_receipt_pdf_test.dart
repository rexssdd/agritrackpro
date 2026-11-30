import 'dart:io';
import 'package:agritrack_pro/models/payment_models.dart';
import 'package:agritrack_pro/services/payment_receipt_pdf.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('receipt PDF embeds branding and paginates a full order', () async {
    final receipt = PaymentReceipt('test-receipt', {
      'receiptNumber': 'ATP-TEST-RECEIPT',
      'orderId': 'test-order',
      'customerName': 'Receipt test customer',
      'businessName': 'Receipt Test Farm',
      'verifiedByName': 'Test Owner',
      'method': 'GCash',
      'paymentReference': '1234567890123',
      'total': 20100,
      'confirmedAt': Timestamp.fromDate(DateTime.utc(2026, 11, 30, 8, 30)),
      'items': List.generate(
          100,
          (i) => {
                'name': 'Agricultural product ${i + 1}',
                'quantity': 2,
                'unit': 'bag',
                'price': 100.50,
                'subtotal': 201
              }),
    });
    final bytes = await PaymentReceiptPdf.build(receipt);
    expect(String.fromCharCodes(bytes.take(4)), '%PDF');
    expect(bytes.length, greaterThan(10000));
    final directory = Directory('build/payment-preview')
      ..createSync(recursive: true);
    File('${directory.path}/receipt-test.pdf').writeAsBytesSync(bytes);
  });
}
