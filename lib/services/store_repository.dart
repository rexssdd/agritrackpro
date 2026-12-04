import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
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
      final existingRole = initial.data()?['role'];
      final shouldUseGoogleCustomerRole =
          isGoogle && existingRole != 'owner' && existingRole != 'customer';
      if ((initial.data()?['email'] != user.email && user.email != null) ||
          shouldUseGoogleCustomerRole) {
        // Repair profiles created before email syncing was added. Await this
        // write so owner account lists receive the email immediately after the
        // user signs in, instead of briefly showing "Email unavailable".
        try {
          final updates = <String, dynamic>{};
          if (user.email != null) updates['email'] = user.email;
          if (shouldUseGoogleCustomerRole) {
            updates.addAll({
              'role': 'customer',
              'active': true,
              'updatedAt': FieldValue.serverTimestamp(),
            });
          }
          await ref.update(updates);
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
    await operate('saveStoreHours', {'hours': hours.toMap()});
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
    await operate(
        'saveGcashQr',
        {
          'imageBase64': imageBase64,
          'accountName': accountName,
          'mobileNumber': mobileNumber,
          'businessName': businessName,
          'ownerName': ownerName,
          'enabled': enabled
        },
        requestId: requestId);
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
      {required String requestId}) async {
    await operate(
        'submitGcashPayment',
        {
          'orderId': orderId,
          'paymentReference': reference,
          'imageBase64': image
        },
        requestId: requestId);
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
    await operate('setAccountRole', {'id': id, 'role': role});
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
    final data = p.toMap()..remove('updatedAt');
    await operate('saveProduct', {'id': p.id, 'product': data});
  }

  Future<void> adjustStock(Product p, int delta, String reason) async {
    await operate(
        'adjustStock', {'id': p.id, 'delta': delta, 'reason': reason.trim()});
  }

  Future<String> checkout(List<CartLine> cart,
      {required String method,
      required double amountPaid,
      required String customer,
      String paymentReference = '',
      bool paymentVerified = false,
      String? requestId}) async {
    final result = await operate(
        'checkout',
        {
          'items': cart
              .map((l) => {'productId': l.product.id, 'quantity': l.quantity})
              .toList(),
          'method': method,
          'amountPaid': amountPaid,
          'customer': customer.trim(),
          'paymentReference': paymentReference.trim(),
          'paymentVerified': paymentVerified,
        },
        requestId: requestId);
    return result['id'] as String;
  }

  Future<String> createCustomerOrder(List<CartLine> cart,
      {required String deliveryMode,
      required String paymentMethod,
      String paymentReference = '',
      String address = '',
      String customerEmail = '',
      String customerName = '',
      String? requestId}) async {
    final result = await operate(
        'createOrder',
        {
          'items': cart
              .map((l) => {'productId': l.product.id, 'quantity': l.quantity})
              .toList(),
          'deliveryMode': deliveryMode,
          'paymentMethod': paymentMethod,
          'paymentReference': paymentReference.trim(),
          'address': address.trim(),
          'customerEmail': customerEmail.trim(),
          'customerName': customerName.trim(),
        },
        requestId: requestId);
    return result['id'] as String;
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
