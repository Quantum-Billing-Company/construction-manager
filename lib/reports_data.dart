import 'app_state.dart';
import 'db.dart';
import 'models.dart';

/// A report section: a title and its (label, value) rows.
typedef Section = (String, List<(String, String)>);

/// The reports listed on the Reports page besides the summary and
/// commissions, which have their own screens.
const reportKinds = [
  'projects_report',
  'engineer_report',
  'clients_report',
  'schedule_report',
  'inspections_report',
  'retention_report',
  'sales_report',
  'product_profit',
  'tax_report',
  'expense_report',
  'purchase_report',
  'receivables',
  'payables',
  'inventory_report',
];

/// Reports that show the current state rather than a period.
const snapshotReports = {'receivables', 'payables', 'inventory_report', 'retention_report'};

/// Construction reports shown first on the Reports page.
const projectReports = [
  'projects_report',
  'engineer_report',
  'clients_report',
  'schedule_report',
  'inspections_report',
  'retention_report',
];

double _n(Object? v) => (v as num?)?.toDouble() ?? 0;
String _m(Object? v) => app.money(_n(v));
String _pct(double part, double whole) => whole == 0 ? '' : ' (${(part / whole * 100).toStringAsFixed(1)}%)';

/// The financial summary: sales, profit, purchases and balances.
List<Section> summarySections(Report r) => [
      (tr('sales'), [
        (tr('invoices_count'), '${r.count}'),
        (tr('sales'), app.money(r.sales)),
        (tr('discount'), app.money(r.discount)),
        (tr('tax'), app.money(r.tax)),
        (tr('revenue'), app.money(r.sales - r.tax)),
        (tr('collected'), app.money(r.collected)),
      ]),
      (tr('profit'), [
        (tr('revenue'), app.money(r.sales - r.tax)),
        (tr('cogs'), '- ${app.money(r.cogs)}'),
        (tr('gross_profit'), app.money(r.gross)),
        (tr('expenses'), '- ${app.money(r.expenses)}'),
        (tr('net_profit'), app.money(r.net)),
      ]),
      (tr('purchases'), [(tr('purchases'), app.money(r.purchases))]),
      (tr('balance'), [
        (tr('receivable'), app.money(r.receivable)),
        (tr('payable'), app.money(r.payable)),
        (tr('stock_cost'), app.money(r.stockCost)),
        (tr('stock_value'), app.money(r.stockValue)),
      ]),
      if (r.top.isNotEmpty)
        (tr('top_products'), [for (final t in r.top) ('${t.$1} (${app.number(t.$2)})', app.money(t.$3))]),
      if (r.expenseByCategory.isNotEmpty)
        (tr('expenses_by_cat'), [for (final e in r.expenseByCategory) (e.$1, app.money(e.$2))]),
    ];

/// The report title with its date or period, for the PDF.
String reportTitle(String kind, DateTime from, DateTime to) => snapshotReports.contains(kind)
    ? '${tr(kind)} ${app.date(DateTime.now())}'
    : '${tr(kind)} ${app.date(from)} - ${app.date(to.subtract(const Duration(days: 1)))}';

