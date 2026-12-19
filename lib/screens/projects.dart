import 'package:flutter/material.dart';

import '../app_state.dart';
import '../booking.dart';
import '../construction.dart';
import '../db.dart';
import '../models.dart';
import '../print_docs.dart';
import '../widgets.dart';
import 'appointments.dart';
import 'clients.dart';
import 'expenses.dart';
import 'inspections.dart';
import 'invoices.dart';
import 'pickers.dart';
import 'purchases.dart';
import 'quotations.dart';
import 'sell.dart';
import 'site_reports.dart';

const statusColors = {
  'planning': Color(0xFF1565C0),
  'active': Color(0xFF2E7D32),
  'on_hold': Color(0xFFEF6C00),
  'completed': Color(0xFF546E7A),
  'cancelled': Color(0xFF9E9E9E),
};

const typeIcons = {
  'residential': Icons.house_rounded,
  'commercial': Icons.storefront_rounded,
  'industrial': Icons.factory_rounded,
  'infrastructure': Icons.add_road_rounded,
  'renovation': Icons.handyman_rounded,
  'fitout': Icons.chair_rounded,
};

/// A coloured label with the project's status.
class StatusPill extends StatelessWidget {
  const StatusPill(this.status, {super.key});
  final String status;

  @override
  Widget build(BuildContext context) {
    final c = statusColors[status] ?? Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
      child: Text(tr('ps_$status'), style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }
}

/// One project in a list: name, client, status and progress.
class ProjectTile extends StatelessWidget {
  const ProjectTile({super.key, required this.project, required this.onTap, this.showClient = true});
  final Project project;
  final VoidCallback onTap;
  final bool showClient;

  @override
  Widget build(BuildContext context) {
    final p = project;
    final cs = Theme.of(context).colorScheme;
    final overdue = p.isLate();
    return ListTile(
      onTap: onTap,
      leading: CircleAvatar(
        backgroundColor: (statusColors[p.status] ?? Colors.grey).withValues(alpha: 0.15),
        child: Icon(typeIcons[p.type] ?? Icons.apartment_rounded, color: statusColors[p.status]),
      ),
      title: Text('${p.name}  ·  ${p.code}', maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          [
            if (showClient && p.partyName != null) p.partyName!,
            if ((p.location ?? '').isNotEmpty) p.location!,
            if (p.contractValue > 0) app.money(p.contractValue),
          ].join('  ·  '),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 4),
        Row(children: [
          StatusPill(p.status),
          const SizedBox(width: 8),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(value: p.progress / 100, minHeight: 6),
            ),
          ),
          const SizedBox(width: 6),
          Text('${app.number(p.progress)}%', style: const TextStyle(fontSize: 12)),
          if (overdue) ...[
            const SizedBox(width: 6),
            Tooltip(message: tr('overdue'), child: Icon(Icons.warning_amber_rounded, size: 18, color: cs.error)),
          ],
        ]),
      ]),
    );
  }
}

/// A searchable list to choose a project. With [allowNone], the first entry
/// (id == null) means "no project". Returns null when dismissed.
Future<Project?> pickProject(BuildContext context, {int? partyId, bool allowNone = false, bool openOnly = true}) {
  return showModalBottomSheet<Project>(
    context: context,
    isScrollControlled: true,
    builder: (_) => FractionallySizedBox(
      heightFactor: 0.85,
      child: _ProjectPicker(partyId: partyId, allowNone: allowNone, openOnly: openOnly),
    ),
  );
}

class _ProjectPicker extends StatefulWidget {
  const _ProjectPicker({this.partyId, required this.allowNone, required this.openOnly});
  final int? partyId;
  final bool allowNone, openOnly;

  @override
  State<_ProjectPicker> createState() => _ProjectPickerState();
}

