import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../services/store_repository.dart';
import '../../widgets/agri_page.dart';

class AdminLogsView extends StatefulWidget {
  const AdminLogsView({super.key, required this.repo});
  final StoreRepository repo;
  @override
  State<AdminLogsView> createState() => _AdminLogsViewState();
}

class _AdminLogsViewState extends State<AdminLogsView> {
  String action = 'All actions', search = '';
  DateTime? from, until;

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: widget.repo.watchAuditLogs(),
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(child: Text('Unable to load audit logs.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final all = snapshot.data!.docs;
          final actions = <String>{
            'All actions',
            ...all.map((d) => '${d.data()['action'] ?? ''}')
          }.toList()
            ..sort();
          final query = search.trim().toLowerCase();
          final docs = all.where((doc) {
            final data = doc.data(), timestamp = data['createdAt'];
            final date = timestamp is Timestamp ? timestamp.toDate() : null;
            final text =
                '${data['actorUid'] ?? ''} ${data['action'] ?? ''} ${data['summary'] ?? ''}'
                    .toLowerCase();
            return (action == 'All actions' || data['action'] == action) &&
                (query.isEmpty || text.contains(query)) &&
                (from == null || date == null || !date.isBefore(from!)) &&
                (until == null ||
                    date == null ||
                    date.isBefore(until!.add(const Duration(days: 1))));
          }).toList();
          return ListView(padding: const EdgeInsets.all(16), children: [
            const AgriPageHeader(
                title: 'Audit logs',
                subtitle:
                    'Monitor account, inventory, sales, orders, and payment activity.',
                icon: Icons.history_edu_outlined),
            const SizedBox(height: 12),
            Wrap(spacing: 12, runSpacing: 12, children: [
              SizedBox(
                  width: 220,
                  child: TextField(
                      decoration: const InputDecoration(
                          labelText: 'Search logs',
                          prefixIcon: Icon(Icons.search)),
                      onChanged: (value) => setState(() => search = value))),
              SizedBox(
                  width: 190,
                  child: DropdownButtonFormField<String>(
                      initialValue:
                          actions.contains(action) ? action : 'All actions',
                      decoration: const InputDecoration(labelText: 'Action'),
                      items: actions
                          .map((value) => DropdownMenuItem(
                              value: value, child: Text(value)))
                          .toList(),
                      onChanged: (value) =>
                          setState(() => action = value ?? 'All actions'))),
              OutlinedButton.icon(
                  onPressed: () async {
                    final value = await showDatePicker(
                        context: context,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now(),
                        initialDate: from ?? DateTime.now());
                    if (value != null) setState(() => from = value);
                  },
                  icon: const Icon(Icons.calendar_today),
                  label: Text(from == null
                      ? 'From date'
                      : '${from!.year}-${from!.month}-${from!.day}')),
              OutlinedButton.icon(
                  onPressed: () async {
                    final value = await showDatePicker(
                        context: context,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now(),
                        initialDate: until ?? DateTime.now());
                    if (value != null) setState(() => until = value);
                  },
                  icon: const Icon(Icons.event),
                  label: Text(until == null
                      ? 'To date'
                      : '${until!.year}-${until!.month}-${until!.day}')),
              TextButton(
                  onPressed: () => setState(() {
                        action = 'All actions';
                        search = '';
                        from = null;
                        until = null;
                      }),
                  child: const Text('Clear filters')),
            ]),
            const SizedBox(height: 12),
            Text('${docs.length} of ${all.length} logs shown'),
            Card(
                clipBehavior: Clip.antiAlias,
                child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columns: const [
                        DataColumn(label: Text('Time')),
                        DataColumn(label: Text('Actor')),
                        DataColumn(label: Text('Action')),
                        DataColumn(label: Text('Summary'))
                      ],
                      rows: docs.map((doc) {
                        final data = doc.data(), timestamp = data['createdAt'];
                        final time = timestamp is Timestamp
                            ? timestamp
                                .toDate()
                                .toLocal()
                                .toString()
                                .substring(0, 16)
                            : 'Pending';
                        return DataRow(cells: [
                          DataCell(Text(time)),
                          DataCell(Text('${data['actorUid'] ?? ''}')),
                          DataCell(Text('${data['action'] ?? ''}')),
                          DataCell(Text('${data['summary'] ?? ''}'))
                        ]);
                      }).toList(),
                    ))),
            if (docs.isEmpty)
              const Padding(
                  padding: EdgeInsets.all(24),
                  child: Text('No logs match the selected filters.')),
          ]);
        },
      );
}
