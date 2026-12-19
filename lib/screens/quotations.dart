import 'package:flutter/material.dart';

import '../app_state.dart';
import '../construction.dart';
import '../db.dart';
import '../models.dart';
import '../print_docs.dart';
import '../send.dart';
import '../widgets.dart';
import 'clients.dart';
import 'pickers.dart';
import 'projects.dart';
import 'sell.dart';
import 'work_items.dart';

/// A word in the language quotations are printed in.
String pt(String key) => app.tIn(app.printLang, key);

/// A quotation's totals: (subtotal, discount, tax, total) under the tax mode.
(double, double, double, double) quoteTotals(Quotation q) {
  final sub = r2(q.subtotal);
  final dis = r2(q.discount.clamp(0, sub).toDouble());
  final (tax, total) = app.applyTax(sub - dis);
  return (sub, dis, tax, total);
}

/// Add or change one line of a bill of quantities. Returns null when cancelled.
Future<QuoteItem?> editQuoteItem(BuildContext context, [QuoteItem? item]) {
  return Navigator.push<QuoteItem>(context, MaterialPageRoute(builder: (_) => _QuoteItemForm(item: item)));
}

class _QuoteItemForm extends StatefulWidget {
  const _QuoteItemForm({this.item});
  final QuoteItem? item;

  @override
  State<_QuoteItemForm> createState() => _QuoteItemFormState();
}

class _QuoteItemFormState extends State<_QuoteItemForm> {
  late final _desc = TextEditingController(text: widget.item?.description ?? '');
  late final _unit = TextEditingController(text: widget.item?.unit ?? '');
  late final _qty = TextEditingController(text: widget.item == null ? '1' : app.number(widget.item!.qty));
  late final _rate = TextEditingController(text: numText(widget.item?.rate ?? 0));
  late final _note = TextEditingController(text: widget.item?.note ?? '');
  final _focus = FocusNode();
  List<WorkItem> _book = [];

  @override
  void initState() {
    super.initState();
    Db.workItems().then((d) {
      if (mounted) setState(() => _book = d);
    });
  }

  void _use(WorkItem w) {
    setState(() {
      _desc.text = w.name;
      if ((w.unit ?? '').isNotEmpty) _unit.text = w.unit!;
      if (w.rate > 0) _rate.text = app.number(w.rate);
      if ((w.description ?? '').isNotEmpty) _note.text = w.description!;
    });
  }

