import 'package:flutter/material.dart';
import '../../app/theme.dart';
import '../../models/entities.dart';
import '../../services/store_repository.dart';
import '../../widgets/agri_page.dart';
import '../../utils/formatters.dart';

class ExpensesView extends StatefulWidget {
  const ExpensesView({super.key, required this.repo, required this.canRecord});
  final StoreRepository repo;
  final bool canRecord;
  @override
  State<ExpensesView> createState() => _ExpensesViewState();
}

class _ExpensesViewState extends State<ExpensesView> {
  late final _expenses = widget.repo.watchExpenses();

  Future<void> _add() async {
    final saved = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _ExpenseDialog(repo: widget.repo));
    if (saved == true && mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Expense recorded.')));
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Expense>>(
      stream: _expenses,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const Center(
              child: AgriEmptyState(
                  title: 'Unable to load expenses',
                  message: 'Check your connection and store access.',
                  icon: Icons.wifi_off_outlined));
        }
        if (!snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final expenses = snapshot.data!;
        return ListView(padding: const EdgeInsets.all(20), children: [
          AgriPageHeader(
              title: 'Expenses',
              subtitle: 'Keep a clear record of your operating costs.',
              icon: Icons.payments_outlined,
              action: widget.canRecord
                  ? FilledButton.icon(
                      onPressed: _add,
                      icon: const Icon(Icons.add),
                      label: const Text('Record expense'))
                  : null),
          if (expenses.isEmpty)
            const AgriEmptyState(
                title: 'No expenses recorded',
                message:
                    'Record rent, utilities, deliveries, and other store expenses.',
                icon: Icons.receipt_long_outlined),
          for (final expense in expenses)
            Card(
                child: ListTile(
                    leading: const CircleAvatar(
                        backgroundColor: Color(0xFFFFF6E5),
                        child: Icon(Icons.receipt_long_outlined,
                            color: Color(0xFFA56700))),
                    title: Text(expense.description,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                        '${expense.category} · ${stamp(expense.createdAt)}'),
                    trailing: Text(peso(expense.amount),
                        style: const TextStyle(fontWeight: FontWeight.w700)))),
        ]);
      });
}

class _ExpenseDialog extends StatefulWidget {
  const _ExpenseDialog({required this.repo});
  final StoreRepository repo;
  @override
  State<_ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends State<_ExpenseDialog> {
  final _form = GlobalKey<FormState>();
  final _description = TextEditingController();
  final _amount = TextEditingController();
  String _category = 'Operating';
  DateTime _date = DateTime.now();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _description.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.repo.addExpense(_description.text.trim(), _category,
          double.parse(_amount.text.trim()),
          expenseDate: _date);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() => _error =
            'Unable to save expense. Check your connection and try again.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
      canPop: !_saving,
      child: AlertDialog(
        title: const Text('Record expense'),
        content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
                child: Form(
                    key: _form,
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      if (_error != null)
                        Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(_error!,
                                style:
                                    const TextStyle(color: AgriTheme.error))),
                      TextFormField(
                          controller: _description,
                          enabled: !_saving,
                          maxLength: 500,
                          decoration: const InputDecoration(
                              labelText: 'Description',
                              hintText: 'What was this expense for?'),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                                  ? 'Enter a description.'
                                  : null),
                      const SizedBox(height: 12),
                      TextFormField(
                          controller: _amount,
                          enabled: !_saving,
                          keyboardType: const TextInputType.numberWithOptions(
                              decimal: true),
                          decoration:
                              const InputDecoration(labelText: 'Amount (₱)'),
                          validator: (value) {
                            final amount = double.tryParse(value?.trim() ?? '');
                            return amount == null ||
                                    !amount.isFinite ||
                                    amount <= 0 ||
                                    amount > 1e9
                                ? 'Enter an amount greater than zero (up to 1 billion).'
                                : null;
                          }),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                          initialValue: _category,
                          decoration:
                              const InputDecoration(labelText: 'Category'),
                          items: [
                            for (final category in [
                              'Operating',
                              'Rent',
                              'Utilities',
                              'Delivery',
                              'Other'
                            ])
                              DropdownMenuItem(
                                  value: category, child: Text(category))
                          ],
                          onChanged: _saving
                              ? null
                              : (value) => setState(() => _category = value!)),
                      const SizedBox(height: 12),
                      ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Expense date'),
                          subtitle: Text(stamp(_date)),
                          trailing: const Icon(Icons.calendar_today_outlined),
                          onTap: _saving
                              ? null
                              : () async {
                                  final chosen = await showDatePicker(
                                      context: context,
                                      initialDate: _date,
                                      firstDate: DateTime(2000),
                                      lastDate: DateTime.now());
                                  if (chosen != null && mounted) {
                                    setState(() => _date = chosen);
                                  }
                                }),
                      if (_saving) const LinearProgressIndicator(),
                    ])))),
        actions: [
          TextButton(
              onPressed: _saving ? null : () => Navigator.pop(context, false),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: _saving ? null : _save,
              child: Text(_saving ? 'Saving...' : 'Save'))
        ],
      ));
}
