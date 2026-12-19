import 'package:flutter/material.dart';

import '../app_state.dart';
import '../construction.dart';
import '../db.dart';
import '../models.dart';
import '../widgets.dart';

/// The company's rate book: priced work items, so a quotation line takes
/// one tap. With [pick] the list returns the chosen item.
class WorkItemsScreen extends StatefulWidget {
  const WorkItemsScreen({super.key, this.pick = false});
  final bool pick;

  @override
  State<WorkItemsScreen> createState() => _WorkItemsScreenState();
}

class _WorkItemsScreenState extends State<WorkItemsScreen> {
  final _q = TextEditingController();
  List<WorkItem>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await Db.workItems(q: _q.text.trim());
    if (mounted) setState(() => _items = items);
  }

  Future<void> _edit([WorkItem? w]) async {
    await Navigator.push(
        context, MaterialPageRoute(builder: (_) => WorkItemForm(item: w ?? WorkItem(name: _q.text.trim()))));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    // A heading before the first item of each category.
    final heads = <int>{};
    for (var i = 0; i < (items?.length ?? 0); i++) {
      if (i == 0 || (items![i].category ?? '') != (items[i - 1].category ?? '')) heads.add(i);
    }
    return Scaffold(
      appBar: BlueBar(title: Text(tr('rate_book'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('add_work_item')),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: TextField(
            controller: _q,
            autofocus: widget.pick,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search')),
            onChanged: (_) => _load(),
          ),
        ),
        Expanded(
          child: items == null
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? Empty(icon: Icons.menu_book_rounded, message: tr('no_work_items'))
                  : ListView(padding: const EdgeInsets.only(bottom: 96), children: [
                      for (final (i, w) in items.indexed) ...[
                        if (heads.contains(i))
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                            child: Text((w.category ?? '').isEmpty ? '-' : w.category!,
                                style: TextStyle(
                                    color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.bold)),
                          ),
                        ListTile(
                          leading: const Icon(Icons.construction_rounded),
                          title: Text(w.name),
                          subtitle: Text([
                            '${app.money(w.rate)} / ${(w.unit ?? '').isEmpty ? tr('unit') : w.unit}',
                            if ((w.description ?? '').isNotEmpty) w.description!,
                          ].join('  ·  '), maxLines: 2, overflow: TextOverflow.ellipsis),
                          onTap: widget.pick ? () => Navigator.pop(context, w) : () => _edit(w),
                          trailing: widget.pick
                              ? IconButton(icon: const Icon(Icons.edit_rounded), onPressed: () => _edit(w))
                              : null,
                        ),
                        const Divider(height: 1),
                      ],
                    ]),
        ),
      ]),
    );
  }
}

class WorkItemForm extends StatefulWidget {
  const WorkItemForm({super.key, required this.item});
  final WorkItem item;

  @override
  State<WorkItemForm> createState() => _WorkItemFormState();
}

class _WorkItemFormState extends State<WorkItemForm> {
  late final w = widget.item;
  late final _name = TextEditingController(text: w.name);
  late final _unit = TextEditingController(text: w.unit ?? '');
  late final _rate = TextEditingController(text: numText(w.rate));
  late final _cat = TextEditingController(text: w.category ?? '');
  late final _desc = TextEditingController(text: w.description ?? '');

  String _p(String k) => app.tIn(app.printLang, k);

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      toast(context, tr('required'));
      return;
    }
    w
      ..name = _name.text.trim()
      ..unit = _unit.text
      ..rate = (parseNum(_rate.text) ?? 0).clamp(0, double.infinity).toDouble()
      ..category = _cat.text
      ..description = _desc.text;
    await Db.saveWorkItem(w);
    if (mounted) Navigator.pop(context, w);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: BlueBar(
        title: Text(w.id == null ? tr('add_work_item') : w.name),
        actions: [
          if (w.id != null)
            IconButton(
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                if (!await confirm(context, tr('confirm_delete'))) return;
                await Db.deleteWorkItem(w.id!);
                if (context.mounted) Navigator.pop(context);
              },
            ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        TextField(
          controller: _name,
          autofocus: w.id == null,
          decoration: InputDecoration(labelText: tr('work_item_name'), hintText: tr('work_item_hint')),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: NumField(controller: _rate, label: '${tr('rate')} (${app.currency})')),
          const SizedBox(width: 8),
          Expanded(child: TextField(controller: _unit, decoration: InputDecoration(labelText: tr('unit')))),
        ]),
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 12),
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (final u in units)
              ActionChip(
                label: Text(_p(u)),
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _unit.text = _p(u)),
              ),
          ]),
        ),
        TextField(controller: _cat, decoration: InputDecoration(labelText: tr('trade_category'))),
        const SizedBox(height: 12),
        TextField(
            controller: _desc, maxLines: 3, decoration: InputDecoration(labelText: tr('specification'))),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _save,
          style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
          icon: const Icon(Icons.check_rounded),
          label: Text(tr('save')),
        ),
      ]),
    );
  }
}