  void _save() {
    if (_desc.text.trim().isEmpty) {
      toast(context, tr('description_required'));
      return;
    }
    String? o(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    Navigator.pop(
      context,
      QuoteItem(
        description: _desc.text.trim(),
        unit: o(_unit),
        qty: parseNum(_qty.text) ?? 1,
        rate: parseNum(_rate.text) ?? 0,
        note: o(_note),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = (parseNum(_qty.text) ?? 0) * (parseNum(_rate.text) ?? 0);
    return Scaffold(
      appBar: BlueBar(
        title: Text(widget.item == null ? tr('add_line') : widget.item!.description),
        actions: [IconButton(onPressed: _save, icon: const Icon(Icons.check_rounded))],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Autocomplete<WorkItem>(
          textEditingController: _desc,
          focusNode: _focus,
          displayStringForOption: (w) => w.name,
          optionsBuilder: (v) {
            final q = v.text.trim().toLowerCase();
            if (q.isEmpty) return _book.take(30);
            return _book.where((w) => w.name.toLowerCase().contains(q)).take(30);
          },
          onSelected: _use,
          fieldViewBuilder: (context, controller, focus, onSubmit) => TextField(
            controller: controller,
            focusNode: focus,
            autofocus: widget.item == null,
            maxLines: 3,
            minLines: 1,
            decoration: InputDecoration(
              labelText: tr('description'),
              prefixIcon: const Icon(Icons.construction_rounded),
              suffixIcon: IconButton(
                tooltip: tr('rate_book'),
                icon: const Icon(Icons.menu_book_rounded),
                onPressed: () async {
                  final w = await Navigator.push<WorkItem>(
                      context, MaterialPageRoute(builder: (_) => const WorkItemsScreen(pick: true)));
                  if (w != null) _use(w);
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: NumField(controller: _qty, label: tr('qty'), onChanged: (_) => setState(() {}))),
          const SizedBox(width: 8),
          Expanded(child: TextField(controller: _unit, decoration: InputDecoration(labelText: tr('unit')))),
        ]),
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 12),
          child: Wrap(spacing: 6, runSpacing: 6, children: [
            for (final u in units)
              ActionChip(
                label: Text(pt(u)),
                visualDensity: VisualDensity.compact,
                onPressed: () => setState(() => _unit.text = pt(u)),
              ),
          ]),
        ),
        NumField(controller: _rate, label: '${tr('rate')} (${app.currency})', onChanged: (_) => setState(() {})),
        const SizedBox(height: 12),
        TextField(controller: _note, maxLines: 2, decoration: InputDecoration(labelText: tr('specification'))),
        const SizedBox(height: 12),
        KV(tr('total'), app.money(total), bold: true),
        const SizedBox(height: 8),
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

/// The lines of a bill of quantities with add, edit and remove.
class QuoteItemsEditor extends StatefulWidget {
  const QuoteItemsEditor({super.key, required this.items, required this.onChanged});
  final List<QuoteItem> items;
  final VoidCallback onChanged;

  @override
  State<QuoteItemsEditor> createState() => _QuoteItemsEditorState();
}

class _QuoteItemsEditorState extends State<QuoteItemsEditor> {
  List<QuoteItem> get items => widget.items;

  void _changed() {
    setState(() {});
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (items.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Text(tr('no_lines'), style: TextStyle(color: cs.outline)),
        ),
      for (var i = 0; i < items.length; i++)
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: CircleAvatar(radius: 14, child: Text('${i + 1}', style: const TextStyle(fontSize: 12))),
          title: Text(items[i].description, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text('${app.number(items[i].qty)} ${items[i].unit ?? ''} × ${app.money(items[i].rate)}'
              ' = ${app.money(items[i].total)}'),
          onTap: () async {
            final it = await editQuoteItem(context, items[i]);
            if (it != null) {
              items[i] = it;
              _changed();
            }
          },
          trailing: IconButton(
            icon: const Icon(Icons.remove_circle_outline_rounded),
            onPressed: () {
              items.removeAt(i);
              _changed();
            },
          ),
        ),
      Wrap(spacing: 8, children: [
        FilledButton.tonalIcon(
          onPressed: () async {
            final it = await editQuoteItem(context);
            if (it != null) {
              items.add(it);
              _changed();
            }
          },
          icon: const Icon(Icons.add_rounded),
          label: Text(tr('add_line')),
        ),
        TextButton.icon(
          onPressed: () async {
            final w = await Navigator.push<WorkItem>(
                context, MaterialPageRoute(builder: (_) => const WorkItemsScreen(pick: true)));
            if (w == null || !context.mounted) return;
            // Ask only the quantity: the rest comes from the rate book.
            final c = TextEditingController(text: '1');
            final q = await showDialog<double>(
              context: context,
              builder: (ctx) => AlertDialog(
                title: Text(w.name),
                content: NumField(controller: c, label: '${tr('qty')} (${w.unit ?? tr('unit')})', autofocus: true),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
                  FilledButton(onPressed: () => Navigator.pop(ctx, parseNum(c.text)), child: Text(tr('ok'))),
                ],
              ),
            );
            if (q == null || q <= 0) return;
            items.add(w.toItem()..qty = q);
            _changed();
          },
          icon: const Icon(Icons.menu_book_rounded),
          label: Text(tr('from_rate_book')),
        ),
      ]),
    ]);
  }
}

/// The quotation's lines as invoice lines, with their quantities.
List<(Product, double)> quoteLines(Quotation q) => [
      for (final it in q.items)
        (Product(name: it.description, price: it.rate, unit: it.unit, trackStock: false), it.qty),
    ];

/// Print, share, send or invoice a quotation, or change its status.
Future<void> quotationActions(BuildContext context, Quotation q, {VoidCallback? onChanged}) async {
  final bytes = await quotationPdf(q);
  if (!context.mounted) return;
  final name = 'quotation-${q.id ?? ''}';
  final client = await Db.party(q.partyId);
  if (!context.mounted) return;
  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (ctx) {
      void run(Future<void> Function() f) {
        Navigator.pop(ctx);
        f();
      }

      return SafeArea(
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
              leading: const Icon(Icons.print_rounded),
              title: Text(tr('print_a4')),
              onTap: () => run(() => printPdf(bytes, name, title: tr('quotation'))),
            ),
            ListTile(
              leading: const Icon(Icons.share_rounded),
              title: Text(tr('send_pdf')),
              subtitle: Text(tr('send_pdf_hint')),
              onTap: () => run(() => sharePdf(bytes, name)),
            ),
            if ((client?.phone ?? '').isNotEmpty)
              ListTile(
                leading: const Icon(Icons.chat_rounded, color: Color(0xFF25D366)),
                title: Text(tr('whatsapp_quote')),
                subtitle: Text(client!.phone!),
                onTap: () => run(() async {
                  await whatsapp(client.phone!, quoteText(q));
                  if (q.status == 'draft' && q.id != null) {
                    await Db.setQuotationStatus(q.id!, 'sent');
                    onChanged?.call();
                  }
                }),
              ),
            const Divider(height: 1),
            for (final s in Quotation.statuses)
              if (s != q.status && q.id != null)
                ListTile(
                  leading: Icon(quoteStatusIcons[s]),
                  title: Text('${tr('mark_as')} ${tr('qs_$s')}'),
                  onTap: () => run(() async {
                    await Db.setQuotationStatus(q.id!, s);
                    onChanged?.call();
                  }),
                ),
            const Divider(height: 1),
            if (q.projectId == null)
              ListTile(
                leading: const Icon(Icons.add_business_rounded),
                title: Text(tr('start_project_from_quote')),
                onTap: () => run(() async {
                  final (_, dis, _, _) = quoteTotals(q);
                  final p = await Navigator.push<Project>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ProjectForm(
                        project: Project(
                          name: q.title ?? '',
                          partyId: q.partyId,
                          partyName: q.partyName,
                          managerId: q.staffId,
                          managerName: q.staffName,
                          contractValue: r2(q.subtotal - dis),
                        ),
                      ),
                    ),
                  );
                  if (p?.id != null && q.id != null) {
                    q
                      ..projectId = p!.id
                      ..status = 'accepted';
                    await Db.saveQuotation(q);
                    onChanged?.call();
                  }
                }),
              ),
            ListTile(
              leading: const Icon(Icons.receipt_long_rounded),
              title: Text(tr('invoice_quote')),
              subtitle: Text(tr('invoice_quote_hint')),
              onTap: () => run(() async {
                final project = await Db.project(q.projectId);
                if (!context.mounted) return;
                await Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SellScreen(customer: client, project: project, lines: quoteLines(q)),
                  ),
                );
                onChanged?.call();
              }),
            ),
          ]),
        ),
      );
    },
  );
}

