import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../receipt.dart';
import '../send.dart';
import '../widgets.dart';
import '../zatca/service.dart';

class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});

  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  Period _period = Period.today();
  List<Sale> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await Db.sales(_period.from, _period.to);
    if (mounted) setState(() => _items = items);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final total = _items.where((s) => !s.voided).fold<double>(0, (a, s) => a + s.total);
    return Scaffold(
      appBar: BlueBar(title: Text(tr('invoices'))),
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
          title: Text('${tr('invoices_count')}: ${_items.where((s) => !s.voided).length}'),
          trailing: Text(app.money(total), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
        ),
        const Divider(height: 1),
        Expanded(
          child: _items.isEmpty
              ? const Empty(icon: Icons.receipt_long_rounded)
              : ListView.separated(
                  itemCount: _items.length,
                  separatorBuilder: (_, __) => const Divider(height: 1),
                  itemBuilder: (_, i) {
                    final s = _items[i];
                    return ListTile(
                      leading: CircleAvatar(child: Text('${s.id}', style: const TextStyle(fontSize: 12))),
                      title: Text(s.partyName ?? tr('walk_in')),
                      subtitle: Text([
                        app.dateTime(s.date),
                        tr(s.method),
                        if (s.projectName != null) s.projectName!,
                        if (app.multiEngineer && s.staffName != null) s.staffName!,
                      ].join(' • ')),
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(app.money(s.total),
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                decoration: s.voided ? TextDecoration.lineThrough : null,
                              )),
                          if (s.voided)
                            Text(tr('voided'), style: TextStyle(color: cs.error, fontSize: 12))
                          else if (s.due > 0.004)
                            Text('${tr('due')}: ${app.money(s.due)}', style: TextStyle(color: cs.error, fontSize: 12)),
                        ],
                      ),
                      onTap: () async {
                        await Navigator.push(context, MaterialPageRoute(builder: (_) => InvoiceScreen(id: s.id!)));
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

class InvoiceScreen extends StatefulWidget {
  const InvoiceScreen({super.key, required this.id, this.change = 0, this.justSold = false});
  final int id;
  final double change;
  final bool justSold;

  @override
  State<InvoiceScreen> createState() => _InvoiceScreenState();
}

class _InvoiceScreenState extends State<InvoiceScreen> {
  Sale? _s;
  List<Map<String, Object?>> _docs = [];
  bool _sending = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    Zatca.changes.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    Zatca.changes.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    // Reloads can overlap (a background ZATCA send), so print only once.
    final first = !_loaded;
    _loaded = true;
    final s = await Db.sale(widget.id);
    final docs = <Map<String, Object?>>[];
    for (final t in ['388', '381']) {
      final d = await Db.zatcaDoc(widget.id, t);
      if (d != null) docs.add(d);
    }
    if (mounted) {
      setState(() {
        _s = s;
        _docs = docs;
      });
    }
    if (first && s != null && widget.justSold && app.autoPrint) printReceipt(s, direct: true);
  }

  Future<void> _void() async {
    if (!await confirm(context, tr('void_confirm'))) return;
    await Db.voidSale(widget.id);
    // A signed invoice is cancelled with a credit note, never deleted.
    final s = await Db.sale(widget.id);
    if (s != null && _docs.any((d) => d['type'] == '388')) {
      try {
        await Zatca.sign(s, type: '381');
      } catch (e) {
        if (mounted) toast(context, 'ZATCA: $e');
      }
    }
    _load();
  }

  Future<void> _release() async {
    final s = _s!;
    if (!await confirm(context, tr('release_confirm').replaceAll('{amount}', app.money(s.retention)))) return;
    await Db.releaseRetention(widget.id);
    if (mounted) toast(context, tr('retention_released'));
    _load();
  }

  Future<void> _send(Map<String, Object?> d) async {
    setState(() => _sending = true);
    final st = await Zatca.send(d['id'] as int);
    if (!mounted) return;
    setState(() => _sending = false);
    toast(context, tr('zatca_$st'));
    _load();
  }

  Widget _zatcaCard(Map<String, Object?> d) {
    final st = d['status'] as String;
    final color = switch (st) {
      'reported' => Colors.green.shade700,
      'rejected' => Theme.of(context).colorScheme.error,
      _ => Colors.orange.shade800,
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(st == 'reported' ? Icons.verified_rounded : Icons.cloud_upload_rounded, color: color),
            const SizedBox(width: 8),
            Expanded(
              child: Text('${tr(d['type'] == '381' ? 'credit_note' : 'zatca_invoice')} • ${tr('zatca_$st')}',
                  style: TextStyle(fontWeight: FontWeight.bold, color: color)),
            ),
          ]),
          if ((d['message'] as String? ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(d['message'] as String, style: const TextStyle(fontSize: 12)),
            ),
          if (st != 'reported') ...[
            const SizedBox(height: 8),
            FilledButton.tonalIcon(
              onPressed: _sending ? null : () => _send(d),
              icon: _sending
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.send_rounded),
              label: Text(tr('zatca_send')),
            ),
          ],
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: BlueBar(
        title: Text('${tr('invoice')} #${widget.id}'),
        actions: [
          if (s != null && !s.voided)
            PopupMenuButton<String>(
              onSelected: (_) => _void(),
              itemBuilder: (_) => [PopupMenuItem(value: 'void', child: Text(tr('void')))],
            ),
        ],
      ),
      body: s == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              if (widget.justSold) ...[
                Icon(Icons.check_circle_rounded, size: 64, color: Colors.green.shade700),
                Text(tr('sale_saved'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge),
                if (widget.change > 0.004)
                  Text('${tr('change')}: ${app.money(widget.change)}',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.green.shade800)),
                const SizedBox(height: 12),
              ],
              if (s.voided)
                Card(
                  color: cs.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(tr('voided'), textAlign: TextAlign.center, style: TextStyle(color: cs.onErrorContainer)),
                  ),
                ),
              KV(tr('date'), app.dateTime(s.date)),
              KV(tr('customer'), s.partyName ?? tr('walk_in')),
              if (s.projectName != null) KV(tr('project'), s.projectName!),
              if (s.staffName != null) KV(tr('engineer'), s.staffName!),
              KV(tr('method'), tr(s.method)),
              if ((s.note ?? '').isNotEmpty) KV(tr('note'), s.note!),
              const Divider(),
              for (final it in s.items)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(it.name),
                  subtitle: Text('${app.number(it.qty)} × ${app.money(it.price)}'
                      '${it.staffName == null || !app.multiEngineer ? '' : '  ·  ${it.staffName}'}'),
                  trailing: Text(app.money(it.total)),
                ),
              const Divider(),
              KV(tr('subtotal'), app.money(s.subtotal)),
              if (s.discount > 0) KV(tr('discount'), '- ${app.money(s.discount)}'),
              if (s.service > 0) KV(tr('service'), app.money(s.service)),
              if (s.tax > 0) KV(tr('tax'), app.money(s.tax)),
              KV(tr('total'), app.money(s.total), bold: true),
              if (s.retention > 0)
                KV(tr(s.retentionReleased ? 'retention_released' : 'retention_held'), app.money(s.retention)),
              KV(tr('paid'), app.money(s.paid)),
              if (s.due > 0.004) KV(tr('due'), app.money(s.due), bold: true, color: cs.error),
              if (!s.voided && s.heldRetention > 0) ...[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _release,
                  icon: const Icon(Icons.lock_open_rounded),
                  label: Text(tr('release_retention')),
                ),
              ],
              for (final d in _docs) ...[const SizedBox(height: 12), _zatcaCard(d)],
              const SizedBox(height: 20),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                      onPressed: () => _print(s), icon: const Icon(Icons.print_rounded), label: Text(tr('print'))),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                      onPressed: () => showSendSheet(context, s), icon: const Icon(Icons.send_rounded), label: Text(tr('send'))),
                ),
              ]),
              if (widget.justSold) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => Navigator.pop(context),
                  style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
                  icon: const Icon(Icons.done_all_rounded),
                  label: Text(tr('done')),
                ),
              ],
            ]),
    );
  }

  /// Roll printers get a choice of the receipt or the full A4 invoice.
  Future<void> _print(Sale s) async {
    if (app.paperSize == 'a4') return printInvoiceA4(s);
    final a4 = await showModalBottomSheet<bool>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.receipt_long_rounded),
            title: Text(tr('print_receipt')),
            onTap: () => Navigator.pop(ctx, false),
          ),
          ListTile(
            leading: const Icon(Icons.description_rounded),
            title: Text(tr('print_a4')),
            onTap: () => Navigator.pop(ctx, true),
          ),
        ]),
      ),
    );
    if (a4 == null) return;
    a4 ? await printInvoiceA4(s) : await printReceipt(s);
  }
}
