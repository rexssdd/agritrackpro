import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:agritrack_pro/app/theme.dart';
import 'package:agritrack_pro/models/entities.dart';
import 'package:agritrack_pro/services/store_repository.dart';
import 'package:agritrack_pro/views/customer/customer_order_view.dart';
import 'package:agritrack_pro/views/inventory/product_inventory_view.dart';
import 'package:agritrack_pro/widgets/product_card.dart';
import 'package:agritrack_pro/widgets/product_image_placeholder.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Product product({String image = '', bool active = true}) => Product(
    id: 'seeds',
    name: 'Corn seeds for the next growing season',
    description:
        'Corn seeds supplied in bags for planting in the next growing season. Keep the package label for product information.',
    category: 'Seeds',
    unit: 'bag',
    price: 250,
    cost: 100,
    stock: 2,
    reorderLevel: 1,
    active: active,
    imageBase64: image);

class ProductDisplayRepo extends Fake implements StoreRepository {
  final adjustments = <(String, int, String)>[];

  @override
  Stream<List<Product>> watchProducts() => Stream.value([product()]);

  @override
  Stream<DocumentSnapshot<Map<String, dynamic>>> watchStoreHours() =>
      Stream.value(_StoreHoursDocument());

  @override
  Stream<DocumentSnapshot<Map<String, dynamic>>> watchGcashSettings() =>
      const Stream.empty();

  @override
  Future<void> adjustStock(Product product, int delta, String reason) async {
    adjustments.add((product.id, delta, reason));
  }
}

class _ArchivedInventoryRepo extends ProductDisplayRepo {
  final listings = StreamController<List<Product>>();
  final restored = <String>[];

  @override
  Stream<List<Product>> watchProducts() => listings.stream;

  @override
  Future<void> unarchiveProduct(String id) async {
    restored.add(id);
    listings.add([product()]);
  }
}

// ignore: subtype_of_sealed_class
class _StoreHoursDocument extends Fake
    implements DocumentSnapshot<Map<String, dynamic>> {
  @override
  Map<String, dynamic> data() => {'enabled': false};
}

