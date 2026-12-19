import 'package:flutter/material.dart';

import '../app_state.dart';
import '../construction.dart';
import '../db.dart';
import '../models.dart';
import '../print_docs.dart';
import '../widgets.dart';
import 'pickers.dart';
import 'projects.dart';

/// Request material tests or inspections on a project, optionally from a
/// site report. Returns the saved requests.
class InspectionForm extends StatefulWidget {
  const InspectionForm({super.key, required this.project, this.reportId, this.staffId});
  final Project project;
  final int? reportId;
  final int? staffId;

  @override
  State<InspectionForm> createState() => _InspectionFormState();
}

class _InspectionFormState extends State<InspectionForm> {
  String _kind = 'test';
  final _name = TextEditingController();
  final _location = TextEditingController();
  final _chosen = <(String, String)>[];
  List<String> _used = [];
  Staff? _engineer;

  @override
  void initState() {
    super.initState();
    _loadNames();
    final id = widget.staffId ?? widget.project.managerId;
    (id != null ? Db.staffMember(id) : defaultEngineer()).then((d) {
      if (mounted) setState(() => _engineer = d);
    });
  }

  Future<void> _loadNames() async {
    final used = await Db.inspectionNames(_kind);
    if (mounted) setState(() => _used = used);
  }

  List<String> get _suggestions {
    final common = _kind == 'test' ? commonTests : commonInspections;
    return [..._used, ...common.where((c) => !_used.contains(c))];
  }

  void _add(String name) {
    final n = name.trim();
    if (n.isEmpty || _chosen.any((c) => c.$1 == _kind && c.$2 == n)) return;
    setState(() {
      _chosen.add((_kind, n));
      _name.clear();
    });
  }

  Future<List<Inspection>> _save() async {
    if (_name.text.trim().isNotEmpty) _add(_name.text);
    final now = DateTime.now();
    final out = <Inspection>[];
    for (final c in _chosen) {
      final o = Inspection(
        date: now,
        projectId: widget.project.id!,
        projectName: widget.project.name,
        staffId: _engineer?.id,
        staffName: _engineer?.name,
        reportId: widget.reportId,
        kind: c.$1,
        name: c.$2,
        location: _location.text,
      );
      await Db.saveInspection(o);
      out.add(o);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: BlueBar(title: Text(tr('request_tests'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.apartment_rounded),
          title: Text(widget.project.name),
          subtitle: Text([widget.project.code, if (widget.project.partyName != null) widget.project.partyName!].join('  ·  ')),
        ),
        if (widget.staffId == null) EngineerField(value: _engineer?.id, onChanged: (d) => setState(() => _engineer = d)),
        SegmentedButton<String>(
          segments: [
            ButtonSegment(value: 'test', label: Text(tr('material_tests')), icon: const Icon(Icons.science_rounded)),
            ButtonSegment(value: 'inspection', label: Text(tr('inspections')), icon: const Icon(Icons.fact_check_rounded)),
          ],
          selected: {_kind},
          onSelectionChanged: (s) {
            setState(() => _kind = s.first);
            _loadNames();
          },
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _location,
          decoration: InputDecoration(labelText: tr('location_on_site'), prefixIcon: const Icon(Icons.place_rounded)),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _name,
          decoration: InputDecoration(
            labelText: tr(_kind == 'test' ? 'test_name' : 'inspection_name'),
            suffixIcon: IconButton(icon: const Icon(Icons.add_circle_rounded), onPressed: () => _add(_name.text)),
          ),
          onSubmitted: _add,
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final s in _suggestions)
            FilterChip(
              label: Text(s),
              visualDensity: VisualDensity.compact,
              selected: _chosen.any((c) => c.$1 == _kind && c.$2 == s),
              onSelected: (on) => setState(() {
                if (on) {
                  _chosen.add((_kind, s));
                } else {
                  _chosen.removeWhere((c) => c.$1 == _kind && c.$2 == s);
                }
              }),
            ),
        ]),
        const SizedBox(height: 16),
        if (_chosen.isNotEmpty) Text(tr('requested_list'), style: Theme.of(context).textTheme.titleMedium),
        for (final c in _chosen)
          ListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(c.$1 == 'test' ? Icons.science_rounded : Icons.fact_check_rounded),
            title: Text(c.$2),
            trailing: IconButton(
              icon: const Icon(Icons.remove_circle_outline_rounded),
              onPressed: () => setState(() => _chosen.remove(c)),
            ),
          ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: () async {
            final saved = await _save();
            if (!context.mounted) return;
            Navigator.pop(context, saved);
          },
          style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
          icon: const Icon(Icons.check_rounded),
          label: Text(tr('save')),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () async {
            final saved = await _save();
            if (saved.isEmpty || !context.mounted) return;
            await printPdf(await inspectionRequestPdf(saved), 'test-request', title: tr('test_request'));
            if (context.mounted) Navigator.pop(context, saved);
          },
          icon: const Icon(Icons.print_rounded),
          label: Text(tr('save_print_request')),
        ),
      ]),
    );
  }
}