class _ProjectPickerState extends State<_ProjectPicker> {
  final _q = TextEditingController();
  List<Project> _items = [];
  late bool _open = widget.openOnly;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await Db.projects(q: _q.text.trim(), partyId: widget.partyId, openOnly: _open, limit: 200);
    if (mounted) setState(() => _items = items);
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: Row(children: [
          Expanded(
            child: TextField(
              controller: _q,
              autofocus: true,
              decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search_project')),
              onChanged: (_) => _load(),
            ),
          ),
          const SizedBox(width: 8),
          IconButton.filledTonal(
            tooltip: tr('new_project'),
            icon: const Icon(Icons.add_business_rounded),
            onPressed: () async {
              final client = widget.partyId == null ? null : await Db.party(widget.partyId!);
              if (!context.mounted) return;
              final p = await Navigator.push<Project>(
                context,
                MaterialPageRoute(
                  builder: (_) =>
                      ProjectForm(project: Project(name: _q.text, partyId: client?.id, partyName: client?.name)),
                ),
              );
              if (p != null && context.mounted) Navigator.pop(context, p);
            },
          ),
        ]),
      ),
      SwitchListTile(
        dense: true,
        title: Text(tr('open_projects_only')),
        value: _open,
        onChanged: (v) {
          setState(() => _open = v);
          _load();
        },
      ),
      Expanded(
        child: ListView(children: [
          if (widget.allowNone)
            ListTile(
              leading: const Icon(Icons.block_rounded),
              title: Text(tr('no_project')),
              onTap: () => Navigator.pop(context, Project(name: '')),
            ),
          for (final p in _items) ProjectTile(project: p, onTap: () => Navigator.pop(context, p)),
          if (_items.isEmpty)
            Padding(padding: const EdgeInsets.all(24), child: Empty(icon: Icons.apartment_rounded, message: tr('no_projects'))),
        ]),
      ),
    ]);
  }
}

class ProjectsScreen extends StatefulWidget {
  const ProjectsScreen({super.key});

  @override
  State<ProjectsScreen> createState() => _ProjectsScreenState();
}

class _ProjectsScreenState extends State<ProjectsScreen> {
  final _q = TextEditingController();
  String? _status = 'open';
  List<Project>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await Db.projects(
      q: _q.text.trim(),
      openOnly: _status == 'open',
      status: _status == 'open' ? null : _status,
    );
    if (mounted) setState(() => _items = items);
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final value = (items ?? const <Project>[]).fold<double>(0, (a, p) => a + p.contractValue);
    return Scaffold(
      appBar: BlueBar(title: Text(tr('projects'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final p = await Navigator.push<Project>(
              context, MaterialPageRoute(builder: (_) => ProjectForm(project: Project(name: ''))));
          if (p != null && context.mounted) {
            await Navigator.push(context, MaterialPageRoute(builder: (_) => ProjectScreen(id: p.id!)));
          }
          _load();
        },
        icon: const Icon(Icons.add_business_rounded),
        label: Text(tr('new_project')),
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 0),
          child: TextField(
            controller: _q,
            decoration: InputDecoration(prefixIcon: const Icon(Icons.search_rounded), hintText: tr('search_project')),
            onChanged: (_) => _load(),
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(children: [
            for (final s in <String?>['open', null, ...Project.statuses])
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ChoiceChip(
                  label: Text(s == null ? tr('all') : (s == 'open' ? tr('open_projects') : tr('ps_$s'))),
                  selected: _status == s,
                  onSelected: (_) {
                    setState(() => _status = s);
                    _load();
                  },
                ),
              ),
          ]),
        ),
        if (value > 0)
          ListTile(
            dense: true,
            title: Text('${tr('projects')}: ${items?.length ?? 0}'),
            trailing: Text(app.money(value), style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ),
        Expanded(
          child: items == null
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? Empty(icon: Icons.apartment_rounded, message: tr('no_projects'))
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 96),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) => ProjectTile(
                        project: items[i],
                        onTap: () async {
                          await Navigator.push(
                              context, MaterialPageRoute(builder: (_) => ProjectScreen(id: items[i].id!)));
                          _load();
                        },
                      ),
                    ),
        ),
      ]),
    );
  }
}

/// Add or edit a project. Returns the saved project.
class ProjectForm extends StatefulWidget {
  const ProjectForm({super.key, required this.project});
  final Project project;

