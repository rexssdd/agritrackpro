import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/entities.dart';

class ShopHoursPanel extends StatefulWidget {
  const ShopHoursPanel(
      {super.key, required this.hours, this.now = DateTime.now});

  final Stream<StoreHours> hours;
  final DateTime Function() now;

  @override
  State<ShopHoursPanel> createState() => _ShopHoursPanelState();
}

class _ShopHoursPanelState extends State<ShopHoursPanel> {
  late final Timer _clock;

  @override
  void initState() {
    super.initState();
    _clock =
        Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<StoreHours>(
        stream: widget.hours,
        builder: (context, snapshot) {
          final hours = snapshot.data;
          if (snapshot.hasError || hours == null) {
            return _status(
              context,
              Icons.schedule,
              snapshot.hasError
                  ? 'Store hours unavailable'
                  : 'Checking store hours',
            );
          }

          // Keep Philippine wall-clock fields independent of the device timezone.
          final now = StoreHours.philippineTime(widget.now());
          if (hours.isOpen(now)) {
            final closing = hours.forDate(now)['close'] as String;
            final closeTime = DateFormat('HH:mm').parseUtc(closing);
            return _status(context, Icons.storefront_outlined, 'Open now',
                'Closes at ${DateFormat('h:mm a').format(closeTime)} Philippine time');
          }

          final next = hours.nextOpen(now);
          return _status(
            context,
            Icons.schedule,
            hours.enabled ? 'Closed now' : 'Store temporarily closed',
            next == null
                ? 'Pickup and delivery times are unavailable.'
                : 'Reopens ${DateFormat('EEE, MMM d').add_jm().format(next)} Philippine time',
            StoreHours.closedOrderMessage,
          );
        },
      );

  Widget _status(BuildContext context, IconData icon, String title,
      [String? detail, String? notice]) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      liveRegion: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: theme.colorScheme.surfaceContainerLow,
          border: Border.all(color: theme.colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Icon(icon, color: theme.colorScheme.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: theme.textTheme.titleSmall),
                    if (notice != null)
                      Text(notice, style: theme.textTheme.bodySmall),
                    if (detail != null)
                      Text(detail, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
