import 'package:cloud_firestore/cloud_firestore.dart';

num n(dynamic v) => v is num ? v : 0;
DateTime date(dynamic v) =>
    v is Timestamp ? v.toDate() : DateTime.fromMillisecondsSinceEpoch(0);

class Product {
  final String id, name, category, unit, description, imageBase64, imageUrl;
  final double price, cost;
  final int stock, reorderLevel;
  final bool active;
  Product(
      {required this.id,
      required this.name,
      required this.category,
      required this.unit,
      required this.price,
      required this.cost,
      required this.stock,
      required this.reorderLevel,
      this.active = true,
      this.description = '',
      this.imageBase64 = '',
      this.imageUrl = ''});
  factory Product.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data()!;
    return Product(
        id: d.id,
        name: m['name'] ?? '',
        category: m['category'] ?? '',
        unit: m['unit'] ?? 'pcs',
        price: n(m['price']).toDouble(),
        cost: n(m['cost']).toDouble(),
        stock: n(m['stock']).toInt(),
        reorderLevel: n(m['reorderLevel']).toInt(),
        active: m['active'] != false,
        description: m['description'] ?? '',
        imageBase64: m['imageBase64'] is String ? m['imageBase64'] : '',
        imageUrl: m['imageUrl'] is String ? m['imageUrl'] : '');
  }
  Map<String, dynamic> toMap() => {
        'description': description,
        'imageBase64': imageBase64,
        'imageUrl': imageUrl,
        'name': name,
        'category': category,
        'unit': unit,
        'price': price,
        'cost': cost,
        'stock': stock,
        'reorderLevel': reorderLevel,
        'active': active,
        'updatedAt': FieldValue.serverTimestamp()
      };
}

class Sale {
  final String id, method, customer, cashierId, paymentReference;
  final double total, cost, amountPaid;
  final bool costRecorded, manualCost;
  final DateTime createdAt;
  final List<dynamic> items;
  Sale(this.id, Map<String, dynamic> m)
      : method = m['method'] ?? '',
        paymentReference = m['paymentReference'] ?? '',
        customer = m['customer'] ?? '',
        cashierId = m['cashierId'] ?? '',
        total = n(m['total']).toDouble(),
        cost = n(m['cost']).toDouble(),
        costRecorded = m['costRecorded'] != false,
        manualCost = m['costSource'] == 'owner_entry',
        amountPaid = n(m['amountPaid']).toDouble(),
        createdAt = date(m['createdAt']),
        items = m['items'] ?? [];
}

class Expense {
  final String id, description, category;
  final double amount;
  final DateTime createdAt;
  Expense(this.id, Map<String, dynamic> m)
      : description = m['description'] ?? '',
        category = m['category'] ?? '',
        amount = n(m['amount']).toDouble(),
        createdAt = date(m['createdAt']);
}

class StoreHours {
  static const closedOrderMessage =
      'Your order will be processed during open store hours.';

  static DateTime philippineTime(DateTime time) =>
      time.toUtc().add(const Duration(hours: 8));

  final bool enabled;
  final Map<String, Map<String, dynamic>> weekly;
  final Map<String, Map<String, dynamic>> specialDates;

  const StoreHours({
    this.enabled = true,
    this.weekly = const {},
    this.specialDates = const {},
  });

  factory StoreHours.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data() ?? {};
    Map<String, Map<String, dynamic>> map(dynamic value) => value is Map
        ? value.map((key, value) => MapEntry(
            '$key', value is Map ? Map<String, dynamic>.from(value) : {}))
        : {};
    return StoreHours(
      enabled: data['enabled'] != false,
      weekly: map(data['weekly']),
      specialDates: map(data['specialDates']),
    );
  }

  Map<String, dynamic> toMap() => {
        'enabled': enabled,
        'weekly': weekly,
        'specialDates': specialDates,
      };

  Map<String, dynamic> forDate(DateTime date) {
    final special = specialDates[
        '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}'];
    return {
      'open': '08:00',
      'close': '17:00',
      ...?(special ?? weekly['${date.weekday % 7}']),
    };
  }

  bool isOpen(DateTime date) {
    if (!enabled) return false;
    final hours = forDate(date);
    if (hours['closed'] == true) return false;
    final open = hours['open'] as String?;
    final close = hours['close'] as String?;
    if (open == null || close == null) return false;
    final openParts = open.split(':').map(int.parse).toList();
    final closeParts = close.split(':').map(int.parse).toList();
    final opening = DateTime.utc(
        date.year, date.month, date.day, openParts[0], openParts[1]);
    final closing = DateTime.utc(
        date.year, date.month, date.day, closeParts[0], closeParts[1]);
    return !date.isBefore(opening) && date.isBefore(closing);
  }

  DateTime? nextOpen(DateTime from) {
    for (var i = 0; i < 8; i++) {
      final day = DateTime.utc(from.year, from.month, from.day + i);
      final hours = forDate(day);
      final open = hours['open'] as String?;
      if (enabled && hours['closed'] != true && open != null) {
        final parts = open.split(':').map(int.parse).toList();
        final result =
            DateTime.utc(day.year, day.month, day.day, parts[0], parts[1]);
        if (result.isAfter(from)) return result;
      }
    }
    return null;
  }
}

class CustomerOrder {
  final String customerName,
      businessOwnerId,
      paymentStatus,
      orderStatus,
      proofId,
      receiptId,
      rejectionReason,
      verifiedByName;
  final DateTime submittedAt, verifiedAt;
  final String id,
      customerId,
      customerEmail,
      address,
      deliveryMode,
      paymentMethod,
      paymentReference,
      status,
      saleId;
  final bool storeClosedAtOrder;
  final String scheduleMessage;
  final DateTime estimatedFulfillmentAt;
  final double total;
  final DateTime createdAt;
  final List<dynamic> items;
  CustomerOrder(this.id, Map<String, dynamic> m)
      : customerName = m['customerName'] ?? m['customerEmail'] ?? '',
        businessOwnerId = m['businessOwnerId'] ?? '',
        paymentStatus = m['paymentStatus'] ??
            (m['status'] == 'confirmed' ? 'paid' : 'pending'),
        orderStatus = m['orderStatus'] ??
            (m['status'] == 'confirmed' ? 'completed' : 'pending_payment'),
        proofId = m['proofId'] ?? '',
        receiptId = m['receiptId'] ?? m['saleId'] ?? '',
        rejectionReason = m['rejectionReason'] ?? '',
        verifiedByName = m['verifiedByName'] ?? '',
        submittedAt = date(m['submittedAt']),
        verifiedAt = date(m['verifiedAt']),
        customerId = m['customerId'] ?? '',
        customerEmail = m['customerEmail'] ?? '',
        address = m['address'] ?? '',
        deliveryMode = m['deliveryMode'] ?? '',
        paymentMethod = m['paymentMethod'] ?? '',
        paymentReference = m['paymentReference'] ?? '',
        status = m['status'] ?? 'pending',
        saleId = m['saleId'] ?? '',
        storeClosedAtOrder = m['storeClosedAtOrder'] == true,
        scheduleMessage = m['scheduleMessage'] ?? '',
        estimatedFulfillmentAt = date(m['estimatedFulfillmentAt']),
        total = n(m['total']).toDouble(),
        createdAt = date(m['createdAt']),
        items = m['items'] ?? [];
}
