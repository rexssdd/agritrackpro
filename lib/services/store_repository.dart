import 'dart:async';
import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:crypto/crypto.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../models/entities.dart';
import '../models/payment_models.dart';

class CartLine {
  final Product product;
  int quantity;
  CartLine(this.product, [this.quantity = 1]);
}

class StoreRepository {
  static const maxCheckoutProducts = 2;
  static const maxCashOrderProducts = 2;

  StoreRepository({FirebaseFirestore? firestore, FirebaseAuth? authentication})
      : db = firestore ?? FirebaseFirestore.instance,
        auth = authentication ?? FirebaseAuth.instance;

  final FirebaseFirestore db;
  final FirebaseAuth auth;
  String role = 'staff';
  String get uid => auth.currentUser!.uid;
  CollectionReference<Map<String, dynamic>> get products =>
      db.collection('products');
  CollectionReference<Map<String, dynamic>> get sales => db.collection('sales');
  CollectionReference<Map<String, dynamic>> get expenses =>
      db.collection('expenses');
  String newRequestId() => products.doc().id;

  Future<Map<String, dynamic>> operate(String action, Map<String, dynamic> data,
      {String? requestId}) async {
    final response = await FirebaseFunctions.instance
        .httpsCallable('storeOperation')
        .call<dynamic>({
      ...data,
      'action': action,
      'requestId': requestId ?? newRequestId(),
    });
    return Map<String, dynamic>.from(response.data as Map);
  }

