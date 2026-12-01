import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../services/store_repository.dart';
import '../../widgets/agri_page.dart';

class AccountsView extends StatefulWidget {
  const AccountsView({super.key, required this.repo});
  final StoreRepository repo;
  @override
  State<AccountsView> createState() => _AccountsViewState();
}

class _AccountsViewState extends State<AccountsView> {
  late final accounts = widget.repo.watchAccounts();
  final pending = <String>{};
  String search = '';

  Future<void> act(
      String id, Future<void> Function() action, String message) async {
    if (pending.contains(id)) return;
    setState(() => pending.add(id));
    try {
      await action();
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Unable to complete this action. Check your connection and owner permissions.')));
      }
    } finally {
      if (mounted) setState(() => pending.remove(id));
    }
  }

  Future<void> changeAccess(String id, String email, bool active) async {
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
              title: Text(
                  active ? 'Allow store access?' : 'Disable store access?'),
              content: Text(active
                  ? 'Allow $email to access the store?'
                  : '$email will lose access to store data. Their login account remains available.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel')),
                FilledButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: Text(active ? 'Allow' : 'Disable'))
              ],
            ));
    if (confirmed == true && mounted) {
      await act(id, () => widget.repo.setAccountAccess(id, active),
          active ? 'Store access enabled.' : 'Store access disabled.');
    }
  }

  @override
  Widget build(BuildContext context) =>
      StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        stream: accounts,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return const Center(
                child: Text(
                    'Unable to load accounts. Please check your connection and try again.'));
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final docs = snapshot.data!.docs
              .where((d) => '${d.data()['email'] ?? ''} ${d.id}'
                  .toLowerCase()
                  .contains(search.toLowerCase()))
              .toList()
            ..sort((a, b) {
              final aCustomer = a.data()['role'] == 'customer';
              final bCustomer = b.data()['role'] == 'customer';
              if (aCustomer != bCustomer) return aCustomer ? -1 : 1;
              final byAccess = (a.data()['active'] == true ? 1 : 0)
                  .compareTo(b.data()['active'] == true ? 1 : 0);
              return byAccess != 0
                  ? byAccess
                  : '${a.data()['email'] ?? a.id}'
                      .compareTo('${b.data()['email'] ?? b.id}');
            });
          return ListView(padding: const EdgeInsets.all(16), children: [
            const AgriPageHeader(
                title: 'Accounts',
                subtitle:
                    'Manage store access, assign workspaces, and support your team.',
                icon: Icons.manage_accounts_outlined),
            TextField(
                onChanged: (value) => setState(() => search = value),
                decoration: const InputDecoration(
                    labelText: 'Search email or account ID',
                    prefixIcon: Icon(Icons.search))),
            const SizedBox(height: 12),
            if (docs.isEmpty)
              const Text(
                  'No accounts found. New users appear after signing in to the app.'),
            for (var index = 0; index < docs.length; index++) ...[
              if (index == 0 ||
                  (docs[index - 1].data()['role'] == 'customer') !=
                      (docs[index].data()['role'] == 'customer'))
                Padding(
                    padding: const EdgeInsets.only(top: 16, bottom: 4),
                    child: Text(
                      docs[index].data()['role'] == 'customer'
                          ? 'Customer accounts'
                          : 'Staff accounts',
                      style: Theme.of(context).textTheme.titleLarge,
                    )),
              Builder(builder: (context) {
                final doc = docs[index];
                final data = doc.data();
                final isAdmin = widget.repo.role == 'admin';
                final roleOptions = isAdmin
                    ? const [
                        'owner',
                        'admin',
                        'cashier',
                        'inventory',
                        'customer',
                        'staff'
                      ]
                    : const [
                        'admin',
                        'cashier',
                        'inventory',
                        'customer',
                        'staff'
                      ];
                final email =
                    (data['email'] ?? data['gmail'] ?? data['authEmail'])
                            ?.toString()
                            .trim() ??
                        '';
                final active = data['active'] == true;
                final self = doc.id == widget.repo.uid;
                final working = pending.contains(doc.id);
                return Card(
                    child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SelectableText(
                                email.isEmpty
                                    ? 'Email unavailable'
                                    : 'Email: $email',
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(
                                  '${data['role'] ?? 'staff'} • ${active ? 'Access enabled' : 'Pending / disabled'}${self ? ' • You' : ''}'),
                              SelectableText('Account ID: ${doc.id}'),
                              if (email.isEmpty)
                                const Text(
                                    'This user must sign in again to sync their email.'),
                              const SizedBox(height: 8),
                              if (!self)
                                DropdownButtonFormField<String>(
                                  key: ValueKey('${doc.id}-${data['role']}'),
                                  initialValue:
                                      roleOptions.contains(data['role'])
                                          ? data['role'] as String
                                          : null,
                                  decoration: const InputDecoration(
                                      labelText: 'Assigned role / workspace'),
                                  items: [
                                    if (isAdmin)
                                      const DropdownMenuItem(
                                          value: 'owner', child: Text('Owner')),
                                    if (isAdmin)
                                      const DropdownMenuItem(
                                          value: 'admin',
                                          child: Text('Administrator')),
                                    if (!isAdmin)
                                      const DropdownMenuItem(
                                          value: 'admin',
                                          child: Text('Administrator')),
                                    const DropdownMenuItem(
                                        value: 'cashier',
                                        child: Text('Cashier')),
                                    const DropdownMenuItem(
                                        value: 'inventory',
                                        child: Text('Inventory personnel')),
                                    const DropdownMenuItem(
                                        value: 'customer',
                                        child: Text('Customer catalog')),
                                    const DropdownMenuItem(
                                        value: 'staff', child: Text('Staff')),
                                  ],
                                  onChanged: working
                                      ? null
                                      : (role) {
                                          if (role != null) {
                                            act(
                                                doc.id,
                                                () => widget.repo
                                                    .setAccountRole(
                                                        doc.id, role),
                                                'Workspace updated.');
                                          }
                                        },
                                ),
                              if (!self && data['role'] == 'staff')
                                SwitchListTile.adaptive(
                                  contentPadding: EdgeInsets.zero,
                                  title: const Text('Inventory management'),
                                  subtitle: const Text(
                                      'Allow product edits and stock adjustments'),
                                  value: data['inventoryAccess'] == true,
                                  onChanged: working
                                      ? null
                                      : (enabled) => act(
                                          doc.id,
                                          () => widget.repo.setInventoryAccess(
                                              doc.id, enabled),
                                          enabled
                                              ? 'Inventory access granted.'
                                              : 'Inventory access removed.'),
                                ),
                              Wrap(spacing: 8, children: [
                                if (!self)
                                  OutlinedButton(
                                      onPressed: working
                                          ? null
                                          : () => changeAccess(
                                              doc.id,
                                              email.isEmpty ? doc.id : email,
                                              !active),
                                      child: Text(active
                                          ? 'Disable access'
                                          : 'Allow access')),
                                TextButton(
                                    onPressed: working || email.isEmpty
                                        ? null
                                        : () => act(
                                            doc.id,
                                            () => widget.repo
                                                .sendAccountReset(email),
                                            'If this email has a password account, a reset link has been sent. Google users can continue with Google.'),
                                    child: const Text('Send password reset')),
                              ]),
                              if (working) const LinearProgressIndicator(),
                            ])));
              }),
            ],
          ]);
        },
      );
}
