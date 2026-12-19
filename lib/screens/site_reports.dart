import 'package:flutter/material.dart';

import '../app_state.dart';
import '../construction.dart';
import '../db.dart';
import '../models.dart';
import '../print_docs.dart';
import '../widgets.dart';
import 'appointments.dart';
import 'inspections.dart';
import 'pickers.dart';
import 'projects.dart';

const weatherIcons = {
  'sunny': Icons.wb_sunny_rounded,
  'cloudy': Icons.cloud_rounded,
  'windy': Icons.air_rounded,
  'rain': Icons.umbrella_rounded,
  'dust': Icons.blur_on_rounded,
  'hot': Icons.thermostat_rounded,
};

/// One site report in a list.
class SiteReportTile extends StatelessWidget {
  const SiteReportTile({super.key, required this.report, required this.onTap, this.showProject = true});
  final SiteReport report;
  final VoidCallback onTap;
  final bool showProject;

  @override
  Widget build(BuildContext context) {
    final r = report;
    return ListTile(
      leading: Icon(weatherIcons[r.weather] ?? Icons.assignment_rounded),
      title: Text(showProject ? '${r.projectName ?? ''}  ·  ${app.date(r.date)}' : app.dateTime(r.date)),
      subtitle: Text(
        [
          if ((r.workDone ?? '').isNotEmpty) r.workDone!.split('\n').first,
          if (r.workers != null) '${tr('m_workers')} ${app.number(r.workers!)}',
          if (r.progress != null) '${app.number(r.progress!)}%',
          if (r.staffName != null) r.staffName!,
        ].join('  ·  '),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: (r.issues ?? '').isEmpty ? null : const Icon(Icons.report_problem_rounded, color: Colors.orange),
      onTap: onTap,
    );
  }
}

/// A daily site report: manpower and equipment, weather, work done,
/// problems, safety and next steps, then printing, tests and the next visit.
/// New when [reportId] is null.
class SiteReportScreen extends StatefulWidget {
  const SiteReportScreen({super.key, required this.project, this.reportId, this.appointment});
  final Project project;
  final int? reportId;

  /// The booked site visit this report comes from.
  final Appointment? appointment;

  @override
  State<SiteReportScreen> createState() => _SiteReportScreenState();
}

class _SiteReportScreenState extends State<SiteReportScreen> {
  SiteReport? _r;
  List<Inspection> _tests = [];
  Project get p => widget.project;
  final _text = <String, TextEditingController>{
    for (final k in ['work_done', 'materials', 'issues', 'safety', 'plan']) k: TextEditingController(),
  };
  final _metrics = {for (final k in SiteReport.metricKeys) k: TextEditingController()};
  bool _saving = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    SiteReport r;
    var tests = <Inspection>[];
    if (widget.reportId != null) {
      r = (await Db.siteReport(widget.reportId!))!;
      tests = await Db.inspections(reportId: r.id);
    } else {
      final a = widget.appointment;
      final eng = a?.staffId != null
          ? await Db.staffMember(a!.staffId)
          : (p.managerId != null ? await Db.staffMember(p.managerId) : await defaultEngineer());
      r = SiteReport(
        date: DateTime.now(),
        projectId: p.id!,
        projectName: p.name,
        partyId: p.partyId,
        partyName: p.partyName,
        staffId: eng?.id,
        staffName: eng?.name,
        appointmentId: a?.id,
        progress: p.progress,
      );
      // The crew rarely changes from one day to the next.
      final last = await Db.lastSiteReport(p.id!);
      if (last != null) {
        r
          ..workers = last.workers
          ..engineers = last.engineers
          ..equipment = last.equipment
          ..hours = last.hours;
      }
    }
    if (!mounted) return;
    setState(() {
      _r = r;
      _tests = tests;
      _text['work_done']!.text = r.workDone ?? '';
      _text['materials']!.text = r.materials ?? '';
      _text['issues']!.text = r.issues ?? '';
      _text['safety']!.text = r.safety ?? '';
      _text['plan']!.text = r.plan ?? '';
      for (final k in SiteReport.metricKeys) {
        final x = r.metric(k);
        _metrics[k]!.text = x == null ? '' : app.number(x);
      }
    });
  }