const quoteStatusIcons = {
  'draft': Icons.edit_note_rounded,
  'sent': Icons.send_rounded,
  'accepted': Icons.thumb_up_alt_rounded,
  'rejected': Icons.thumb_down_alt_rounded,
};

/// The quotation as plain text, for a WhatsApp message.
String quoteText(Quotation q) {
  final (_, dis, tax, total) = quoteTotals(q);
  final b = StringBuffer()
    ..writeln(app.storeName.isEmpty ? tr('app') : app.storeName)
    ..writeln('${pt('quotation')} #${q.id ?? ''} - ${app.date(q.date)}')
    ..writeln(q.partyName ?? '');
  if ((q.title ?? '').isNotEmpty) b.writeln(q.title);
  b.writeln();
  for (var i = 0; i < q.items.length; i++) {
    final it = q.items[i];
    b.writeln('${i + 1}. ${it.description}: ${app.number(it.qty)} ${it.unit ?? ''} × ${app.money(it.rate)} = ${app.money(it.total)}');
  }
  b.writeln();
  if (dis > 0) b.writeln('${pt('discount')}: ${app.money(dis)}');
  if (tax > 0) b.writeln('${pt('tax')}: ${app.money(tax)}');
  b
    ..writeln('${pt('total')}: ${app.money(total)}')
    ..writeln('${pt('valid_until')}: ${app.date(q.validUntil)}');
  return b.toString().trim();
}

