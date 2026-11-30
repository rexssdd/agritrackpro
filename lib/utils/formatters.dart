import 'package:intl/intl.dart';

final _currency =
    NumberFormat.currency(locale: 'en_PH', symbol: '₱', decimalDigits: 2);
final _timestamp = DateFormat('MMM d, yyyy • h:mm a');

String peso(num amount) => _currency.format(amount);
String stamp(DateTime date) => _timestamp.format(date);