  void _collect() {
    final r = _r!;
    r
      ..workDone = _text['work_done']!.text
      ..materials = _text['materials']!.text
      ..issues = _text['issues']!.text
      ..safety = _text['safety']!.text
      ..plan = _text['plan']!.text;
    for (final k in SiteReport.metricKeys) {
      var v = parseNum(_metrics[k]!.text);
      if (k == 'progress' && v != null) v = v.clamp(0, 100).toDouble();
      r.setMetric(k, v);
    }
  }

  /// Saves the report. Returns false if not saved.
  Future<bool> _save({bool quiet = false}) async {
    if (_saving) return false;
    setState(() => _saving = true);
    _collect();
    final r = _r!;
    await Db.saveSiteReport(r);
    if (r.progress != null) p.progress = r.progress!;
    _dirty = false;
    if (mounted) {
      setState(() => _saving = false);
      if (!quiet) toast(context, tr('saved'));
    }
    return true;
  }

  Future<void> _requestTests() async {
    if (!await _save(quiet: true) || !mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => InspectionForm(project: p, reportId: _r!.id, staffId: _r!.staffId)),
    );
    final tests = await Db.inspections(reportId: _r!.id);
    if (mounted) setState(() => _tests = tests);
  }

  Future<void> _print() async {
    if (!await _save(quiet: true) || !mounted) return;
    final r = await Db.siteReport(_r!.id!);
    if (r == null) return;
    await printPdf(await siteReportPdf(r, tests: _tests), 'site-report-${r.id}', title: tr('site_report'));
  }

  Future<void> _nextVisit() async {
    if (!await _save(quiet: true) || !mounted) return;
    final r = _r!;
    final day = r.nextVisit ?? DateTime.now().add(const Duration(days: 1));
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => AppointmentForm(day: day, project: p, staffId: r.staffId, kind: 'site_visit')),
    );
  }

  Widget _card(String title, IconData icon, List<Widget> children) => Card(
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(icon, color: Theme.of(context).colorScheme.primary, size: 20),
              const SizedBox(width: 8),
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
            ]),
            const SizedBox(height: 10),
            ...children,
          ]),
        ),
      );

  Widget _field(String key, {int lines = 3}) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextField(
          controller: _text[key],
          minLines: 1,
          maxLines: lines,
          onChanged: (_) => _dirty = true,
          decoration: InputDecoration(labelText: tr(key), alignLabelWithHint: true),
        ),
      );

  Widget _metric(String k) => SizedBox(
        width: 130,
        child: TextField(
          controller: _metrics[k],
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          onChanged: (_) => setState(() => _dirty = true),
          decoration: InputDecoration(labelText: tr('m_$k'), suffixText: tr('mu_$k')),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final r = _r;
    if (r == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final cs = Theme.of(context).colorScheme;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await confirm(context, tr('save_changes'))) await _save(quiet: true);
        _dirty = false;
        if (context.mounted) Navigator.pop(context);
      },
      child: Scaffold(
        appBar: BlueBar(
          title: Text(p.name),
          actions: [
            IconButton(tooltip: tr('print'), icon: const Icon(Icons.print_rounded), onPressed: _print),
            IconButton(
              tooltip: tr('save'),
              icon: const Icon(Icons.save_rounded),
              onPressed: _saving ? null : () => _save(),
            ),
          ],
        ),
        body: ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 32), children: [
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              leading: const Icon(Icons.apartment_rounded),
              title: Text('${p.code}  ·  ${p.partyName ?? ''}'),
              subtitle: Text([app.dateTime(r.date), if ((p.location ?? '').isNotEmpty) p.location!].join('\n')),
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ProjectScreen(id: p.id!))),
            ),
          ),
          EngineerField(
            value: r.staffId,
            onChanged: (d) => setState(() {
              r.staffId = d?.id;
              r.staffName = d?.name;
              _dirty = true;
            }),
          ),
          _card(tr('weather'), Icons.wb_sunny_rounded, [
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final w in SiteReport.weathers)
                ChoiceChip(
                  avatar: Icon(weatherIcons[w], size: 18),
                  label: Text(tr('w_$w')),
                  selected: r.weather == w,
                  onSelected: (on) => setState(() {
                    r.weather = on ? w : null;
                    _dirty = true;
                  }),
                ),
            ]),
          ]),
          _card(tr('site_figures'), Icons.groups_rounded, [
            Wrap(spacing: 8, runSpacing: 10, children: [for (final k in SiteReport.metricKeys) _metric(k)]),
          ]),
          _card(tr('the_day'), Icons.edit_note_rounded, [
            _field('work_done', lines: 6),
            _field('materials'),
            _field('issues'),
            _field('safety'),
            _field('plan', lines: 4),
            DateField(
              label: tr('next_visit'),
              value: r.nextVisit,
              first: DateTime.now().subtract(const Duration(days: 1)),
              onChanged: (d) => setState(() {
                r.nextVisit = d;
                _dirty = true;
              }),
            ),
          ]),
          _card(tr('tests_inspections'), Icons.science_rounded, [
            for (final o in _tests)
              InspectionTile(
                inspection: o,
                showProject: false,
                onChanged: () async {
                  final tests = await Db.inspections(reportId: r.id);
                  if (mounted) setState(() => _tests = tests);
                },
              ),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.tonalIcon(
                onPressed: _requestTests,
                icon: const Icon(Icons.add_rounded),
                label: Text(tr('request_tests')),
              ),
            ),
          ]),
          const SizedBox(height: 4),
          FilledButton.icon(
            onPressed: _saving
                ? null
                : () async {
                    if (await _save() && context.mounted) Navigator.pop(context, true);
                  },
            style: FilledButton.styleFrom(padding: const EdgeInsets.all(16)),
            icon: const Icon(Icons.check_rounded),
            label: Text(tr('save_report')),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _print,
                icon: const Icon(Icons.print_rounded),
                label: Text(tr('print_report')),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _nextVisit,
                icon: const Icon(Icons.event_repeat_rounded),
                label: Text(tr('book_next_visit')),
              ),
            ),
          ]),
          if (r.id != null) ...[
            const SizedBox(height: 8),
            TextButton.icon(
              onPressed: () async {
                if (!await confirm(context, tr('delete_report_confirm'))) return;
                await Db.deleteSiteReport(r.id!);
                _dirty = false;
                if (context.mounted) Navigator.pop(context, true);
              },
              icon: Icon(Icons.delete_outline_rounded, color: cs.error),
              label: Text(tr('delete_report'), style: TextStyle(color: cs.error)),
            ),
          ],
        ]),
      ),
    );
  }
}