/// A quotation for a client, new or opened from a list.
class QuotationScreen extends StatefulWidget {
  const QuotationScreen({super.key, this.client, this.project, this.id});
  final Party? client;
  final Project? project;
  final int? id;

  @override
  State<QuotationScreen> createState() => _QuotationScreenState();
}

class _QuotationScreenState extends State<QuotationScreen> {
  Quotation? _q;
  final _title = TextEditingController();
  final _note = TextEditingController();
  final _discount = TextEditingController();
  final _valid = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    Quotation q;
    if (widget.id != null) {
      q = (await Db.quotation(widget.id!))!;
    } else {
      final pr = widget.project;
      var c = widget.client;
      if (c == null && pr?.partyId != null) c = await Db.party(pr!.partyId!);
      if (c == null && mounted) c = await pickClient(context);
      if (c == null || c.id == null) {
        if (mounted) Navigator.pop(context);
        return;
      }
      final eng = pr?.managerId != null ? await Db.staffMember(pr!.managerId) : await defaultEngineer();
      q = Quotation(
        date: DateTime.now(),
        partyId: c.id!,
        partyName: c.name,
        projectId: pr?.id,
        projectName: pr?.name,
        staffId: eng?.id,
        staffName: eng?.name,
        title: pr?.name,
        validDays: app.quoteValidity,
        note: app.quoteTerms.isEmpty ? null : app.quoteTerms,
      );
    }
    if (!mounted) return;
    setState(() {
      _q = q;
      _title.text = q.title ?? '';
      _note.text = q.note ?? '';
      _discount.text = numText(q.discount);
      _valid.text = '${q.validDays}';
    });
  }

  void _collect() {
    _q!
      ..title = _title.text
      ..note = _note.text
      ..discount = (parseNum(_discount.text) ?? 0).clamp(0, double.infinity).toDouble()
      ..validDays = (parseNum(_valid.text) ?? 30).round().clamp(1, 365).toInt();
  }

  Future<bool> _save() async {
    final q = _q!;
    if (q.items.isEmpty) {
      toast(context, tr('no_lines'));
      return false;
    }
    setState(() => _saving = true);
    _collect();
    await Db.saveQuotation(q);
    if (mounted) setState(() => _saving = false);
    return true;
  }

  Future<void> _pickProject() async {
    final q = _q!;
    final p = await pickProject(context, partyId: q.partyId, allowNone: true);
    if (p == null) return;
    setState(() {
      q.projectId = p.id;
      q.projectName = p.id == null ? null : p.name;
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = _q;
    if (q == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    _collect();
    final (sub, dis, tax, total) = quoteTotals(q);
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: BlueBar(
        title: Text(q.id == null ? tr('new_quotation') : '${tr('quotation')} #${q.id}'),
        actions: [
          IconButton(
            tooltip: tr('print'),
            icon: const Icon(Icons.print_rounded),
            onPressed: () async {
              if (!await _save()) return;
              final saved = await Db.quotation(q.id!);
              if (saved != null && context.mounted) {
                await quotationActions(context, saved, onChanged: _load);
              }
            },
          ),
          if (q.id != null)
            IconButton(
              tooltip: tr('delete'),
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () async {
                if (!await confirm(context, tr('confirm_delete'))) return;
                await Db.deleteQuotation(q.id!);
                if (context.mounted) Navigator.pop(context);
              },
            ),
        ],
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.business_rounded),
          title: Text(q.partyName ?? ''),
          subtitle: Text('${app.date(q.date)}  ·  ${tr('qs_${q.status}')}'),
          trailing: Icon(quoteStatusIcons[q.status], color: cs.primary),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.apartment_rounded),
          title: Text(q.projectName ?? tr('no_project')),
          subtitle: Text(tr('project')),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: _pickProject,
        ),
        EngineerField(
          value: q.staffId,
          onChanged: (d) => setState(() {
            q.staffId = d?.id;
            q.staffName = d?.name;
          }),
        ),
        TextField(controller: _title, decoration: InputDecoration(labelText: tr('quote_title'))),
        const SizedBox(height: 12),
        Text(tr('boq'), style: Theme.of(context).textTheme.titleMedium),
        QuoteItemsEditor(items: q.items, onChanged: () => setState(() {})),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
              child: NumField(
                  controller: _discount, label: '${tr('discount')} (${app.currency})', onChanged: (_) => setState(() {}))),
          const SizedBox(width: 8),
          SizedBox(width: 130, child: NumField(controller: _valid, label: tr('valid_days'))),
        ]),
        const SizedBox(height: 12),
        TextField(controller: _note, maxLines: 4, decoration: InputDecoration(labelText: tr('terms'))),
        const SizedBox(height: 12),
        Card(
          color: cs.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(children: [
              KV(tr('subtotal'), app.money(sub)),
              if (dis > 0) KV(tr('discount'), '- ${app.money(dis)}'),
              if (app.taxMode != TaxMode.none) KV('${tr('tax')} ${app.number(app.taxRate)}%', app.money(tax)),
              const Divider(),
              KV(tr('total'), app.money(total), bold: true),
            ]),
          ),
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _saving
              ? null
              : () async {
                  if (await _save() && context.mounted) Navigator.pop(context, true);
                },
          style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
          icon: const Icon(Icons.check_rounded),
          label: Text(tr('save')),
        ),
      ]),
    );
  }
}