void main() {
  testWidgets('description previews open the complete saved description',
      (tester) async {
    final description =
        List.filled(30, 'Detailed product information supplied by the owner.')
            .join(' ');
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body:
                ProductDescription(description: description, compact: true))));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ProductDescription));
    await tester.pumpAndSettle();
    expect(find.text('Product description'), findsOneWidget);
    expect(tester.widget<SelectableText>(find.byType(SelectableText)).data,
        description);
    expect(tester.takeException(), isNull);
  });
  for (final size in [const Size(360, 800), const Size(1280, 900)]) {
    testWidgets('shop shows large product images and enforces stock at $size',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(MaterialApp(
          theme: AgriTheme.light,
          home: Scaffold(body: CustomerOrderView(repo: ProductDisplayRepo()))));
      await tester.pumpAndSettle();
      expect(find.text('Store temporarily closed'), findsOneWidget);
      expect(
          find.textContaining('Corn seeds supplied in bags'), findsOneWidget);
      final imageSize = tester.getSize(find.byType(ProductImagePlaceholder));
      expect(imageSize.width, greaterThanOrEqualTo(150));
      final add = find.byTooltip('Increase quantity');
      expect(find.byTooltip('Review cart'), findsNothing);
      await tester.ensureVisible(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      await tester.tap(add);
      await tester.pumpAndSettle();
      expect(
          tester
              .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.add))
              .onPressed,
          isNull);
      expect(find.text('Cart · 2 items'), findsOneWidget);
      await tester.tap(find.byTooltip('Decrease quantity'));
      await tester.pumpAndSettle();
      expect(find.text('Cart · 1 item'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'no matches');
      await tester.pumpAndSettle();
      expect(find.text('Cart · 1 item'), findsOneWidget);
      await tester.tap(find.text('Cart · 1 item'));
      await tester.pumpAndSettle();
      expect(find.text('Review your order'), findsOneWidget);
      expect(find.textContaining('Total:'), findsOneWidget);
    });
  }

  testWidgets('inventory keeps management actions with the larger photo layout',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
        theme: AgriTheme.light,
        home: InventoryView(repo: ProductDisplayRepo(), isOwner: true)));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byTooltip('Product actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Product actions'));
    await tester.pumpAndSettle();
    expect(find.text('Edit product'), findsOneWidget);
    expect(find.text('Adjust stock'), findsOneWidget);
    expect(find.text('Archive product'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('only the owner can browse and unarchive products',
      (tester) async {
    final owner = _ArchivedInventoryRepo();
    final staff = _ArchivedInventoryRepo();
    addTearDown(owner.listings.close);
    addTearDown(staff.listings.close);
    await tester.pumpWidget(MaterialApp(
        home: InventoryView(
            key: const ValueKey('staff'),
            repo: staff,
            isOwner: false,
            canEditProducts: true)));
    staff.listings.add([product(active: false)]);
    await tester.pumpAndSettle();
    expect(find.text('Archived'), findsNothing);
    expect(find.byType(ProductCard), findsNothing);

    await tester.pumpWidget(MaterialApp(
        home: InventoryView(
            key: const ValueKey('owner'), repo: owner, isOwner: true)));
    owner.listings.add([product(active: false)]);
    await tester.pumpAndSettle();
    expect(find.byType(ProductCard), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Archived'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Product actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Unarchive product'));
    await tester.pumpAndSettle();
    expect(owner.restored, ['seeds']);
    expect(find.byType(ProductCard), findsNothing);
    await tester.tap(find.widgetWithText(ChoiceChip, 'All'));
    await tester.pumpAndSettle();
    expect(find.byType(ProductCard), findsOneWidget);
  });

  testWidgets('stock adjustment validates inputs and retains them from preview',
      (tester) async {
    final repo = ProductDisplayRepo();
    await tester.pumpWidget(
        MaterialApp(home: InventoryView(repo: repo, isOwner: true)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Product actions'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Adjust stock'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    final review = find.text('Review adjustment');
    await tester.tap(find.text('Deduct'));
    await tester.enterText(fields.at(0), '3');
    await tester.tap(review);
    await tester.pumpAndSettle();
    expect(find.text('Only 2 bag in stock'), findsOneWidget);
    expect(find.text('Enter a reason'), findsOneWidget);
    expect(repo.adjustments, isEmpty);

    await tester.enterText(fields.at(0), '1');
    await tester.enterText(fields.at(1), '  Damaged packaging  ');
    await tester.tap(review);
    await tester.pumpAndSettle();
    expect(find.textContaining('Stock after change: 1'), findsOneWidget);
    await tester.tap(find.text('Back to edit'));
    await tester.pumpAndSettle();
    expect(find.text('1'), findsOneWidget);
    expect(find.text('  Damaged packaging  '), findsOneWidget);
    expect(repo.adjustments, isEmpty);

    await tester.tap(review);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm adjustment'));
    await tester.pumpAndSettle();
    expect(repo.adjustments, [('seeds', -1, 'Damaged packaging')]);
  });

  testWidgets('product photos open a zoomable full screen preview',
      (tester) async {
    final image = base64Encode(
        File('assets/images/agritrack_icon.png').readAsBytesSync());
    await tester.pumpWidget(MaterialApp(
        home: Scaffold(
            body: Center(
                child:
                    ProductImagePlaceholder(size: 200, imageBase64: image)))));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ProductImagePlaceholder));
    await tester.pumpAndSettle();
    expect(find.text('Product photo'), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('product cards support larger accessibility text',
      (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
        theme: AgriTheme.light,
        home: MediaQuery(
            data: const MediaQueryData(
                size: Size(360, 800), textScaler: TextScaler.linear(1.6)),
            child: Scaffold(
                body: Padding(
                    padding: const EdgeInsets.all(16),
                    child: ProductGrid(
                        itemCount: 2,
                        itemBuilder: (_, index) => ProductCard(
                            product: product(),
                            footer: OutlinedButton(
                                onPressed: () {},
                                child: const Text('View product')))))))));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