  Stream<List<Product>> watchProducts() =>
      (role == 'owner' || role == 'admin' ? products : db.collection('catalog'))
          .orderBy('name')
          .snapshots()
          .map((s) => s.docs.map(Product.fromDoc).toList());
  Stream<List<Sale>> watchSales() => sales
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map((d) => Sale(d.id, d.data())).toList());

  Future<void> recordSaleCost(String saleId, int costCents) async {
    if (role != 'owner')
      throw StateError('Only the owner can record purchase costs.');
    if (costCents < 0 || costCents > 100000000000) {
      throw const FormatException('Enter a valid purchase cost.');
    }
    await sales.doc(saleId).update({
      'cost': costCents / 100,
      'costRecorded': true,
      'costSource': 'owner_entry',
      'costUpdatedBy': uid,
      'costUpdatedAt': FieldValue.serverTimestamp(),
    });
  }

  Query<Map<String, dynamic>> inPeriod(
          CollectionReference<Map<String, dynamic>> collection,
          DateTime from,
          DateTime until) =>
      collection
          .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(from))
          .where('createdAt', isLessThan: Timestamp.fromDate(until))
          .orderBy('createdAt', descending: true);
  Stream<List<Sale>> watchSalesForPeriod(DateTime from, DateTime until) =>
      inPeriod(sales, from, until)
          .snapshots()
          .map((s) => s.docs.map((d) => Sale(d.id, d.data())).toList());
  Stream<List<Expense>> watchExpensesForPeriod(DateTime from, DateTime until) =>
      inPeriod(expenses, from, until)
          .snapshots()
          .map((s) => s.docs.map((d) => Expense(d.id, d.data())).toList());
  Future<Sale> getReceipt(String id) async {
    final snapshot = await db.collection('receipts').doc(id).get();
    final data = snapshot.data();
    if (data == null) throw StateError('Receipt unavailable.');
    return Sale(snapshot.id, data);
  }

  Stream<List<Sale>> watchReceipts() {
    Query<Map<String, dynamic>> query = db.collection('receipts');
    if (role != 'owner' && role != 'admin') {
      query = query.where('cashierId', isEqualTo: uid);
    }
    return query.snapshots().map((s) =>
        s.docs.map((d) => Sale(d.id, d.data())).toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt)));
  }

  Stream<List<Expense>> watchExpenses() => expenses
      .orderBy('createdAt', descending: true)
      .snapshots()
      .map((s) => s.docs.map((d) => Expense(d.id, d.data())).toList());
  Stream<QuerySnapshot<Map<String, dynamic>>> watchStockMovements() => db
      .collection('stock_movements')
      .orderBy('createdAt', descending: true)
      .limit(300)
      .snapshots();
  Stream<QuerySnapshot<Map<String, dynamic>>> watchAuditLogs() => db
      .collection('audit_logs')
      .orderBy('createdAt', descending: true)
      .limit(300)
      .snapshots();
  Stream<DocumentSnapshot<Map<String, dynamic>>> watchProfile() async* {
    final user = auth.currentUser!;
    final ref = db.collection('users').doc(user.uid);
    final isGoogle = user.providerData
        .any((provider) => provider.providerId == 'google.com');
    final initial = await ref.get().timeout(const Duration(seconds: 20));
    if (initial.exists) {
      final email = user.email;
      if (email != null && initial.data()?['email'] != email) {
        // Repair profiles created before email syncing was added. Await this
        // write so owner account lists receive the email immediately after the
        // user signs in, instead of briefly showing "Email unavailable".
        try {
          await ref.update({'email': email});
        } catch (error) {
          debugPrint('Profile email sync failed: $error');
        }
      }
      yield await ref.get();
    } else {
      await db.runTransaction((tx) async {
        final doc = await tx.get(ref);
        if (!doc.exists) {
          tx.set(ref, {
            'email': user.email ?? '',
            'role': isGoogle ? 'customer' : 'staff',
            'active': isGoogle,
            'createdAt': FieldValue.serverTimestamp(),
          });
        }
      }).timeout(const Duration(seconds: 20));
    }
    yield* ref.snapshots();
  }

  Stream<DocumentSnapshot<Map<String, dynamic>>> watchGcashSettings() =>
      db.collection('store_settings').doc('gcash').snapshots();
  Stream<DocumentSnapshot<Map<String, dynamic>>> watchStoreHours() =>
      db.collection('store_settings').doc('hours').snapshots();

  Future<void> saveStoreHours(StoreHours hours) async {
    await db.collection('store_settings').doc('hours').set(
        {
          'enabled': hours.enabled,
          'weekly': hours.weekly,
          'updatedBy': uid,
          'updatedAt': FieldValue.serverTimestamp(),
        },
        SetOptions(
            mergeFields: ['enabled', 'weekly', 'updatedBy', 'updatedAt']));
  }

  Stream<List<CustomerOrder>> watchCustomerOrders() {
    Query<Map<String, dynamic>> query = db.collection('customer_orders');
    if (role == 'customer') query = query.where('customerId', isEqualTo: uid);
    // Keep the ownership filter on the server. Sorting this snapshot locally
    // avoids a composite index requirement and includes older undated orders.
    return query.snapshots().map((snapshot) => snapshot.docs
        .map((document) => CustomerOrder(document.id, document.data()))
        .toList()
      ..sort((a, b) {
        final byDate = b.createdAt.compareTo(a.createdAt);
        return byDate != 0 ? byDate : a.id.compareTo(b.id);
      }));
  }

  Future<void> saveGcashQr(String imageBase64,
      {String accountName = '',
      String mobileNumber = '',
      String businessName = '',
      String ownerName = '',
      bool enabled = false,
      String? requestId}) async {
    var mobile = mobileNumber.replaceAll(RegExp(r'[\s()+-]'), '');
    if (mobile.startsWith('63')) mobile = '0${mobile.substring(2)}';
    await db.collection('store_settings').doc('gcash').set({
      'imageBase64': imageBase64,
      'accountName': accountName.trim(),
      'mobileNumber': mobile,
      'businessName': businessName.trim(),
      'ownerName': ownerName.trim(),
      'enabled': enabled,
      'ownerId': uid,
      'updatedBy': uid,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Stream<CustomerOrder?> watchOrder(String id) => db
      .collection('customer_orders')
      .doc(id)
      .snapshots()
      .map((d) => d.exists ? CustomerOrder(d.id, d.data()!) : null);
  Stream<Map<String, dynamic>?> watchPaymentInstructions(String orderId) => db
      .doc('customer_orders/$orderId/payment_instructions/gcash')
      .snapshots()
      .map((d) => d.data());
  Stream<Map<String, dynamic>?> watchPaymentProof(
          String orderId, String proofId) =>
      db
          .doc('customer_orders/$orderId/payment_proofs/$proofId')
          .snapshots()
          .map((d) => d.data());
  Stream<PaymentReceipt?> watchPaymentReceipt(String id) => db
      .collection('receipts')
      .doc(id)
      .snapshots()
      .map((d) => d.exists ? PaymentReceipt(d.id, d.data()!) : null);
  Stream<List<PaymentNotification>> watchPaymentNotifications() => db
      .collection('users/$uid/notifications')
      .orderBy('createdAt', descending: true)
      .limit(100)
      .snapshots()
      .map((s) =>
          s.docs.map((d) => PaymentNotification(d.id, d.data())).toList());
  Future<void> markNotificationRead(String id) async {
    await operate('markNotificationRead', {'notificationId': id});
  }

  Future<void> submitGcashPayment(
      String orderId, String reference, String image,
      {required String requestId, required double amount}) async {
    final normalized = reference.replaceAll(RegExp(r'[\s-]'), '');
    if (!RegExp(r'^\d{10,32}$').hasMatch(normalized) ||
        !amount.isFinite ||
        amount <= 0 ||
        amount > 1000000000) {
      throw const FormatException(
          'Enter a valid GCash reference and payment amount.');
    }
    final actor = uid;
    final order = db.collection('customer_orders').doc(orderId);
    final proof = order.collection('payment_proofs').doc(requestId);
    await db.runTransaction<void>((tx) async {
      final data = (await tx.get(order)).data();
      if (data == null ||
          data['customerId'] != actor ||
          data['paymentMethod'] != 'GCash') {
        throw const FormatException(
            'This order cannot accept GCash payment evidence.');
      }
      if (data['proofId'] == requestId) return;
      if (!['pending', 'rejected'].contains(data['paymentStatus'])) {
        throw const FormatException(
            'This order already has a payment awaiting review.');
      }
      final reported = (amount * 100).round() / 100;
      if (reported != data['total']) {
        throw const FormatException(
            'Enter the exact amount shown on the order.');
      }
      final account = data['receivingAccount'] as String;
      final claimId =
          sha256.convert(utf8.encode('$account:$normalized')).toString();
      tx.set(db.collection('gcash_references').doc(claimId), {
        'orderId': orderId,
        'receivingAccount': account,
        'paymentReference': normalized,
        'createdAt': FieldValue.serverTimestamp(),
      });
      tx.set(proof, {
        'imageBase64': image,
        'paymentReference': normalized,
        'amount': reported,
        'submittedBy': actor,
        'submittedAt': FieldValue.serverTimestamp(),
        'status': 'pending_verification',
      });
      tx.update(order, {
        'paymentReference': normalized,
        'reportedPaymentAmount': reported,
        'proofId': requestId,
        'rejectionReason': '',
        'paymentStatus': 'pending_verification',
        'orderStatus': 'awaiting_payment_verification',
        'submittedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> verifyGcashPayment(CustomerOrder order,
      {required bool approve,
      String reason = '',
      required String requestId}) async {
    await operate(
        approve ? 'confirmGcashPayment' : 'rejectGcashPayment',
        {
          'orderId': order.id,
          'proofId': order.proofId,
          'paymentReceived': approve,
          'reason': reason
        },
        requestId: requestId);
  }

  Future<void> advanceOrder(String orderId, String nextStatus,
      {required String requestId}) async {
    await operate(
        'advanceOrder', {'orderId': orderId, 'nextStatus': nextStatus},
        requestId: requestId);
  }

  Future<void> confirmCustomerOrder(String orderId) async {
    await operate('confirmOrder', {
      'orderId': orderId,
      'paymentVerified': true,
    });
  }

  Future<void> approveCashOrder(String orderId) async {
    final order = db.collection('customer_orders').doc(orderId);
    final actor = uid;
    await db.runTransaction<void>((tx) async {
      final current = (await tx.get(order)).data();
      if (current?['status'] == 'approved' && current?['approvedBy'] == actor) {
        return;
      }
      if (current?['status'] != 'pending' ||
          current?['paymentMethod'] != 'Cash') {
        throw const FormatException(
            'Only pending cash orders can be approved.');
      }
      final hours = StoreHours.fromDoc(
          await tx.get(db.collection('store_settings').doc('hours')));
      if (!hours.isOpen(StoreHours.philippineTime(DateTime.now()))) {
        throw const FormatException(
            'Approve this order during open store hours.');
      }
      tx.update(order, {
        'status': 'approved',
        'orderStatus': 'approved',
        'approvedBy': actor,
        'approvedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Stream<QuerySnapshot<Map<String, dynamic>>> watchAccounts() =>
      db.collection('users').snapshots();

  void _requireAdmin() {
    if (role != 'admin') {
      throw StateError('Only administrators can manage accounts.');
    }
  }

  Future<void> setAccountAccess(String id, bool active) async {
    _requireAdmin();
    if (id == uid) throw StateError('You cannot change your own access.');
    await operate('setAccountAccess', {'id': id, 'active': active});
  }

  Future<void> setAccountRole(String id, String role) async {
    _requireAdmin();
    const allowedRoles = [
      'owner',
      'admin',
      'cashier',
      'inventory',
      'customer',
      'staff'
    ];
    if (id == uid || !allowedRoles.contains(role)) {
      throw ArgumentError('Invalid role change');
    }
    await db.collection('users').doc(id).update({
      'role': role,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> setInventoryAccess(String id, bool enabled) async {
    _requireAdmin();
    if (id == uid) throw ArgumentError('Cannot change your own access');
    await operate('setInventoryAccess', {'id': id, 'enabled': enabled});
  }

  Future<void> sendAccountReset(String email) {
    _requireAdmin();
    return auth.sendPasswordResetEmail(email: email.trim());
  }

  Future<void> saveProduct(Product p) async {
    final creating = p.id.isEmpty;
    final editingCost = role == 'owner';
    final product = creating ? products.doc() : products.doc(p.id);
    final catalog = db.collection('catalog').doc(product.id);
    final audit = db.collection('audit_logs').doc();
    final actor = uid;
    double cents(double amount) => (amount * 100).round() / 100;

    await db.runTransaction<void>((tx) async {
      var stock = p.stock;
      if (!creating) {
        final published = (await tx.get(catalog)).data();
        final current = published ?? (await tx.get(product)).data();
        if (current == null) throw StateError('This product no longer exists.');
        stock = current['stock'] as int;
      }
      final public = p.toMap()
        ..remove('cost')
        ..['price'] = cents(p.price)
        ..['stock'] = stock;
      final record = <String, dynamic>{
        ...public,
        'lastProductSaveId': audit.id,
        if (editingCost || creating) 'cost': editingCost ? cents(p.cost) : 0,
        if (editingCost || creating) 'costConfirmed': editingCost,
      };
      if (creating) {
        tx.set(product, record);
      } else {
        tx.update(product, record..remove('stock'));
      }
      tx.set(catalog, public);
      if (creating && stock > 0) {
        tx.set(db.collection('stock_movements').doc(audit.id), {
          'productId': product.id,
          'productName': p.name,
          'before': 0,
          'after': stock,
          'delta': stock,
          'reason': 'Opening stock',
          'createdAt': FieldValue.serverTimestamp(),
          'userId': actor,
        });
      }
      tx.set(audit, {
        'action': 'saveProduct',
        'actorUid': actor,
        'actorRole': role,
        'summary': 'saveProduct completed',
        'targetId': product.id,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> unarchiveProduct(String id) async {
    if (role != 'owner')
      throw StateError('Only the owner can unarchive products.');
    final product = products.doc(id);
    final catalog = db.collection('catalog').doc(id);
    final audit = db.collection('audit_logs').doc();
    final actor = uid;
    await db.runTransaction<void>((tx) async {
      final current = await tx.get(product);
      if (!current.exists) throw StateError('This product no longer exists.');
      final item = Product.fromDoc(current);
      if (item.active) return;
      if (item.description.trim().isEmpty) {
        throw const FormatException(
            'Add a product description before unarchiving.');
      }
      final updatedAt = FieldValue.serverTimestamp();
      tx.update(product, {
        'active': true,
        'updatedAt': updatedAt,
        'lastProductSaveId': audit.id,
      });
      tx.set(
          catalog,
          item.toMap()
            ..remove('cost')
            ..['active'] = true
            ..['updatedAt'] = updatedAt);
      tx.set(audit, {
        'action': 'saveProduct',
        'actorUid': actor,
        'actorRole': role,
        'summary': 'saveProduct completed',
        'targetId': id,
        'createdAt': updatedAt,
      });
    });
  }

  Future<void> adjustStock(Product p, int delta, String reason) async {
    final note = reason.trim();
    if (delta == 0 ||
        delta.abs() > 10000000 ||
        note.isEmpty ||
        note.length > 500) {
      throw StateError(
          'Enter a valid stock change and a reason up to 500 characters.');
    }
    final item = db.collection('catalog').doc(p.id);
    final movement = db.collection('stock_movements').doc();
    final audit = db.collection('audit_logs').doc(movement.id);
    final actor = uid;
    final adjusted = await db.runTransaction((tx) async {
      final current = (await tx.get(item)).data();
      if (current == null) return false;
      final before = current['stock'] as int;
      final after = before + delta;
      if (after < 0 || after > 10000000) {
        throw StateError('The updated stock must be between 0 and 10,000,000.');
      }
      final stock = {'stock': after, 'updatedAt': FieldValue.serverTimestamp()};
      tx.update(
          products.doc(p.id), {...stock, 'lastStockMovementId': movement.id});
      tx.update(item, stock);
      tx.set(movement, {
        'productId': p.id,
        'productName': current['name'],
        'delta': delta,
        'before': before,
        'after': after,
        'reason': note,
        'userId': actor,
        'createdAt': FieldValue.serverTimestamp(),
      });
      tx.set(audit, {
        'action': 'adjustStock',
        'actorUid': actor,
        'actorRole': role,
        'summary': 'adjustStock completed',
        'targetId': p.id,
        'createdAt': FieldValue.serverTimestamp(),
      });
      return true;
    });
    if (!adjusted) {
      await operate(
          'adjustStock', {'id': p.id, 'delta': delta, 'reason': note});
    }
  }

  Future<String> checkout(List<CartLine> cart,
      {required String method,
      required double amountPaid,
      required String customer,
      String paymentReference = '',
      bool paymentVerified = false,
      String? requestId}) async {
    if (cart.isEmpty ||
        cart.length > maxCheckoutProducts ||
        cart.map((line) => line.product.id).toSet().length != cart.length) {
      throw StateError(
          'A sale can contain up to $maxCheckoutProducts different products.');
    }
    if (!amountPaid.isFinite || amountPaid < 0 || amountPaid > 1000000000) {
      throw StateError('Enter a valid amount received.');
    }
    final paidCents = (amountPaid * 100).round();
    final actor = uid;
    final id = '${actor}_${requestId ?? newRequestId()}';
    final receipt = db.collection('receipts').doc(id);
    final hoursRef = db.collection('store_settings').doc('hours');
    return db.runTransaction<String>((tx) async {
      if ((await tx.get(receipt)).exists) return id;
      final hours = StoreHours.fromDoc(await tx.get(hoursRef));
      if (!hours.isOpen(StoreHours.philippineTime(DateTime.now()))) {
        throw const FormatException('Store is closed');
      }
      final items = <Map<String, dynamic>>[];
      final previousStock = <int>[];
      var totalCents = 0;
      for (final line in cart) {
        final productId = line.product.id;
        final current =
            (await tx.get(db.collection('catalog').doc(productId))).data();
        if (current == null ||
            current['active'] == false ||
            line.quantity <= 0 ||
            line.quantity > (current['stock'] as int)) {
          throw StateError(
              'Some products are unavailable or have insufficient stock.');
        }
        final unitCents = ((current['price'] as num) * 100).round();
        final subtotalCents = unitCents * line.quantity;
        totalCents += subtotalCents;
        previousStock.add(current['stock'] as int);
        items.add({
          'productId': productId,
          'name': current['name'],
          'unit': current['unit'],
          'quantity': line.quantity,
          'price': unitCents / 100,
          'subtotal': subtotalCents / 100,
        });
      }
      if (paidCents < totalCents) {
        throw const FormatException('Amount received is insufficient.');
      }
      final sale = {
        'cashierId': actor,
        'customer': customer.trim(),
        'method': method,
        'paymentReference': paymentReference.trim(),
        'paymentVerified': method == 'Cash' || paymentVerified,
        'amountPaid': paidCents / 100,
        'change': (paidCents - totalCents) / 100,
        'total': totalCents / 100,
        'costRecorded': false,
        'items': items,
        'createdAt': FieldValue.serverTimestamp(),
      };
      for (var i = 0; i < cart.length; i++) {
        final line = cart[i];
        final productId = line.product.id;
        final before = previousStock[i];
        final after = before - line.quantity;
        final stock = {
          'stock': after,
          'updatedAt': FieldValue.serverTimestamp()
        };
        tx.update(products.doc(productId), {...stock, 'lastSaleId': id});
        tx.update(db.collection('catalog').doc(productId), stock);
        tx.set(db.collection('stock_movements').doc('${id}_$productId'), {
          'productId': productId,
          'productName': items[i]['name'],
          'before': before,
          'after': after,
          'delta': -line.quantity,
          'reason': 'Sale',
          'saleId': id,
          'userId': actor,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }
      tx.set(sales.doc(id), sale);
      tx.set(receipt, sale);
      return id;
    });
  }

  Future<String> createCustomerOrder(List<CartLine> cart,
      {required String deliveryMode,
      required String paymentMethod,
      String paymentReference = '',
      String address = '',
      String customerEmail = '',
      String customerName = '',
      String? requestId}) async {
    return _placeOrder(cart, deliveryMode, paymentMethod, address.trim(),
        customerName.trim(), requestId);
  }

  Future<String> _placeOrder(
      List<CartLine> cart,
      String deliveryMode,
      String method,
      String address,
      String customerName,
      String? requestId) async {
    if (method != 'Cash' && method != 'GCash') {
      throw const FormatException('Choose an available payment method.');
    }
    if (cart.isEmpty ||
        cart.length > maxCashOrderProducts ||
        cart.map((line) => line.product.id).toSet().length != cart.length) {
      throw const FormatException(
          'An order can contain up to $maxCashOrderProducts different products.');
    }
    if (customerName.isEmpty ||
        customerName.length > 120 ||
        address.length > 500 ||
        (deliveryMode != 'Pickup' &&
            (deliveryMode != 'Cash on delivery' || address.isEmpty))) {
      throw const FormatException(
          'Check the customer name and delivery address.');
    }
    final user = auth.currentUser!;
    final order = db
        .collection('customer_orders')
        .doc('${user.uid}_${requestId ?? newRequestId()}');
    return db.runTransaction<String>((tx) async {
      if ((await tx.get(order)).exists) return order.id;
      final hours = StoreHours.fromDoc(
          await tx.get(db.collection('store_settings').doc('hours')));
      final closed = !hours.isOpen(StoreHours.philippineTime(DateTime.now()));
      GcashSettings? payment;
      if (method == 'GCash') {
        payment = GcashSettings(
            (await tx.get(db.collection('store_settings').doc('gcash')))
                    .data() ??
                {});
        if (!payment.available)
          throw const FormatException('GCash is unavailable.');
      }
      final items = <Map<String, dynamic>>[];
      var totalCents = 0;
      for (final line in cart) {
        final id = line.product.id;
        final data = (await tx.get(db.collection('catalog').doc(id))).data();
        if (data == null ||
            data['active'] == false ||
            line.quantity <= 0 ||
            line.quantity > (data['stock'] as int)) {
          throw const FormatException(
              'Some products are unavailable or have insufficient stock.');
        }
        final unitCents = ((data['price'] as num) * 100).round();
        if (unitCents != (line.product.price * 100).round()) {
          throw const FormatException(
              'A price changed. Reopen your cart to review the updated total.');
        }
        final subtotalCents = unitCents * line.quantity;
        totalCents += subtotalCents;
        items.add({
          'productId': id,
          'name': data['name'],
          'unit': data['unit'],
          'quantity': line.quantity,
          'price': unitCents / 100,
          'subtotal': subtotalCents / 100,
        });
      }
      tx.set(order, {
        'customerId': user.uid,
        'customerName': customerName,
        'customerEmail': user.email ?? '',
        'address': address,
        'items': items,
        'total': totalCents / 100,
        'deliveryMode': deliveryMode,
        'paymentMethod': method,
        'paymentReference': '',
        'paymentStatus': 'pending',
        'orderStatus': payment == null ? 'pending_approval' : 'pending_payment',
        if (payment != null) ...{
          'businessOwnerId': payment.ownerId,
          'businessName': payment.businessName,
          'ownerName': payment.ownerName,
          'accountName': payment.accountName,
          'receivingAccount': payment.mobileNumber,
        },
        'status': 'pending',
        'storeClosedAtOrder': closed,
        'scheduleMessage': closed ? StoreHours.closedOrderMessage : '',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (payment != null) {
        tx.set(order.collection('payment_instructions').doc('gcash'), {
          'imageBase64': payment.imageBase64,
          'accountName': payment.accountName,
          'mobileNumber': payment.mobileNumber,
          'total': totalCents / 100,
        });
      }
      return order.id;
    });
  }

  Future<void> addExpense(String description, String category, double amount,
      {DateTime? expenseDate}) async {
    await operate('addExpense', {
      'description': description.trim(),
      'category': category,
      'amount': amount,
      'date': (expenseDate ?? DateTime.now()).toUtc().toIso8601String()
    });
  }

  Future<void> publishExistingData() async {
    for (final collection in ['products', 'sales']) {
      String? after;
      do {
        final result = await operate('publish',
            {'collection': collection, if (after != null) 'after': after});
        after = result['after'] as String?;
      } while (after != null);
    }
  }
}
