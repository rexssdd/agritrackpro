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
  final open = List.generate(7, (_) => TextEditingController(text: '08:00'));
  final close = List.generate(7, (_) => TextEditingController(text: '17:00'));
  final closed = List<bool>.filled(7, false);
  bool enabled = true, saving = false, loaded = false;

  @override
  void dispose() {
    for (final c in [...open, ...close]) c.dispose();
    super.dispose();
  }

  void _load(DocumentSnapshotLike snapshot) {
    if (loaded) return;
    loaded = true;
    final data = snapshot.data;
    if (data == null) return;
    enabled = data['enabled'] != false;
    final weekly = data['weekly'];
    if (weekly is Map)
      for (var i = 0; i < 7; i++) {
        final day = weekly['$i'];
        if (day is Map) {
          open[i].text = day['open'] ?? open[i].text;
          close[i].text = day['close'] ?? close[i].text;
          closed[i] = day['closed'] == true;
        }
      }
  }

  Future<void> _save() async {
    setState(() => saving = true);
    try {
      await widget.repo.saveStoreHours(StoreHours(enabled: enabled, weekly: {
        for (var i = 0; i < 7; i++)
          '$i': {
            'open': open[i].text.trim(),
            'close': close[i].text.trim(),
            'closed': closed[i]
          }
      }));
      if (mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Store hours saved.')));
    } catch (e) {
      if (mounted) errorMessage(context, e);
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
      stream: widget.repo.watchStoreHours(),
      builder: (context, snapshot) {
        final data = snapshot.data;
        if (data != null) _load(DocumentSnapshotLike(data.data()));
        return ListView(padding: const EdgeInsets.all(16), children: [
          const AgriPageHeader(
              title: 'Store hours',
              subtitle:
                  'Only the owner can decide when orders are available for pickup or delivery.',
              icon: Icons.schedule),
          SwitchListTile(
              title: const Text('Store accepts orders'),
              value: enabled,
              onChanged: (v) => setState(() => enabled = v)),
          for (var i = 0; i < 7; i++)
            Card(
                child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(children: [
                      Expanded(child: Text(names[i])),
                      SizedBox(
                          width: 82,
                          child: TextField(
                              controller: open[i],
                              decoration:
                                  const InputDecoration(labelText: 'Opens'))),
                      const SizedBox(width: 8),
                      SizedBox(
                          width: 82,
                          child: TextField(
                              controller: close[i],
                              decoration:
                                  const InputDecoration(labelText: 'Closes'))),
                      Checkbox(
                          value: closed[i],
                          onChanged: (v) =>
                              setState(() => closed[i] = v ?? false)),
                      const Text('Closed')
                    ]))),
          const SizedBox(height: 12),
          FilledButton.icon(
              onPressed: saving ? null : _save,
              icon: const Icon(Icons.save),
              label: Text(saving ? 'Saving...' : 'Save store hours')),
        ]);
      });
}

class DocumentSnapshotLike {
  const DocumentSnapshotLike(this.data);
  final Map<String, dynamic>? data;
}
