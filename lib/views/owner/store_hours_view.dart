import 'package:flutter/material.dart';
import '../../models/entities.dart';
import '../../services/store_repository.dart';
import '../../widgets/agri_page.dart';
import '../../widgets/feedback.dart';

class StoreHoursView extends StatefulWidget {
  const StoreHoursView({super.key, required this.repo});
  final StoreRepository repo;
  @override
  State<StoreHoursView> createState() => _StoreHoursViewState();
}

class _StoreHoursViewState extends State<StoreHoursView> {
  final names = const [
    'Sunday',
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday'
  ];
  final open = List.filled(7, const TimeOfDay(hour: 8, minute: 0));
  final close = List.filled(7, const TimeOfDay(hour: 17, minute: 0));
  final closed = List<bool>.filled(7, false);
  late final _hoursStream = widget.repo.watchStoreHours();
  static final _timeFormat = RegExp(r'^([01][0-9]|2[0-3]):([0-5][0-9])$');
  bool enabled = true, saving = false, loaded = false;

  TimeOfDay _readTime(Object? value, TimeOfDay fallback) {
    if (value is! String) return fallback;
    final match = _timeFormat.firstMatch(value.trim().padLeft(5, '0'));
    if (match == null) return fallback;
    return TimeOfDay(hour: int.parse(match[1]!), minute: int.parse(match[2]!));
  }

  String _storedTime(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

  Widget _timeButton(
      String label, List<TimeOfDay> times, int day, bool canEdit) {
    final time = times[day];
    final display = MaterialLocalizations.of(context)
        .formatTimeOfDay(time, alwaysUse24HourFormat: false);
    return OutlinedButton(
      onPressed: canEdit
          ? () async {
              final selected = await showTimePicker(
                context: context,
                initialTime: time,
                helpText: '${names[day]} · $label',
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context)
                      .copyWith(alwaysUse24HourFormat: false),
                  child: child!,
                ),
              );
              if (mounted && selected != null) {
                setState(() => times[day] = selected);
              }
            }
          : null,
      child: Text('$label $display'),
    );
  }

  void _load(StoreHours hours) {
    loaded = true;
    enabled = hours.enabled;
    for (var i = 0; i < 7; i++) {
      final day = hours.weekly['$i'];
      if (day == null) continue;
      open[i] = _readTime(day['open'], open[i]);
      close[i] = _readTime(day['close'], close[i]);
      closed[i] = day['closed'] == true;
    }
  }

  Future<void> _save() async {
    final weekly = <String, Map<String, dynamic>>{};
    for (var i = 0; i < 7; i++) {
      final opening = _storedTime(open[i]);
      final closing = _storedTime(close[i]);
      if (!closed[i] && opening.compareTo(closing) >= 0) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
            '${names[i]}: Closing time must be after opening time.',
          ),
        ));
        return;
      }
      weekly['$i'] = {'open': opening, 'close': closing, 'closed': closed[i]};
    }
    setState(() => saving = true);
    try {
      await widget.repo.saveStoreHours(StoreHours(
        enabled: enabled,
        weekly: weekly,
      ));
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Store hours saved.')));
      }
    } catch (e) {
      if (mounted) errorMessage(context, e);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
      stream: _hoursStream,
      builder: (context, snapshot) {
        final data = snapshot.data;
        if (data != null && !loaded) _load(StoreHours.fromDoc(data));
        final canEdit = loaded && !saving;
        return ListView(padding: const EdgeInsets.all(16), children: [
          const AgriPageHeader(
              title: 'Store hours',
              subtitle:
                  'Set Philippine store hours for checkout and order processing.',
              icon: Icons.schedule),
          if (!loaded)
            Text(snapshot.hasError
                ? 'Could not load store hours.'
                : 'Loading store hours…'),
          SwitchListTile(
              title: const Text('Store open for processing'),
              subtitle: const Text(
                  'Customers can still place pending orders when closed.'),
              value: enabled,
              onChanged: canEdit ? (v) => setState(() => enabled = v) : null),
          for (var i = 0; i < 7; i++)
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Expanded(child: Text(names[i])),
                            Checkbox(
                                value: closed[i],
                                onChanged: canEdit
                                    ? (v) =>
                                        setState(() => closed[i] = v ?? false)
                                    : null),
                            const Text('Closed'),
                          ]),
                          Wrap(spacing: 8, children: [
                            _timeButton(
                                'Opens', open, i, canEdit && !closed[i]),
                            _timeButton(
                                'Closes', close, i, canEdit && !closed[i]),
                          ]),
                        ]))),
          const SizedBox(height: 12),
          FilledButton.icon(
              onPressed: canEdit ? _save : null,
              icon: const Icon(Icons.save),
              label: Text(saving ? 'Saving...' : 'Save store hours')),
        ]);
      });
}
