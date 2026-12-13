import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:agritrack_pro/models/entities.dart';
import 'package:agritrack_pro/services/cloudinary_product_image_uploader.dart';
import 'package:agritrack_pro/services/store_repository.dart';
import 'package:agritrack_pro/widgets/product_form_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:image_picker/image_picker.dart';

class ImageRepo extends Fake implements StoreRepository {
  Product? saved;
  @override
  Future<void> saveProduct(Product product) async {
    saved = product;
  }
}

void main() {
  test('Cloudinary upload targets the configured dynamic folder', () async {
    const url = 'https://res.cloudinary.com/a78gezpf/image/upload/product.png';
    final client = MockClient((request) async {
      expect(request.url.path, '/v1_1/a78gezpf/image/upload');
      expect(request.body, contains('name="asset_folder"'));
      expect(request.body, contains('agritrackPro/products'));
      expect(request.body, contains('name="upload_preset"'));
      return http.Response(jsonEncode({'secure_url': url}), 200);
    });
    addTearDown(client.close);
    final uploader = CloudinaryProductImageUploader(client: client);
    final file =
        XFile.fromData(Uint8List.fromList([1, 2, 3]), name: 'product.png');
    expect(await uploader.upload(file), url);
  });

  testWidgets('Product photo selection persists and removal clears the image',
      (tester) async {
    final bytes = (await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawColor(const Color(0xff008800), ui.BlendMode.src);
      final picture = recorder.endRecording();
      final image = await picture.toImage(2, 2);
      final generated =
          (await image.toByteData(format: ui.ImageByteFormat.png))!
              .buffer
              .asUint8List();
      image.dispose();
      picture.dispose();
      return generated;
    }))!;
    final repo = ImageRepo();
    Product product(String photo, {String url = ''}) => Product(
        id: 'p1',
        name: 'Seeds',
        category: 'Seeds',
        unit: 'bag',
        price: 10,
        cost: 5,
        stock: 2,
        reorderLevel: 1,
        description: 'Seeds for planting',
        imageBase64: photo,
        imageUrl: url);
    Future<void> open(Product old, Future<XFile?> Function() pick,
        {Future<String> Function(XFile)? upload}) async {
      await tester.pumpWidget(MaterialApp(
          key: UniqueKey(),
          home: Scaffold(
              body: ProductFormDialog(
                  key: UniqueKey(),
                  repo: repo,
                  product: old,
                  chooseImage: pick,
                  uploadImage: upload))));
      await tester.pumpAndSettle();
    }

    await open(
        product(''),
        () async =>
            XFile.fromData(bytes, name: 'photo.png', mimeType: 'image/png'));
    await tester.runAsync(() async {
      await tester.tap(find.text('Add photo'));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(find.text('Change photo'), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    await tester.tap(find.text('Save product'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm and save'));
    await tester.pumpAndSettle();
    expect(repo.saved!.imageBase64, base64Encode(bytes));
    expect(repo.saved!.toMap()['imageBase64'], base64Encode(bytes));
    await open(product(base64Encode(bytes)), () async => null);
    await tester.tap(find.text('Change photo'));
    await tester.pumpAndSettle();
    expect(find.byType(Image), findsOneWidget);
    await tester.tap(find.text('Remove photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save product'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm and save'));
    await tester.pumpAndSettle();
    expect(repo.saved!.imageBase64, '');
    await open(
        product(''),
        () async =>
            XFile.fromData(Uint8List(120 * 1024 + 1), name: 'large.png'));
    await tester.tap(find.text('Add photo'));
    await tester.pumpAndSettle();
    expect(find.textContaining('This photo is too large'), findsOneWidget);
    expect(find.byType(Image), findsNothing);

    const url = 'https://res.cloudinary.com/agritrack/image/upload/seeds.png';
    var attempts = 0;
    Future<XFile> pickPhoto() async => XFile.fromData(bytes, name: 'photo.png');
    Future<String> upload(XFile file) async {
      if (++attempts == 1) throw StateError('service unavailable');
      return url;
    }

    await open(product('', url: url), pickPhoto, upload: upload);
    Future<void> changePhoto() async {
      await tester.runAsync(() async {
        await tester.tap(find.text('Change photo'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
    }

    repo.saved = null;
    await changePhoto();
    expect(tester.widget<Image>(find.byType(Image)).image, isA<MemoryImage>());
    await tester.tap(find.text('Save product'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm and save'));
    await tester.pumpAndSettle();
    expect(repo.saved!.imageBase64, base64Encode(bytes));
    expect(repo.saved!.imageUrl, isEmpty);

    await open(product(base64Encode(bytes)), pickPhoto, upload: upload);
    repo.saved = null;
    await changePhoto();
    expect(find.text('Change photo'), findsOneWidget);
    expect(attempts, 2);
    expect(tester.widget<Image>(find.byType(Image)).image, isA<NetworkImage>());
    await tester.tap(find.text('Save product'));
    await tester.pumpAndSettle();
    expect(repo.saved, isNull);
    await tester.tap(find.text('Confirm and save'));
    await tester.pumpAndSettle();
    expect(repo.saved!.toMap()['imageUrl'], url);
    expect(repo.saved!.imageBase64, isEmpty);

    await open(product(base64Encode(bytes), url: url), () async => null);
    await tester.tap(find.text('Remove photo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save product'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm and save'));
    await tester.pumpAndSettle();
    expect(repo.saved!.imageUrl, isEmpty);
    expect(repo.saved!.imageBase64, isEmpty);
  });
}