/// Every quotation, searchable by client, title or line.
class QuotationsScreen extends StatefulWidget {
  const QuotationsScreen({super.key});

  @override
  State<QuotationsScreen> createState() => _QuotationsScreenState();
}

class _QuotationsScreenState extends State<QuotationsScreen> {
  Period _period = Period.year();
  final _q = TextEditingController();
  String? _status;
  List<Quotation>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items =
        await Db.quotations(from: _period.from, to: _period.to, q: _q.text.trim(), status: _status);
    if (mounted) setState(() => _items = items);
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: BlueBar(
        title: Text(tr('quotations')),
        actions: [
          IconButton(
            tooltip: tr('rate_book'),
            icon: const Icon(Icons.menu_book_rounded),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const WorkItemsScreen())),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          await Navigator.push(context, MaterialPageRoute(builder: (_) => const QuotationScreen()));
          _load();
        },
        icon: const Icon(Icons.add_rounded),
        label: Text(tr('new_quotation')),
      ),
      body: Column(children: [
        PeriodBar(
          value: _period,
          onChanged: (p) {
            setState(() => _period = p);
            _load();
          },
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          child: Row(children: [
            for (final s in <String?>[null, ...Quotation.statuses])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(
                  label: Text(s == null ? tr('all') : tr('qs_$s')),
                  selected: _status == s,
                  onSelected: (_) {
                    setState(() => _status = s);
                    _load();
                  },
                ),
              ),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: TextField(
            controller: _q,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search_quote')),
            onChanged: (_) => _load(),
          ),
        ),
        Expanded(
          child: items == null
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? const Empty(icon: Icons.request_quote_rounded)
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 96),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final q = items[i];
                        final total = quoteTotals(q).$4;
                        return ListTile(
                          leading: Icon(quoteStatusIcons[q.status]),
                          title: Text('#${q.id}  ${q.partyName ?? ''}'),
                          subtitle: Text(
                              [
                                app.date(q.date),
                                tr('qs_${q.status}'),
                                if ((q.title ?? '').isNotEmpty) q.title!,
                              ].join('  ·  '),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis),
                          trailing: Text(app.money(total), style: const TextStyle(fontWeight: FontWeight.bold)),
                          onTap: () async {
                            await Navigator.push(context, MaterialPageRoute(builder: (_) => QuotationScreen(id: q.id)));
                            _load();
                          },
                        );
                      },
                    ),
        ),
      ]),
    );
  }
}
