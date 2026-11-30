import 'package:agritrack_pro/app/theme.dart';
import 'package:agritrack_pro/models/entities.dart';
import 'package:agritrack_pro/services/store_repository.dart';
import 'package:agritrack_pro/widgets/checkout_dialog.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class CheckoutRepository extends Fake implements StoreRepository {
  final requests = <String?>[];
  int sequence = 0;
  @override
  Stream<DocumentSnapshot<Map<String, dynamic>>> watchGcashSettings() =>
      const Stream.empty();
  @override
  String newRequestId() => 'request-${++sequence}';
  @override
  Future<String> createCustomerOrder(List<CartLine> cart,
      {required String deliveryMode,
      required String paymentMethod,
      String paymentReference = '',
      String address = '',
      String customerEmail = '',
      String customerName = '',
      String? requestId}) async {
    requests.add(requestId);
    if (requests.length == 1) {
      throw FirebaseFunctionsException(
          code: 'unavailable', message: 'Please retry');
    }
    return 'order-created';
  }
}

void main() {
  testWidgets(
      'checkout validates customer details and retries the same request',
      (tester) async {
    final repo = CheckoutRepository();
    String? result;
    final product = Product(
        id: 'rice',
        name: 'Rice',
        category: 'Seeds',
        unit: 'bag',
        price: 100,
        cost: 60,
        stock: 5,
        reorderLevel: 1);
    await tester.pumpWidget(MaterialApp(
        theme: AgriTheme.light,
        home: Builder(
            builder: (context) => Scaffold(
                body: TextButton(
                    onPressed: () async {
                      result = await showDialog<String>(
                          context: context,
                          builder: (_) => CheckoutDialog(
                              repo: repo, cart: [CartLine(product, 2)]));
                    },
                    child: const Text('Open checkout'))))));
    await tester.tap(find.text('Open checkout'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Place order'));
    await tester.pumpAndSettle();
    expect(find.text('Enter your name'), findsOneWidget);
    expect(repo.requests, isEmpty);
    await tester.enterText(find.byType(TextFormField).first, 'Farmer');
    await tester.tap(find.text('Place order'));
    await tester.pumpAndSettle();
    expect(find.text('Retry order'), findsOneWidget);
    expect(
        tester.widget<TextFormField>(find.byType(TextFormField).first).enabled,
        false);
    await tester.tap(find.text('Retry order'));
    await tester.pumpAndSettle();
    expect(repo.requests, ['request-1', 'request-1']);
    expect(result, 'order-created');
    expect(tester.takeException(), isNull);
  });
}