/// Enter or change the result of a test or inspection: passed or failed.
Future<bool> editInspectionResult(BuildContext context, Inspection o) async {
  final c = TextEditingController(text: o.result ?? '');
  var pass = o.status != 'failed';
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setD) => AlertDialog(
        title: Text(o.name),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: true, label: Text(tr('is_passed')), icon: const Icon(Icons.check_circle_rounded)),
              ButtonSegment(value: false, label: Text(tr('is_failed')), icon: const Icon(Icons.cancel_rounded)),
            ],
            selected: {pass},
            onSelectionChanged: (s) => setD(() => pass = s.first),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: c,
            autofocus: true,
            minLines: 3,
            maxLines: 8,
            decoration: InputDecoration(labelText: tr('result'), alignLabelWithHint: true),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(tr('save'))),
        ],
      ),
    ),
  );
  if (ok != true) return false;
  o
    ..result = c.text.trim()
    ..status = pass ? 'passed' : 'failed'
    ..resultDate = DateTime.now();
  await Db.saveInspection(o);
  return true;
}

class InspectionTile extends StatelessWidget {
  const InspectionTile({super.key, required this.inspection, required this.onChanged, this.showProject = true});
  final Inspection inspection;
  final VoidCallback onChanged;
  final bool showProject;

  Future<void> _actions(BuildContext context) async {
    final o = inspection;
    await showModalBottomSheet(
      context: context,
      builder: (ctx) {
        void run(Future<void> Function() f) {
          Navigator.pop(ctx);
          f();
        }

        return SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            ListTile(
              title: Text(o.name, style: const TextStyle(fontWeight: FontWeight.bold)),
              subtitle: Text(
                  [if (showProject) o.projectName ?? '', app.date(o.date), tr('is_${o.status}')].join('  ·  ')),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.edit_note_rounded),
              title: Text(tr(o.done ? 'edit_result' : 'enter_result')),
              onTap: () => run(() async {
                if (await editInspectionResult(context, o)) onChanged();
              }),
            ),
            ListTile(
              leading: const Icon(Icons.print_rounded),
              title: Text(tr('print_request')),
              onTap: () => run(() async => printPdf(await inspectionRequestPdf([o]), 'test-request', title: tr('test_request'))),
            ),
            if (o.done)
              ListTile(
                leading: const Icon(Icons.description_rounded),
                title: Text(tr('print_result')),
                onTap: () => run(() async => printPdf(await inspectionResultPdf(o), 'test-result', title: tr('test_result'))),
              ),
            if (showProject)
              ListTile(
                leading: const Icon(Icons.apartment_rounded),
                title: Text(tr('project_file')),
                onTap: () => run(() async {
                  await Navigator.push(context, MaterialPageRoute(builder: (_) => ProjectScreen(id: o.projectId)));
                  onChanged();
                }),
              ),
            ListTile(
              leading: const Icon(Icons.delete_outline_rounded),
              title: Text(tr('delete')),
              onTap: () => run(() async {
                if (!await confirm(context, tr('confirm_delete'))) return;
                await Db.deleteInspection(o.id!);
                onChanged();
              }),
            ),
          ]),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final o = inspection;
    final color = switch (o.status) {
      'passed' => Colors.green.shade700,
      'failed' => Theme.of(context).colorScheme.error,
      _ => Colors.orange.shade800,
    };
    return ListTile(
      leading: Icon(o.kind == 'test' ? Icons.science_rounded : Icons.fact_check_rounded, color: color),
      title: Text(showProject ? '${o.name}  ·  ${o.projectName ?? ''}' : o.name),
      subtitle: Text(
        [
          app.date(o.date),
          tr('is_${o.status}'),
          if ((o.location ?? '').isNotEmpty) o.location!,
          if (o.staffName != null) o.staffName!,
          if (o.done && (o.result ?? '').isNotEmpty) o.result!.split('\n').first,
        ].join('  ·  '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => _actions(context),
    );
  }
}

/// Every test and inspection: waiting for a result, or done.
class InspectionsScreen extends StatefulWidget {
  const InspectionsScreen({super.key});

  @override
  State<InspectionsScreen> createState() => _InspectionsScreenState();
}

class _InspectionsScreenState extends State<InspectionsScreen> {
  List<Inspection> _open = [], _done = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final open = await Db.inspections(done: false);
    final done = await Db.inspections(done: true, limit: 300);
    if (mounted) {
      setState(() {
        _open = open;
        _done = done;
      });
    }
  }

  Widget _list(List<Inspection> items) => items.isEmpty
      ? const Empty(icon: Icons.science_rounded)
      : ListView.separated(
          padding: const EdgeInsets.only(bottom: 96),
          itemCount: items.length,
          separatorBuilder: (_, __) => const Divider(height: 1),
          itemBuilder: (_, i) => InspectionTile(inspection: items[i], onChanged: _load),
        );

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: BlueBar(
          title: Text(tr('tests_inspections')),
          bottom: TabBar(
            labelColor: Colors.white,
            unselectedLabelColor: Colors.white70,
            indicatorColor: Colors.white,
            tabs: [
              Tab(text: '${tr('awaiting_result')} (${_open.length})'),
              Tab(text: tr('results')),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () async {
            final p = await pickProject(context);
            if (p == null || p.id == null || !context.mounted) return;
            await Navigator.push(context, MaterialPageRoute(builder: (_) => InspectionForm(project: p)));
            _load();
          },
          icon: const Icon(Icons.add_rounded),
          label: Text(tr('request_tests')),
        ),
        body: TabBarView(children: [_list(_open), _list(_done)]),
      ),
    );
  }
}