/// The sections of report [kind] for [from]..[to] (to exclusive).
Future<List<Section>> reportSections(String kind, DateTime from, DateTime to) async {
  final d = await Db.db;
  final a = [from.toIso8601String(), to.toIso8601String()];
  switch (kind) {
    case 'financial_summary':
      return summarySections(await Db.report(from, to));

    case 'sales_report':
      final (series, monthly) = await Db.series(from, to);
      final totals = (await d.rawQuery(
              'SELECT COUNT(*) c, SUM(total) t, SUM(tax) x, SUM(discount) dis, SUM(paid) p '
              'FROM sales WHERE voided=0 AND date>=? AND date<?',
              a))
          .first;
      final byMethod = await d.rawQuery(
          "SELECT COALESCE(NULLIF(method,''),'cash') k, COUNT(*) c, SUM(total) t FROM sales "
          'WHERE voided=0 AND date>=? AND date<? GROUP BY k ORDER BY t DESC',
          a);
      final byCustomer = await d.rawQuery(
          'SELECT p.name k, COUNT(*) c, SUM(s.total) t FROM sales s LEFT JOIN parties p ON p.id=s.party_id '
          'WHERE s.voided=0 AND s.date>=? AND s.date<? GROUP BY s.party_id ORDER BY t DESC LIMIT 50',
          a);
      final voided = (await d.rawQuery(
              'SELECT COUNT(*) c, SUM(total) t FROM sales WHERE voided=1 AND date>=? AND date<?', a))
          .first;
      final count = (totals['c'] as int?) ?? 0;
      return [
        (tr('sales'), [
          (tr('invoices_count'), '$count'),
          (tr('total'), _m(totals['t'])),
          (tr('discount'), _m(totals['dis'])),
          (tr('tax'), _m(totals['x'])),
          (tr('collected'), _m(totals['p'])),
          (tr('due'), app.money(_n(totals['t']) - _n(totals['p']))),
          (tr('avg_invoice'), app.money(count == 0 ? 0 : _n(totals['t']) / count)),
        ]),
        (tr(monthly ? 'sales_by_month' : 'sales_by_day'), [
          for (final x in series)
            if (x.$2 != 0) (monthly ? '${x.$1.year}/${x.$1.month.toString().padLeft(2, '0')}' : app.date(x.$1), app.money(x.$2)),
        ]),
        (tr('by_method'), [for (final r in byMethod) ('${tr(r['k'] as String)} (${r['c']})', _m(r['t']))]),
        (tr('by_customer'), [
          for (final r in byCustomer) ('${(r['k'] as String?) ?? tr('walk_in')} (${r['c']})', _m(r['t'])),
        ]),
        (tr('voided'), [(tr('invoices_count'), '${voided['c'] ?? 0}'), (tr('total'), _m(voided['t']))]),
      ];

    case 'product_profit':
      final rows = await d.rawQuery(
          'SELECT i.name, SUM(i.qty) q, SUM(${Db.netLine}) t, SUM(i.qty*i.cost) c '
          'FROM sale_items i JOIN sales s ON s.id=i.sale_id WHERE s.voided=0 AND s.date>=? AND s.date<? '
          'GROUP BY i.name ORDER BY (t-c) DESC',
          a);
      var revenue = 0.0, cost = 0.0;
      for (final r in rows) {
        revenue += _n(r['t']);
        cost += _n(r['c']);
      }
      return [
        (tr('profit'), [
          (tr('revenue'), app.money(revenue)),
          (tr('cogs'), app.money(cost)),
          (tr('gross_profit'), app.money(revenue - cost) + _pct(revenue - cost, revenue)),
        ]),
        (tr('profit_by_product'), [
          for (final r in rows)
            ('${r['name']} (${app.number(_n(r['q']))})',
                app.money(_n(r['t']) - _n(r['c'])) + _pct(_n(r['t']) - _n(r['c']), _n(r['t']))),
        ]),
      ];

    case 'tax_report':
      final t = (await d.rawQuery(
              'SELECT COUNT(*) c, SUM(total) t, SUM(tax) x FROM sales WHERE voided=0 AND date>=? AND date<?', a))
          .first;
      final monthly = to.difference(from).inDays > 62;
      final len = monthly ? 7 : 10;
      final rows = await d.rawQuery(
          'SELECT substr(date,1,$len) k, SUM(total) t, SUM(tax) x FROM sales '
          'WHERE voided=0 AND date>=? AND date<? GROUP BY k ORDER BY k',
          a);
      return [
        (tr('tax_report'), [
          (tr('invoices_count'), '${t['c'] ?? 0}'),
          (tr('taxable_amount'), app.money(_n(t['t']) - _n(t['x']))),
          (tr('tax'), _m(t['x'])),
          (tr('total_with_tax'), _m(t['t'])),
          if (app.taxNumber.isNotEmpty) (tr(app.country == 'SA' ? 'vat_number' : 'tax_number'), app.taxNumber),
        ]),
        (tr(monthly ? 'tax_by_month' : 'tax_by_day'), [
          for (final r in rows)
            ((r['k'] as String).replaceAll('-', '/'), '${_m(r['x'])}  /  ${app.money(_n(r['t']) - _n(r['x']))}'),
        ]),
      ];

    case 'expense_report':
      final byCat = await d.rawQuery(
          "SELECT COALESCE(NULLIF(category,''),'-') c, COUNT(*) n, SUM(amount) t FROM expenses "
          'WHERE date>=? AND date<? GROUP BY c ORDER BY t DESC',
          a);
      final all = await d.rawQuery(
          'SELECT date, category, note, amount FROM expenses WHERE date>=? AND date<? ORDER BY date DESC', a);
      final total = byCat.fold(0.0, (s, r) => s + _n(r['t']));
      return [
        (tr('expenses_by_cat'), [
          for (final r in byCat) ('${r['c']} (${r['n']})', _m(r['t']) + _pct(_n(r['t']), total)),
          (tr('total'), app.money(total)),
        ]),
        (tr('expenses'), [
          for (final r in all)
            ([
              app.date(DateTime.parse(r['date'] as String)),
              if ((r['category'] as String? ?? '').isNotEmpty) r['category'],
              if ((r['note'] as String? ?? '').isNotEmpty) r['note'],
            ].join(' · '), _m(r['amount'])),
        ]),
      ];

    case 'purchase_report':
      final bySupplier = await d.rawQuery(
          'SELECT p.name k, COUNT(*) c, SUM(u.total) t, SUM(u.paid) p FROM purchases u '
          'LEFT JOIN parties p ON p.id=u.party_id WHERE u.date>=? AND u.date<? GROUP BY u.party_id ORDER BY t DESC',
          a);
      final top = await d.rawQuery(
          'SELECT i.name, SUM(i.qty) q, SUM(i.qty*i.cost) t FROM purchase_items i JOIN purchases u ON u.id=i.purchase_id '
          'WHERE u.date>=? AND u.date<? GROUP BY i.name ORDER BY t DESC LIMIT 50',
          a);
      final total = bySupplier.fold(0.0, (s, r) => s + _n(r['t']));
      final paid = bySupplier.fold(0.0, (s, r) => s + _n(r['p']));
      return [
        (tr('purchases'), [
          (tr('invoices_count'), '${bySupplier.fold(0, (s, r) => s + ((r['c'] as int?) ?? 0))}'),
          (tr('total'), app.money(total)),
          (tr('paid'), app.money(paid)),
          (tr('due'), app.money(total - paid)),
        ]),
        (tr('by_supplier'), [
          for (final r in bySupplier) ('${(r['k'] as String?) ?? '-'} (${r['c']})', _m(r['t'])),
        ]),
        (tr('items'), [for (final r in top) ('${r['name']} (${app.number(_n(r['q']))})', _m(r['t']))]),
      ];

    case 'projects_report':
      // Every project active in the period: contract, billing, costs, profit.
      final rows = await d.rawQuery(
          'SELECT pr.id, pr.code, pr.name, pr.status, pr.progress, pr.contract_value cv, p.name client FROM projects pr '
          'LEFT JOIN parties p ON p.id=pr.party_id '
          "WHERE pr.status IN ('planning','active','on_hold') OR pr.id IN "
          '(SELECT project_id FROM sales WHERE date>=? AND date<? UNION SELECT project_id FROM site_reports WHERE date>=? AND date<?) '
          'ORDER BY pr.id',
          [...a, ...a]);
      final byStatus = await d.rawQuery('SELECT status s, COUNT(*) c, SUM(contract_value) v FROM projects GROUP BY status');
      var contract = 0.0, invoiced = 0.0, cost = 0.0;
      final lines = <(String, String)>[];
      for (final r in rows) {
        final m = await Db.projectMoney(r['id'] as int);
        contract += m.contract;
        invoiced += m.invoiced;
        cost += m.cost;
        lines.add((
          '${r['code']} ${r['name']}${r['client'] == null ? '' : ' · ${r['client']}'} (${tr('ps_${r['status']}')}, ${app.number(_n(r['progress']))}%)',
          '${app.money(m.invoiced)} / ${app.money(m.contract)}  ·  ${tr('profit')} ${app.money(m.profit)}',
        ));
      }
      return [
        (tr('projects'), [
          for (final r in byStatus) ('${tr('ps_${r['s']}')} (${r['c']})', _m(r['v'])),
        ]),
        (tr('projects_report'), [
          (tr('contract_value'), app.money(contract)),
          (tr('invoiced'), app.money(invoiced) + _pct(invoiced, contract)),
          (tr('total_cost'), app.money(cost)),
          (tr('profit'), app.money(invoiced - cost) + _pct(invoiced - cost, invoiced)),
        ]),
        (tr('by_project'), lines),
      ];

    case 'engineer_report':
      // Per engineer: site reports, worker-days, invoices and what they brought in.
      final reports = await d.rawQuery(
          'SELECT COALESCE(st.name, \'-\') n, COUNT(*) c, COUNT(DISTINCT r.project_id) p, '
          'SUM(COALESCE(r.workers,0)*COALESCE(r.hours,8)/8.0) w FROM site_reports r '
          'LEFT JOIN staff st ON st.id=r.staff_id WHERE r.date>=? AND r.date<? GROUP BY r.staff_id ORDER BY c DESC',
          a);
      final money = await d.rawQuery(
          'SELECT COALESCE(st.name, \'-\') n, COUNT(*) c, SUM(s.total-s.tax) r '
          'FROM sales s LEFT JOIN staff st ON st.id=s.staff_id WHERE s.voided=0 AND s.date>=? AND s.date<? '
          'GROUP BY s.staff_id ORDER BY r DESC',
          a);
      final managed = await d.rawQuery(
          'SELECT COALESCE(st.name, \'-\') n, COUNT(*) c, SUM(pr.contract_value) v FROM projects pr '
          "LEFT JOIN staff st ON st.id=pr.manager_id WHERE pr.status IN ('planning','active','on_hold') "
          'GROUP BY pr.manager_id ORDER BY v DESC');
      final com = await Db.commissions(from, to);
      return [
        (tr('site_reports'), [
          for (final r in reports)
            ('${r['n']}', '${r['c']}  ·  ${tr('projects')} ${r['p']}  ·  ${tr('man_days')} ${app.number((_n(r['w']) * 10).roundToDouble() / 10)}'),
        ]),
        (tr('open_projects'), [for (final r in managed) ('${r['n']} (${r['c']})', _m(r['v']))]),
        (tr('revenue'), [for (final r in money) ('${r['n']} (${r['c']})', _m(r['r']))]),
        if (com.any((c) => c.commission > 0))
          (tr('commissions'), [for (final c in com) if (c.commission > 0) (c.name, app.money(c.commission))]),
      ];

    case 'clients_report':
      final top = await d.rawQuery(
          'SELECT p.name n, p.code f, COUNT(s.id) c, SUM(s.total) t, p.balance b FROM sales s '
          'JOIN parties p ON p.id=s.party_id WHERE s.voided=0 AND s.date>=? AND s.date<? '
          'GROUP BY s.party_id ORDER BY t DESC LIMIT 30',
          a);
      final newer = (await d.rawQuery(
              "SELECT COUNT(*) c FROM parties WHERE kind='C' AND id IN "
              '(SELECT party_id FROM projects WHERE start>=? AND start<?)',
              [a[0].substring(0, 10), a[1].substring(0, 10)]))
          .first;
      final all = (await d.rawQuery("SELECT COUNT(*) c FROM parties WHERE kind='C'")).first;
      final quotes = await d.rawQuery(
          'SELECT status s, COUNT(*) c FROM quotations WHERE date>=? AND date<? GROUP BY status', a);
      final qTotal = quotes.fold(0, (x, r) => x + (r['c'] as int));
      final won = quotes.where((r) => r['s'] == 'accepted').fold(0, (x, r) => x + (r['c'] as int));
      return [
        (tr('clients'), [
          (tr('all_clients'), '${all['c'] ?? 0}'),
          (tr('clients_with_new_projects'), '${newer['c'] ?? 0}'),
        ]),
        (tr('quotations'), [
          for (final r in quotes) (tr('qs_${r['s']}'), '${r['c']}'),
          (tr('win_rate'), qTotal == 0 ? '-' : '${(won / qTotal * 100).toStringAsFixed(0)}%'),
        ]),
        (tr('top_clients'), [
          for (final r in top)
            ('${r['n']}${r['f'] == null ? '' : ' #${r['f']}'} (${r['c']})', '${_m(r['t'])}  ·  ${tr('balance')} ${_m(r['b'])}'),
        ]),
      ];

    case 'schedule_report':
      final byStatus = await d.rawQuery(
          'SELECT status s, COUNT(*) c FROM appointments WHERE start>=? AND start<? GROUP BY status ORDER BY c DESC', a);
      final byKind = await d.rawQuery(
          'SELECT kind k, COUNT(*) c FROM appointments WHERE start>=? AND start<? GROUP BY kind ORDER BY c DESC', a);
      final byEng = await d.rawQuery(
          'SELECT COALESCE(st.name, \'-\') n, COUNT(*) c, SUM(CASE WHEN a.status=\'no_show\' THEN 1 ELSE 0 END) x '
          'FROM appointments a LEFT JOIN staff st ON st.id=a.staff_id WHERE a.start>=? AND a.start<? '
          'GROUP BY a.staff_id ORDER BY c DESC',
          a);
      final total = byStatus.fold(0, (s, r) => s + (r['c'] as int));
      final noShow = byStatus.where((r) => r['s'] == 'no_show').fold(0, (s, r) => s + (r['c'] as int));
      return [
        (tr('schedule'), [
          (tr('total'), '$total'),
          (tr('st_no_show'), '$noShow${_pct(noShow.toDouble(), total.toDouble())}'),
          for (final r in byStatus) (tr('st_${r['s']}'), '${r['c']}'),
        ]),
        (tr('booking_kind'), [for (final r in byKind) (tr('kind_${r['k']}'), '${r['c']}')]),
        (tr('engineer'), [for (final r in byEng) ('${r['n']}', '${r['c']}  ·  ${tr('st_no_show')} ${r['x']}')]),
      ];

    case 'inspections_report':
      final byStatus = await d.rawQuery(
          'SELECT kind k, status s, COUNT(*) c FROM inspections WHERE date>=? AND date<? GROUP BY kind, status', a);
      final failed = await d.rawQuery(
          'SELECT i.name n, i.location l, i.date d, pr.name p FROM inspections i LEFT JOIN projects pr ON pr.id=i.project_id '
          "WHERE i.status='failed' AND i.date>=? AND i.date<? ORDER BY i.date DESC LIMIT 40",
          a);
      final top = await d.rawQuery(
          'SELECT name n, COUNT(*) c FROM inspections WHERE date>=? AND date<? GROUP BY LOWER(name) ORDER BY c DESC LIMIT 20',
          a);
      int count(String kind, String status) =>
          byStatus.where((r) => r['k'] == kind && r['s'] == status).fold(0, (x, r) => x + (r['c'] as int));
      return [
        for (final k in ['test', 'inspection'])
          (tr(k == 'test' ? 'material_tests' : 'inspections'), [
            for (final st in ['requested', 'passed', 'failed']) (tr('is_$st'), '${count(k, st)}'),
          ]),
        (tr('is_failed'), [
          for (final r in failed)
            ('${app.date(DateTime.parse(r['d'] as String))}  ${r['n']}${(r['l'] as String? ?? '').isEmpty ? '' : ' (${r['l']})'}',
                '${r['p'] ?? ''}'),
        ]),
        (tr('most_requested'), [for (final r in top) ('${r['n']}', '${r['c']}')]),
      ];

    case 'retention_report':
      // Retention clients still hold, by client and project: what to claim at handover.
      final rows = await d.rawQuery(
          'SELECT p.name n, pr.name pn, pr.status ps, SUM(s.retention) r, COUNT(*) c FROM sales s '
          'LEFT JOIN parties p ON p.id=s.party_id LEFT JOIN projects pr ON pr.id=s.project_id '
          'WHERE s.voided=0 AND s.retention>0 AND s.retention_released=0 GROUP BY s.party_id, s.project_id ORDER BY r DESC');
      final total = rows.fold(0.0, (x, r) => x + _n(r['r']));
      final released = (await d.rawQuery(
              'SELECT SUM(retention) t FROM sales WHERE voided=0 AND retention_released=1'))
          .first;
      return [
        (tr('retention_report'), [
          (tr('retention_held'), app.money(total)),
          (tr('retention_released'), _m(released['t'])),
        ]),
        (tr('by_project'), [
          for (final r in rows)
            ('${r['n'] ?? '-'}  ·  ${r['pn'] ?? tr('no_project')}${r['ps'] == null ? '' : ' (${tr('ps_${r['ps']}')})'}',
                _m(r['r'])),
        ]),
      ];

    case 'receivables':
    case 'payables':
      final rows = await d.rawQuery(
          'SELECT name, phone, kind, balance FROM parties WHERE kind IN (${kind == 'receivables' ? "'C'" : "'S','B'"}) '
          'AND balance>0.004 ORDER BY balance DESC');
      final total = rows.fold(0.0, (s, r) => s + _n(r['balance']));
      final held = kind == 'receivables'
          ? (await d.rawQuery('SELECT SUM(retention) t FROM sales WHERE voided=0 AND retention_released=0')).first['t']
          : null;
      return [
        (tr(kind), [
          (tr(kind == 'receivables' ? 'clients' : 'suppliers_subs'), '${rows.length}'),
          (tr('total'), app.money(total)),
          if (_n(held) > 0) (tr('retention_held'), _m(held)),
        ]),
        (tr('balance'), [
          for (final r in rows)
            ([
              r['name'],
              if (r['kind'] == 'B') tr('subcontractor'),
              if ((r['phone'] as String? ?? '').isNotEmpty) r['phone'],
            ].join(' · '), _m(r['balance'])),
        ]),
      ];

    case 'inventory_report':
      final byCat = await d.rawQuery(
          "SELECT COALESCE(NULLIF(category,''),'-') c, COUNT(*) n, SUM(stock*cost) k, SUM(stock*price) v "
          'FROM products WHERE active=1 AND track_stock=1 AND stock>0 GROUP BY c ORDER BY k DESC');
      final low = await Db.products(lowOnly: true);
      final out = await d.rawQuery(
          'SELECT COUNT(*) c FROM products WHERE active=1 AND track_stock=1 AND stock<=0');
      final cost = byCat.fold(0.0, (s, r) => s + _n(r['k']));
      final value = byCat.fold(0.0, (s, r) => s + _n(r['v']));
      return [
        (tr('inventory'), [
          (tr('stock_cost'), app.money(cost)),
          (tr('stock_value'), app.money(value)),
          (tr('expected_profit'), app.money(value - cost)),
          (tr('out_of_stock'), '${out.first['c'] ?? 0}'),
        ]),
        (tr('stock_by_cat'), [
          for (final r in byCat) ('${r['c']} (${r['n']})', '${_m(r['k'])}  /  ${_m(r['v'])}'),
        ]),
        (tr('low_stock'), [
          for (final p in low) (p.name, '${app.number(p.stock)}${p.unit == null || p.unit!.isEmpty ? '' : ' ${p.unit}'}'),
        ]),
      ];
  }
  return const [];
}
