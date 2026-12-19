import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../widgets.dart';
import 'projects.dart';

/// Common running costs of a contractor, offered as categories.
const expenseCategories = [
  'exp_fuel', 'exp_equipment_hire', 'exp_transport', 'exp_wages', 'exp_rent', 'exp_permits', 'exp_utilities',
  'exp_maintenance', 'exp_safety', 'exp_other',
];

/// Add, change or delete an expense. Returns true when something changed.
Future<bool> editExpense(BuildContext context, Expense ex, {List<String> categories = const []}) async {
  final isNew = ex.id == null;
  final cats = {...categories, for (final k in expenseCategories) tr(k)}.toList();
  final amount = TextEditingController(text: numText(ex.amount));
  final cat = TextEditingController(text: ex.category ?? '');
  final note = TextEditingController(text: ex.note ?? '');
  final form = GlobalKey<FormState>();
  var date = ex.date;
  int? projectId = ex.projectId;
  String? projectName = ex.projectName;
  final r = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        title: Text(tr('add_expense')),
        content: Form(
          key: form,
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              NumField(controller: amount, label: tr('amount'), required: true, autofocus: isNew),
              const SizedBox(height: 12),
              Autocomplete<String>(
                initialValue: TextEditingValue(text: cat.text),
                optionsBuilder: (v) => cats.where((c) => c.contains(v.text)),
                onSelected: (v) => cat.text = v,
                fieldViewBuilder: (context, ctl, focus, _) => TextField(
                  controller: ctl,
                  focusNode: focus,
                  decoration: InputDecoration(labelText: tr('category')),
                  onChanged: (v) => cat.text = v,
                ),
              ),
              const SizedBox(height: 12),
              TextField(controller: note, decoration: InputDecoration(labelText: tr('note'))),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.apartment_rounded),
                title: Text(projectName ?? tr('no_project')),
                subtitle: Text(tr('charge_to_project')),
                onTap: () async {
                  final p = await pickProject(ctx, allowNone: true);
                  if (p == null) return;
                  setD(() {
                    projectId = p.id;
                    projectName = p.id == null ? null : p.name;
                  });
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_rounded),
                title: Text(app.date(date)),
                onTap: () async {
                  final d = await showDatePicker(
                      context: ctx, firstDate: DateTime(2020), lastDate: DateTime.now(), initialDate: date);
                  if (d != null) setD(() => date = DateTime(d.year, d.month, d.day, date.hour, date.minute));
                },
              ),
            ]),
          ),
        ),
        actions: [
          if (!isNew) TextButton(onPressed: () => Navigator.pop(ctx, 'delete'), child: Text(tr('delete'))),
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(ctx, 'save');
            },
            child: Text(tr('save')),
          ),
        ],
      ),
    ),
  );
  if (r == 'delete') {
    await Db.deleteExpense(ex.id!);
    return true;
  }
  if (r != 'save') return false;
  ex
    ..amount = parseNum(amount.text) ?? 0
    ..category = cat.text.trim()
    ..note = note.text.trim()
    ..date = date
    ..projectId = projectId
    ..projectName = projectName;
  await Db.saveExpense(ex);
  return true;
}

class ExpensesScreen extends StatefulWidget {
  const ExpensesScreen({super.key});

  @override
  State<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends State<ExpensesScreen> {
  Period _period = Period.month();
  List<Expense> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await Db.expenses(_period.from, _period.to);
    if (mounted) setState(() => _items = items);
  }

  Future<void> _edit([Expense? e]) async {
    final cats = _items.map((x) => x.category ?? '').where((c) => c.isNotEmpty).toSet().toList();
    if (await editExpense(context, e ?? Expense(date: DateTime.now(), amount: 0), categories: cats)) _load();
  }

  @override
  Widget build(BuildContext context) {
    final total = _items.fold<double>(0, (a, e) => a + e.amount);
    return Scaffold(
      appBar: BlueBar(title: Text(tr('expenses'))),
      floatingActionButton: FloatingActionButton(onPressed: () => _edit(), child: const Icon(Icons.add_rounded)),
      body: Column(children: [
        PeriodBar(
          value: _period,
          onChanged: (p) {
            setState(() => _period = p);
            _load();
          },
        ),
        ListTile(
          dense: true,
          title: Text(tr('total')),
          trailing: Text(app.money(total), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ),
        const Divider(height: 1),
        Expanded(
          child: _items.isEmpty
              ? const Empty(icon: Icons.payments_rounded)
              : ListView.separated(
                  padding: const EdgeInsets.only(bottom: 80),
                  itemCount: _items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final e = _items[i];
                    return ListTile(
                      title: Text((e.category ?? '').isEmpty ? '-' : e.category!),
                      subtitle: Text([
                        app.date(e.date),
                        if (e.projectName != null) e.projectName!,
                        if ((e.note ?? '').isNotEmpty) e.note!,
                      ].join(' • ')),
                      trailing: Text(app.money(e.amount), style: const TextStyle(fontWeight: FontWeight.bold)),
                      onTap: () => _edit(e),
                    );
                  },
                ),
        ),
      ]),
    );
  }
}