  @override
  State<ProjectForm> createState() => _ProjectFormState();
}

class _ProjectFormState extends State<ProjectForm> {
  final _form = GlobalKey<FormState>();
  late final p = widget.project;
  late final _name = TextEditingController(text: p.name);
  late final _code = TextEditingController(text: p.code);
  late final _location = TextEditingController(text: p.location ?? '');
  late final _value = TextEditingController(text: numText(p.contractValue));
  late final _progress = TextEditingController(text: numText(p.progress));
  late final _permit = TextEditingController(text: p.permitNo ?? '');
  late final _note = TextEditingController(text: p.note ?? '');
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    if (p.id == null && _code.text.isEmpty) {
      Db.nextProjectCode().then((c) {
        if (mounted && _code.text.isEmpty) setState(() => _code.text = c);
      });
    }
    if (p.id == null && p.managerId == null) {
      defaultEngineer().then((e) {
        if (mounted && e != null && p.managerId == null) {
          setState(() {
            p.managerId = e.id;
            p.managerName = e.name;
          });
        }
      });
    }
  }

  Future<void> _pickClient() async {
    final c = await pickClient(context);
    if (c == null || c.id == null) return;
    setState(() {
      p.partyId = c.id;
      p.partyName = c.name;
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate() || _saving) return;
    if (p.partyId == null) {
      toast(context, tr('choose_client'));
      return;
    }
    if (p.start != null && p.end != null && p.end!.isBefore(p.start!)) {
      toast(context, tr('end_before_start'));
      return;
    }
    setState(() => _saving = true);
    p
      ..name = _name.text.trim()
      ..code = _code.text.trim()
      ..location = _location.text
      ..contractValue = (parseNum(_value.text) ?? 0).clamp(0, double.infinity).toDouble()
      ..progress = (parseNum(_progress.text) ?? 0).clamp(0, 100).toDouble()
      ..permitNo = _permit.text
      ..note = _note.text;
    await Db.saveProject(p);
    if (mounted) Navigator.pop(context, p);
  }

  @override
  Widget build(BuildContext context) {
    const gap = SizedBox(height: 12);
    return Scaffold(
      appBar: BlueBar(
        title: Text(p.id == null ? tr('new_project') : p.name),
        actions: [IconButton(onPressed: _saving ? null : _save, icon: const Icon(Icons.check_rounded))],
      ),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          TextFormField(
            controller: _name,
            autofocus: p.id == null && p.name.isEmpty,
            decoration: InputDecoration(labelText: tr('project_name'), prefixIcon: const Icon(Icons.apartment_rounded)),
            validator: (v) => (v ?? '').trim().isEmpty ? tr('required') : null,
          ),
          gap,
          ListTile(
            contentPadding: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
                side: BorderSide(color: Theme.of(context).colorScheme.outline), borderRadius: BorderRadius.circular(4)),
            leading: const Padding(padding: EdgeInsets.only(left: 12, right: 12), child: Icon(Icons.business_rounded)),
            title: Text(p.partyName ?? tr('choose_client')),
            subtitle: Text(tr('client')),
            trailing: const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Icon(Icons.chevron_right_rounded)),
            onTap: _pickClient,
          ),
          gap,
          Row(children: [
            SizedBox(
              width: 130,
              child: TextFormField(controller: _code, decoration: InputDecoration(labelText: tr('project_code'))),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: TextFormField(
                controller: _location,
                decoration: InputDecoration(labelText: tr('location'), prefixIcon: const Icon(Icons.place_rounded)),
              ),
            ),
          ]),
          gap,
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: p.type,
                isExpanded: true,
                decoration: InputDecoration(labelText: tr('project_type')),
                items: [for (final t in Project.types) DropdownMenuItem(value: t, child: Text(tr('pt_$t')))],
                onChanged: (v) => setState(() => p.type = v ?? p.type),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: p.status,
                isExpanded: true,
                decoration: InputDecoration(labelText: tr('status')),
                items: [for (final s in Project.statuses) DropdownMenuItem(value: s, child: Text(tr('ps_$s')))],
                onChanged: (v) => setState(() => p.status = v ?? p.status),
              ),
            ),
          ]),
          gap,
          EngineerField(
            value: p.managerId,
            onChanged: (e) => setState(() {
              p.managerId = e?.id;
              p.managerName = e?.name;
            }),
          ),
          Row(children: [
            Expanded(
              child: DateField(
                label: tr('start_date'),
                value: p.start,
                first: DateTime(2000),
                onChanged: (d) => setState(() => p.start = d),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: DateField(
                label: tr('end_date'),
                value: p.end,
                icon: Icons.flag_rounded,
                first: DateTime(2000),
                last: DateTime(DateTime.now().year + 15),
                onChanged: (d) => setState(() => p.end = d),
              ),
            ),
          ]),
          gap,
          Row(children: [
            Expanded(child: NumField(controller: _value, label: '${tr('contract_value')} (${app.currency})')),
            const SizedBox(width: 8),
            SizedBox(width: 120, child: NumField(controller: _progress, label: '${tr('progress')} %')),
          ]),
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(tr('contract_value_hint'),
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.outline)),
          ),
          gap,
          TextFormField(controller: _permit, decoration: InputDecoration(labelText: tr('permit_no'))),
          gap,
          TextFormField(controller: _note, maxLines: 3, decoration: InputDecoration(labelText: tr('scope_note'))),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: _saving ? null : _save,
            style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
            icon: const Icon(Icons.check_rounded),
            label: Text(tr('save')),
          ),
        ]),
      ),
    );
  }
}