/// Every site report of a period, across projects.
class SiteReportsScreen extends StatefulWidget {
  const SiteReportsScreen({super.key});

  @override
  State<SiteReportsScreen> createState() => _SiteReportsScreenState();
}

class _SiteReportsScreenState extends State<SiteReportsScreen> {
  Period _period = Period.week();
  List<SiteReport>? _items;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final items = await Db.siteReports(from: _period.from, to: _period.to);
    if (mounted) setState(() => _items = items);
  }

  Future<void> _open(SiteReport? r) async {
    Project? p;
    if (r != null) {
      p = await Db.project(r.projectId);
    } else {
      p = await pickProject(context);
    }
    if (p == null || p.id == null || !mounted) return;
    await Navigator.push(context, MaterialPageRoute(builder: (_) => SiteReportScreen(project: p!, reportId: r?.id)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final workers = (items ?? const <SiteReport>[]).fold<double>(0, (a, r) => a + r.manDays);
    return Scaffold(
      appBar: BlueBar(title: Text(tr('site_reports'))),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _open(null),
        icon: const Icon(Icons.assignment_add),
        label: Text(tr('new_site_report')),
      ),
      body: Column(children: [
        PeriodBar(
          value: _period,
          onChanged: (p) {
            setState(() => _period = p);
            _load();
          },
        ),
        if (workers > 0)
          ListTile(
            dense: true,
            title: Text('${tr('site_reports')}: ${items?.length ?? 0}'),
            trailing: Text('${tr('man_days')}: ${app.number((workers * 10).roundToDouble() / 10)}',
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
        Expanded(
          child: items == null
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? Empty(icon: Icons.assignment_rounded, message: tr('no_reports'))
                  : ListView.separated(
                      padding: const EdgeInsets.only(bottom: 96),
                      itemCount: items.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) => SiteReportTile(report: items[i], onTap: () => _open(items[i])),
                    ),
        ),
      ]),
    );
  }
}
