import 'entities.dart';

String paymentLabel(String status) => switch (status) {
      'pending_verification' => 'Pending Verification',
      'paid' => 'Paid',
      'rejected' => 'Rejected',
      _ => 'Pending Payment',
    };
String orderLabel(String status) => switch (status) {
      'pending_approval' => 'Pending owner approval',
      'approved' => 'Approved',
      'awaiting_payment_verification' => 'Awaiting Payment Verification',
      'payment_confirmed' => 'Payment Confirmed',
      'processing' => 'Processing',
      'ready' => 'Ready for Pickup or Delivery',
      'completed' => 'Completed',
      _ => 'Pending Payment',
    };

class GcashSettings {
  final String imageBase64,
      accountName,
      mobileNumber,
      businessName,
      ownerName,
      ownerId;
  final bool enabled;
  bool get available =>
      enabled &&
      imageBase64.isNotEmpty &&
      ownerId.isNotEmpty &&
      accountName.isNotEmpty &&
      mobileNumber.isNotEmpty;
  GcashSettings(Map<String, dynamic> data)
      : imageBase64 = data['imageBase64'] ?? '',
        accountName = data['accountName'] ?? '',
        mobileNumber = data['mobileNumber'] ?? '',
        businessName = data['businessName'] ?? '',
        ownerName = data['ownerName'] ?? '',
        ownerId = data['ownerId'] ?? '',
        enabled = data['enabled'] == true;
}

class PaymentReceipt {
  final String id;
  final Map<String, dynamic> data;
  PaymentReceipt(this.id, this.data);
  String get number => data['receiptNumber'] ?? id;
  String get orderId => data['orderId'] ?? '';
  String get customerName => data['customerName'] ?? data['customer'] ?? '';
  String get businessName => data['businessName'] ?? 'AgriTrack Pro';
  String get verifiedBy => data['verifiedByName'] ?? '';
  String get reference => data['paymentReference'] ?? '';
  String get method => data['method'] ?? '';
  DateTime get confirmedAt => date(data['confirmedAt'] ?? data['createdAt']);
  double get total => n(data['total']).toDouble();
  List<Map<String, dynamic>> get items => (data['items'] as List? ?? [])
      .map((item) => Map<String, dynamic>.from(item as Map))
      .toList();
}

class PaymentNotification {
  final String id, title, message, orderId;
  final bool read;
  final DateTime createdAt;
  PaymentNotification(this.id, Map<String, dynamic> data)
      : title = data['title'] ?? '',
        message = data['message'] ?? '',
        orderId = data['orderId'] ?? '',
        read = data['readAt'] != null,
        createdAt = date(data['createdAt']);
}