/// Asks what share of the contract to bill, and opens a new invoice with
/// that progress payment as its line.
Future<void> billProgress(BuildContext context, Project p, ProjectMoney m) async {
  final client = p.partyId == null ? null : await Db.party(p.partyId!);
  if (!context.mounted) return;
  if (p.contractValue <= 0) {
    await Navigator.push(context,
        MaterialPageRoute(builder: (_) => SellScreen(customer: client, project: p)));
    return;
  }
  final billedPct = m.invoiced / p.contractValue * 100;
  final suggested = (p.progress - billedPct).clamp(0, 100).toDouble();
  final c = TextEditingController(text: app.number((suggested * 100).roundToDouble() / 100));
  final pct = await showDialog<double>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(tr('bill_progress')),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        KV(tr('contract_value'), app.money(p.contractValue)),
        KV(tr('invoiced'), '${app.money(m.invoiced)} (${app.number((billedPct * 10).roundToDouble() / 10)}%)'),
        KV(tr('progress'), '${app.number(p.progress)}%'),
        const SizedBox(height: 12),
        NumField(controller: c, label: tr('bill_pct'), autofocus: true),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('cancel'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, parseNum(c.text)), child: Text(tr('ok'))),
      ],
    ),
  );
  if (pct == null || pct <= 0 || !context.mounted) return;
  // The contract value is before VAT; prices that include VAT get it added.
  var amount = p.contractValue * pct / 100;
  if (app.taxMode == TaxMode.inclusive) amount = amount * (100 + app.taxRate) / 100;
  final line = Product(
    name: '${tr('progress_payment')} ${app.number(pct)}% - ${p.name}',
    price: r2(amount),
    trackStock: false,
  );
  await Navigator.push(
      context, MaterialPageRoute(builder: (_) => SellScreen(customer: client, project: p, lines: [(line, 1.0)])));
}

/// A project's file: progress, money, and its site reports, tests,
/// quotations, invoices, costs and bookings.
class ProjectScreen extends StatefulWidget {
  const ProjectScreen({super.key, required this.id});
  final int id;

  @override
  State<ProjectScreen> createState() => _ProjectScreenState();
}

class _ProjectScreenState extends State<ProjectScreen> {
  Project? _p;
  ProjectMoney? _m;
  List<SiteReport> _reports = [];
  List<Inspection> _tests = [];
  List<Quotation> _quotes = [];
  List<Sale> _sales = [];
  List<Purchase> _purchases = [];
  List<Expense> _expenses = [];
  List<Appointment> _appts = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await Db.project(widget.id);
    if (p == null) {
      if (mounted) Navigator.pop(context);
      return;
    }
    final m = await Db.projectMoney(p.id!);
    final reports = await Db.siteReports(projectId: p.id);
    final tests = await Db.inspections(projectId: p.id);
    final quotes = await Db.quotations(projectId: p.id);
    final sales = await Db.projectSales(p.id!);
    final purchases = await Db.projectPurchases(p.id!);
    final expenses = await Db.projectExpenses(p.id!);
    final appts = await Db.projectAppointments(p.id!);
    if (!mounted) return;
    setState(() {
      _p = p;
      _m = m;
      _reports = reports;
      _tests = tests;
      _quotes = quotes;
      _sales = sales;
      _purchases = purchases;
      _expenses = expenses;
      _appts = appts;
    });
  }

  Future<void> _go(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    _load();
  }

  Future<void> _delete() async {
    if (!await confirm(context, tr('delete_project_confirm'))) return;
    final ok = await Db.deleteProject(widget.id);
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
    } else {
      toast(context, tr('cannot_delete_project'));
    }
  }

  Future<void> _setStatus(String s) async {
    final p = _p!;
    p.status = s;
    if (s == 'completed') p.progress = 100;
    await Db.saveProject(p);
    _load();
  }

  Future<void> _release() async {
    final m = _m!;
    if (!await confirm(context, tr('release_confirm').replaceAll('{amount}', app.money(m.retention)))) return;
    final amount = await Db.releaseProjectRetention(widget.id);
    if (mounted) toast(context, '${tr('retention_released')}: ${app.money(amount)}');
    _load();
  }

  Widget _action(IconData icon, String label, VoidCallback onTap) => ActionChip(
        avatar: Icon(icon, size: 18),
        label: Text(label),
        onPressed: onTap,
      );

  Widget _overview(Project p, ProjectMoney m) {
    final cs = Theme.of(context).colorScheme;
    final planned = plannedProgress(p.start, p.end);
    final left = daysLeft(p.end);
    final behind = planned != null && p.open && p.progress + 5 < planned;
    return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 32), children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              IconBadge(typeIcons[p.type] ?? Icons.apartment_rounded, statusColors[p.status] ?? Colors.grey, size: 44),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(p.name, style: Theme.of(context).textTheme.titleLarge),
                  Text([p.code, tr('pt_${p.type}'), if ((p.location ?? '').isNotEmpty) p.location!].join('  ·  ')),
                ]),
              ),
              PopupMenuButton<String>(
                tooltip: tr('status'),
                onSelected: _setStatus,
                itemBuilder: (_) => [
                  for (final s in Project.statuses)
                    if (s != p.status) PopupMenuItem(value: s, child: Text(tr('ps_$s'))),
                ],
                child: StatusPill(p.status),
              ),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Expanded(
                child: Text('${tr('progress')}: ${app.number(p.progress)}%',
                    style: const TextStyle(fontWeight: FontWeight.bold)),
              ),
              if (planned != null)
                Flexible(
                  child: Text('${tr('planned')}: ${app.number(planned.roundToDouble())}%',
                      textAlign: TextAlign.end, style: TextStyle(color: behind ? cs.error : cs.outline)),
                ),
            ]),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(value: p.progress / 100, minHeight: 10),
            ),
            const SizedBox(height: 8),
            Wrap(spacing: 16, runSpacing: 4, children: [
              if (p.partyName != null)
                InkWell(
                  onTap: () => _go(ClientScreen(id: p.partyId!)),
                  child: Text('${tr('client')}: ${p.partyName}', style: TextStyle(color: cs.primary)),
                ),
              if (p.managerName != null) Text('${tr('engineer')}: ${p.managerName}'),
              if (p.start != null) Text('${tr('start_date')}: ${app.date(p.start!)}'),
              if (p.end != null) Text('${tr('end_date')}: ${app.date(p.end!)}'),
              if (left != null && p.open)
                Text(left >= 0 ? tr('days_left').replaceAll('{n}', '$left') : tr('days_late').replaceAll('{n}', '${-left}'),
                    style: TextStyle(color: left < 0 ? cs.error : null, fontWeight: FontWeight.bold)),
              if ((p.permitNo ?? '').isNotEmpty) Text('${tr('permit_no')}: ${p.permitNo}'),
            ]),
            if (behind)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(tr('behind_schedule'), style: TextStyle(color: cs.error)),
              ),
          ]),
        ),
      ),
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        _action(Icons.assignment_add, tr('new_site_report'), () => _go(SiteReportScreen(project: p))),
        _action(Icons.receipt_long_rounded, tr('bill_progress'), () async {
          await billProgress(context, p, m);
          _load();
        }),
        _action(Icons.science_rounded, tr('request_tests'), () => _go(InspectionForm(project: p))),
        _action(Icons.event_available_rounded, tr('book_visit'),
            () => _go(AppointmentForm(day: DateTime.now(), project: p))),
        _action(Icons.request_quote_rounded, tr('new_quotation'), () => _go(QuotationScreen(project: p))),
        _action(Icons.shopping_cart_checkout_rounded, tr('new_purchase'), () => _go(PurchaseForm(project: p))),
        _action(Icons.account_balance_wallet_rounded, tr('add_expense'), () async {
          await editExpense(context, Expense(date: DateTime.now(), amount: 0, projectId: p.id, projectName: p.name));
          _load();
        }),
        _action(Icons.picture_as_pdf_rounded, tr('project_statement'), () async {
          final costs = await showModalBottomSheet<bool>(
            context: context,
            builder: (ctx) => SafeArea(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                ListTile(
                  leading: const Icon(Icons.business_rounded),
                  title: Text(tr('statement_for_client')),
                  onTap: () => Navigator.pop(ctx, false),
                ),
                ListTile(
                  leading: const Icon(Icons.lock_rounded),
                  title: Text(tr('statement_internal')),
                  subtitle: Text(tr('statement_internal_hint')),
                  onTap: () => Navigator.pop(ctx, true),
                ),
              ]),
            ),
          );
          if (costs == null) return;
          await printPdf(await projectStatementPdf(p, withCosts: costs), 'project-${p.code}',
              title: tr('project_statement'));
        }),
      ]),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(children: [
            KV(tr('contract_value'), app.money(m.contract), bold: true),
            KV(tr('invoiced'), app.money(m.invoiced)),
            if (m.contract > 0) KV(tr('to_invoice'), app.money(m.toInvoice)),
            KV(tr('collected'), app.money(m.collected)),
            if (m.retention > 0.004)
              Row(children: [
                Expanded(child: KV(tr('retention_held'), app.money(m.retention))),
                TextButton(onPressed: _release, child: Text(tr('release'))),
              ]),
            const Divider(),
            KV(tr('materials_cost'), app.money(m.materials)),
            KV(tr('purchases'), app.money(m.purchases)),
            KV(tr('expenses'), app.money(m.expenses)),
            if (m.labour > 0) KV(tr('labour_cost'), app.money(m.labour)),
            KV(tr('total_cost'), app.money(m.cost), bold: true),
            const Divider(),
            KV(tr('profit'), app.money(m.profit),
                bold: true, color: m.profit < 0 ? cs.error : Colors.green.shade800),
          ]),
        ),
      ),
      if ((p.note ?? '').isNotEmpty) ListTile(leading: const Icon(Icons.notes_rounded), title: Text(p.note!)),
    ]);
  }

  Widget _list<T>(List<T> items, Widget Function(T) tile, IconData icon) => items.isEmpty
      ? Empty(icon: icon)
      : ListView.separated(
          padding: const EdgeInsets.only(bottom: 32),
          itemCount: items.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (_, i) => tile(items[i]),
        );

  @override
  Widget build(BuildContext context) {
    final p = _p;
    final m = _m;
    if (p == null || m == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final cs = Theme.of(context).colorScheme;
    final costs = <(DateTime, String, double, Widget?)>[
      for (final u in _purchases)
        (u.date, '${tr('purchase')} #${u.id}  ·  ${u.partyName ?? '-'}', u.total, PurchaseScreen(id: u.id!)),
      for (final e in _expenses)
        (e.date, [(e.category ?? '').isEmpty ? tr('expense') : e.category!, if ((e.note ?? '').isNotEmpty) e.note!].join('  ·  '),
            e.amount, null),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    return DefaultTabController(
      length: 7,
      child: Scaffold(
        appBar: BlueBar(
          title: Text(p.name),
          actions: [
            IconButton(
              tooltip: tr('edit'),
              icon: const Icon(Icons.edit_rounded),
              onPressed: () => _go(ProjectForm(project: p)),
            ),
            IconButton(tooltip: tr('delete'), icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete),
          ],
          bottom: TabBar(
            isScrollable: true,
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: tr('overview')),
              Tab(text: '${tr('site_reports')} (${_reports.length})'),
              Tab(text: '${tr('tests_inspections')} (${_tests.length})'),
              Tab(text: '${tr('invoices_short')} (${_sales.length})'),
              Tab(text: '${tr('costs')} (${costs.length})'),
              Tab(text: '${tr('quotations')} (${_quotes.length})'),
              Tab(text: '${tr('schedule')} (${_appts.length})'),
            ],
          ),
        ),
        body: TabBarView(children: [
          _overview(p, m),
          _list<SiteReport>(
            _reports,
            (r) => SiteReportTile(report: r, onTap: () => _go(SiteReportScreen(project: p, reportId: r.id)), showProject: false),
            Icons.assignment_rounded,
          ),
          _list<Inspection>(
            _tests,
            (o) => InspectionTile(inspection: o, onChanged: _load, showProject: false),
            Icons.science_rounded,
          ),
          _list<Sale>(
            _sales,
            (s) => ListTile(
              leading: Icon(Icons.receipt_long_rounded, color: s.voided ? cs.outline : null),
              title: Text('${tr('invoice')} #${s.id}  ·  ${app.money(s.total)}',
                  style: TextStyle(decoration: s.voided ? TextDecoration.lineThrough : null)),
              subtitle: Text([
                app.dateTime(s.date),
                if (s.heldRetention > 0) '${tr('retention')} ${app.money(s.heldRetention)}',
                if (!s.voided && s.due > 0.004) '${tr('due')} ${app.money(s.due)}',
              ].join('  ·  ')),
              onTap: () => _go(InvoiceScreen(id: s.id!)),
            ),
            Icons.receipt_long_rounded,
          ),
          _list<(DateTime, String, double, Widget?)>(
            costs,
            (c) => ListTile(
              leading: Icon(c.$4 == null ? Icons.account_balance_wallet_rounded : Icons.shopping_cart_checkout_rounded),
              title: Text(c.$2),
              subtitle: Text(app.date(c.$1)),
              trailing: Text(app.money(c.$3), style: const TextStyle(fontWeight: FontWeight.bold)),
              onTap: c.$4 == null ? null : () => _go(c.$4!),
            ),
            Icons.payments_rounded,
          ),
          _list<Quotation>(
            _quotes,
            (q) => ListTile(
              leading: const Icon(Icons.request_quote_rounded),
              title: Text('#${q.id}  ${(q.title ?? '').isEmpty ? tr('quotation') : q.title!}'),
              subtitle: Text([app.date(q.date), tr('qs_${q.status}'), app.money(q.subtotal)].join('  ·  ')),
              onTap: () => _go(QuotationScreen(id: q.id)),
            ),
            Icons.request_quote_rounded,
          ),
          _list<Appointment>(
            _appts,
            (a) => ListTile(
              leading: const Icon(Icons.event_rounded),
              title: Text('${app.date(a.start)}  ${timeText(a.start)}  ·  ${tr('kind_${a.kind}')}'),
              subtitle: Text([
                if ((a.title ?? '').isNotEmpty) a.title!,
                if (a.staffName != null) a.staffName!,
                tr('st_${a.status}'),
              ].join('  ·  ')),
              onTap: () => _go(AppointmentForm(appointment: a, day: a.start)),
            ),
            Icons.event_rounded,
          ),
        ]),
      ),
    );
  }
}
