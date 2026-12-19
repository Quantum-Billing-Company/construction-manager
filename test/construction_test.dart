import 'dart:convert';
import 'dart:io';

import 'package:construction_manager/app_state.dart';
import 'package:construction_manager/construction.dart';
import 'package:construction_manager/db.dart';
import 'package:construction_manager/models.dart';
import 'package:construction_manager/print_docs.dart';
import 'package:construction_manager/receipt.dart';
import 'package:construction_manager/reports_data.dart';
import 'package:construction_manager/strings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

bool isPdf(List<int> b) => latin1.decode(b.sublist(0, 5)) == '%PDF-';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Its own database file, so other test files can run at the same time.
  setUpAll(() async {
    await initializeDateFormatting();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = Directory.systemTemp.createTempSync('construction');
    Db.overridePath = '${dir.path}/construction.db';
    await app.load();
    await app.set('lang', 'en');
  });

  group('construction rules', () {
    test('retention is a percent of the invoice', () {
      expect(retentionOf(115000, 10), 11500);
      expect(retentionOf(250, 5), 12.5);
      expect(retentionOf(1000, 0), 0);
      expect(retentionOf(0, 10), 0);
      expect(retentionOf(-50, 10), 0);
      expect(retentionOf(1000, 150), 1000, reason: 'never more than the invoice');
    });

    test('Saudi VAT number and ID check digit', () {
      expect(validSaudiVat('300000000000003'), isTrue);
      expect(validSaudiVat(' 310122393500003 '), isTrue);
      expect(validSaudiVat('30000000000003'), isFalse, reason: '14 digits');
      expect(validSaudiVat('300000000000001'), isFalse, reason: 'must end with 3');
      expect(validSaudiVat(null), isFalse);
      expect(validSaudiIdChecksum('1000000008'), isTrue);
      expect(validSaudiIdChecksum('1000000009'), isFalse);
      expect(validSaudiIdChecksum('3000000008'), isFalse);
    });

    test('working days and hours', () {
      final eng = Staff(name: 'Eng', days: [DateTime.sunday, DateTime.monday], from: '07:00', to: '17:00');
      final monday = DateTime(2026, 12, 21); // a Monday
      expect(withinHours(eng, monday.add(const Duration(hours: 7)), 60), isTrue);
      expect(withinHours(eng, monday.add(const Duration(hours: 16, minutes: 30)), 60), isFalse);
      expect(withinHours(eng, monday.add(const Duration(hours: 6)), 30), isFalse);
      expect(withinHours(eng, DateTime(2026, 12, 22, 10), 30), isFalse, reason: 'Tuesday is off');
      final night = Staff(name: 'Night shift', days: [1, 2, 3, 4, 5, 6, 7], from: '20:00', to: '04:00');
      expect(withinHours(night, DateTime(2026, 12, 21, 23, 30), 60), isTrue);
    });

    test('days left and the planned progress', () {
      final now = DateTime(2026, 6, 1, 15);
      expect(daysLeft(DateTime(2026, 6, 11), now), 10);
      expect(daysLeft(DateTime(2026, 5, 30), now), -2);
      expect(daysLeft(null, now), isNull);
      expect(plannedProgress(DateTime(2026, 1, 1), DateTime(2026, 1, 11), DateTime(2026, 1, 6)), 50);
      expect(plannedProgress(DateTime(2026, 1, 1), DateTime(2026, 1, 11), DateTime(2025, 12, 1)), 0);
      expect(plannedProgress(DateTime(2026, 1, 1), DateTime(2026, 1, 11), DateTime(2027, 1, 1)), 100);
      expect(plannedProgress(null, DateTime(2026, 1, 11), now), isNull);
      final p = Project(name: 'X', status: 'active', end: DateTime(2026, 5, 1));
      expect(p.isLate(now), isTrue);
      p.status = 'completed';
      expect(p.isLate(now), isFalse);
    });

    test('VAT on prices with and without it', () async {
      await app.set('tax_mode', 'inclusive');
      await app.set('tax_rate', '15');
      expect(app.applyTax(115), (15.0, 115.0));
      await app.set('tax_mode', 'exclusive');
      expect(app.applyTax(100), (15.0, 115.0));
      await app.set('tax_mode', 'none');
      expect(app.applyTax(100), (0.0, 100.0));
    });

    test('site report figures and worker-days', () {
      final r = SiteReport(date: DateTime(2026, 1, 1), projectId: 1, workers: 12, hours: 10);
      expect(r.manDays, 15);
      r.setMetric('concrete', 42.5);
      expect(r.metric('concrete'), 42.5);
      expect(SiteReport.fromMap({...r.toMap(), 'id': 3}).concrete, 42.5);
      expect(SiteReport(date: DateTime(2026), projectId: 1, workers: 4).manDays, 4, reason: '8 hours by default');
    });

    test('a quotation line and a rate book item', () {
      final w = WorkItem(name: 'Plain concrete C20', unit: 'unit_m3', rate: 320);
      final q = Quotation(date: DateTime(2026, 1, 1), partyId: 1, validDays: 15, items: [
        w.toItem()..qty = 12.5,
        QuoteItem(description: 'Excavation', unit: 'unit_m3', qty: 100, rate: 25),
      ]);
      expect(q.subtotal, 6500);
      expect(q.validUntil, DateTime(2026, 1, 16));
      expect(q.items.first.copy().total, 4000);
    });

    test('every text has English and Arabic', () {
      expect(S.langs, ['en', 'ar']);
      for (final k in S.keys) {
        final all = [for (final l in S.langs) S.t(l, k)];
        expect(all.every((v) => v.isNotEmpty), isTrue, reason: k);
      }
      expect(S.t('ar', 'site_report'), isNot(S.t('en', 'site_report')));
      for (final k in [
        ...Project.types.map((t) => 'pt_$t'),
        ...Project.statuses.map((s) => 'ps_$s'),
        ...Appointment.kinds.map((k) => 'kind_$k'),
        ...Appointment.statuses.map((s) => 'st_$s'),
        ...Quotation.statuses.map((s) => 'qs_$s'),
        ...SiteReport.weathers.map((w) => 'w_$w'),
        ...SiteReport.metricKeys.map((m) => 'm_$m'),
        ...Staff.roles.map((r) => 'role_$r'),
        ...units,
        ...reportKinds,
      ]) {
        expect(S.keys, contains(k));
      }
    });
  });

  group('company database', () {
    late int engineer, worker, client, company, supplier, project, project2;

    setUpAll(() async {
      await app.set('store_name', 'Al Bina Contracting');
      await app.set('store_name_alt', 'البناء للمقاولات');
      engineer = await Db.saveStaff(Staff(name: 'Huda', specialty: 'Civil', license: '12-345', commission: 10));
      worker = await Db.saveStaff(Staff(name: 'Salem', role: 'worker', rate: 200));
      await Db.saveStaff(Staff(name: 'Ahmad', role: 'foreman', rate: 300));
      await Db.saveStaff(Staff(name: 'Mona', role: 'accountant', rate: 500));
      client = await Db.saveParty(Party(kind: 'C', name: 'Omar Ali', phone: '0500000001', nationalId: '1000000008'));
      company = await Db.saveParty(Party(
        kind: 'C',
        name: 'Al Noor Real Estate',
        crNo: '1010101010',
        vatNo: '300000000000003',
        contact: 'Khalid',
        retention: 10,
      ));
      supplier = await Db.saveParty(Party(kind: 'S', name: 'Saudi Readymix'));
      await Db.saveParty(Party(kind: 'B', name: 'Spark Electrical', trade: 'Electrical'));
    });

    test('clients get numbers in order and are found by them', () async {
      final a = await Db.party(client);
      final b = await Db.party(company);
      expect(a!.code, '1');
      expect(b!.code, '2');
      expect(b.retention, 10);
      expect((await Db.party(supplier))!.code, isNull, reason: 'only clients are numbered');
      expect((await Db.parties('C', q: 'Noor')).map((p) => p.id), [company]);
      expect((await Db.clientByNumber('300000000000003'))?.id, company);
      expect((await Db.clientByNumber('1000000008'))?.id, client);
      expect(await Db.clientByNumber('300000000000003', except: company), isNull);
      expect((await Db.parties('B')).single.trade, 'Electrical');
    });

    test('only engineers are offered as engineers', () async {
      final engs = await Db.engineers();
      expect(engs.map((e) => e.name), ['Huda']);
      expect((await Db.staff()).length, 4);
      expect(engs.first.days, [1, 2, 3, 4, 6, 7]);
      expect(engs.first.from, '07:00');
    });

    test('projects get codes and open ones come first', () async {
      final p = Project(
        name: 'Villa Al Nakheel',
        partyId: company,
        location: 'Riyadh, Al Nakheel',
        managerId: engineer,
        start: DateTime.now().subtract(const Duration(days: 30)),
        end: DateTime.now().add(const Duration(days: 150)),
        contractValue: 400000,
      );
      project = await Db.saveProject(p);
      project2 = await Db.saveProject(Project(name: 'Shop fit-out', partyId: client, type: 'fitout', progress: 140));
      await Db.saveProject(Project(name: 'Old warehouse', partyId: client, status: 'completed'));
      expect(p.code, 'P-0001');
      expect(await Db.nextProjectCode(), 'P-0004');
      final back = (await Db.project(project))!;
      expect(back.partyName, 'Al Noor Real Estate');
      expect(back.managerName, 'Huda');
      expect(back.status, 'planning');
      expect((await Db.project(project2))!.progress, 100, reason: 'progress is capped');
      expect((await Db.projects(openOnly: true)).length, 2);
      expect((await Db.projects(q: 'P-0001')).single.id, project);
      expect((await Db.projects(partyId: client)).map((x) => x.name), ['Shop fit-out', 'Old warehouse']);
    });

    test('a site report closes its visit and moves the project on', () async {
      final now = DateTime.now();
      final visit = Appointment(start: now, name: 'Al Noor Real Estate', partyId: company, staffId: engineer, projectId: project);
      await Db.saveAppointment(visit);
      expect((await Db.clash(Appointment(start: now.add(const Duration(minutes: 30)), name: 'x', staffId: engineer)))?.id,
          visit.id);
      final r = SiteReport(
        date: now,
        projectId: project,
        staffId: engineer,
        appointmentId: visit.id,
        weather: 'hot',
        workDone: 'Ground floor columns poured',
        workers: 10,
        hours: 8,
        concrete: 24,
        progress: 35,
        nextVisit: now.add(const Duration(days: 3)),
      );
      await Db.saveSiteReport(r);
      expect((await Db.appointment(visit.id!))!.status, 'done');
      final p = (await Db.project(project))!;
      expect(p.progress, 35);
      expect(p.status, 'active');
      final back = (await Db.lastSiteReport(project))!;
      expect(back.partyName, 'Al Noor Real Estate');
      expect(back.staffName, 'Huda');
      expect(back.concrete, 24);
      expect((await Db.siteReports(partyId: company)).single.id, r.id);

      final (open, bookings, reports, _) = await Db.today();
      expect(open, 2);
      expect(bookings, 1);
      expect(reports, 1);
      // 10 worker-days at the average of the worker's and foreman's rates (250).
      expect(await Db.labourCost(project), 2500);
    });

    test('a quotation keeps its lines in order', () async {
      final q = Quotation(date: DateTime.now(), partyId: company, projectId: project, staffId: engineer, title: 'Villa structure',
          items: [
            QuoteItem(description: 'Excavation', unit: 'unit_m3', qty: 300, rate: 25),
            QuoteItem(description: 'Reinforced concrete C35', unit: 'unit_m3', qty: 180, rate: 950),
          ]);
      await Db.saveQuotation(q);
      q.items.removeLast();
      q.items.add(QuoteItem(description: 'Blockwork 20 cm', unit: 'unit_m2', qty: 900, rate: 55));
      await Db.saveQuotation(q);
      final back = (await Db.quotation(q.id!))!;
      expect(back.items.map((e) => e.description), ['Excavation', 'Blockwork 20 cm']);
      expect(back.subtotal, 57000);
      expect(back.partyName, 'Al Noor Real Estate');
      expect(back.projectName, 'Villa Al Nakheel');
      expect((await Db.quotations(q: 'blockwork')).map((x) => x.id), [q.id]);
      await Db.setQuotationStatus(q.id!, 'accepted');
      expect((await Db.quotations(status: 'accepted')).single.id, q.id);

      await Db.saveWorkItem(WorkItem(name: 'Plain concrete C20', unit: 'unit_m3', rate: 320, category: 'Concrete'));
      expect((await Db.workItems(q: 'concrete')).single.toItem().rate, 320);
    });

    test('tests and inspections and their results', () async {
      final r = (await Db.lastSiteReport(project))!;
      final cubes = Inspection(date: DateTime.now(), projectId: project, staffId: engineer, reportId: r.id,
          name: 'Concrete cube test (28 days)', location: 'Ground floor columns');
      final rebar = Inspection(date: DateTime.now(), projectId: project, reportId: r.id, kind: 'inspection', name: 'Slab rebar before pour');
      await Db.saveInspection(cubes);
      await Db.saveInspection(rebar);
      expect((await Db.inspections(done: false)).length, 2);
      cubes
        ..status = 'passed'
        ..result = '36.5 MPa'
        ..resultDate = DateTime.now();
      await Db.saveInspection(cubes);
      expect((await Db.inspections(done: true)).single.result, '36.5 MPa');
      expect((await Db.inspections(partyId: company)).length, 2);
      expect(await Db.inspectionNames('test'), ['Concrete cube test (28 days)']);
    });

    test('a progress invoice with retention, project costs and release at handover', () async {
      final id = await Db.saveSale(Sale(
        date: DateTime.now(),
        partyId: company,
        projectId: project,
        staffId: engineer,
        subtotal: 100000,
        tax: 15000,
        total: 115000,
        paid: 50000,
        retention: retentionOf(115000, 10),
        items: [
          SaleItem(name: 'Progress payment 25%', qty: 1, price: 99000, cost: 0, staffId: engineer, commissionPct: 10),
          SaleItem(name: 'Rebar 16 mm', qty: 10, price: 100, cost: 60),
        ],
      ));
      final s = (await Db.sale(id))!;
      expect(s.staffName, 'Huda');
      expect(s.projectName, 'Villa Al Nakheel');
      expect(s.heldRetention, 11500);
      expect(s.due, 53500);
      expect((await Db.party(company))!.balance, 53500);
      final ledger = await Db.partyLedger((await Db.party(company))!);
      expect(ledger.single['amount'], 103500, reason: 'retention is not asked for yet');
      expect(isPdf(await invoiceA4Pdf(s)), isTrue);
      expect(isPdf(await receiptPdf(s)), isTrue);

      await Db.savePurchase(
          Purchase(date: DateTime.now(), partyId: supplier, projectId: project, total: 4000, paid: 4000,
              items: [PurchaseItem(name: 'Readymix C35', qty: 4, cost: 1000)]),
          updateCost: false);
      await Db.saveExpense(Expense(date: DateTime.now(), category: 'Equipment rent', amount: 1000, projectId: project));
      final m = await Db.projectMoney(project);
      expect(m.contract, 400000);
      expect(m.invoiced, 100000);
      expect(m.collected, 50000);
      expect(m.retention, 11500);
      expect(m.materials, 600);
      expect(m.purchases, 4000);
      expect(m.expenses, 1000);
      expect(m.labour, 2500);
      expect(m.cost, 8100);
      expect(m.profit, 91900);
      expect(m.toInvoice, 300000);
      expect((await Db.projectPurchases(project)).single.projectName, 'Villa Al Nakheel');
      expect((await Db.projectExpenses(project)).single.amount, 1000);

      final all = (DateTime(2000), DateTime.now().add(const Duration(days: 1)));
      final ret = rowsOf(await reportSections('retention_report', all.$1, all.$2));
      expect(ret.keys.any((k) => k.contains('Al Noor Real Estate') && k.contains('Villa Al Nakheel')), isTrue);
      final eng = rowsOf(await reportSections('engineer_report', all.$1, all.$2));
      expect(eng.keys, contains('${tr('site_reports')}/Huda'));
      expect(eng.keys, contains('${tr('commissions')}/Huda'));

      expect(await Db.releaseProjectRetention(project), 11500);
      expect(await Db.releaseProjectRetention(project), 0, reason: 'released once');
      expect((await Db.party(company))!.balance, 65000);
      expect((await Db.projectMoney(project)).retention, 0);

      await Db.voidSale(id);
      expect((await Db.party(company))!.balance, 0);
      expect((await Db.projectMoney(project)).invoiced, 0);
    });

    test('printouts build in English and Arabic', () async {
      final q = (await Db.quotations(projectId: project)).single;
      final r = (await Db.lastSiteReport(project))!;
      final tests = await Db.inspections(reportId: r.id);
      final p = (await Db.project(project))!;
      for (final lang in ['en', 'ar']) {
        await app.set('print_lang', lang);
        expect(isPdf(await quotationPdf(q)), isTrue, reason: lang);
        expect(isPdf(await siteReportPdf(r, tests: tests)), isTrue, reason: lang);
        expect(isPdf(await inspectionRequestPdf(tests)), isTrue, reason: lang);
        expect(isPdf(await inspectionResultPdf(tests.firstWhere((o) => o.done))), isTrue, reason: lang);
        expect(isPdf(await projectStatementPdf(p)), isTrue, reason: lang);
        expect(isPdf(await projectStatementPdf(p, withCosts: true)), isTrue, reason: lang);
      }
      // A long bill of quantities runs over several pages.
      final long = Quotation(date: DateTime.now(), partyId: client, items: [
        for (var i = 0; i < 80; i++) QuoteItem(description: 'بند رقم $i - Item $i', unit: 'unit_m2', qty: 10, rate: 12.5),
      ]);
      expect(isPdf(await quotationPdf(long)), isTrue);
      await app.set('print_lang', '');
    });

    test('every report builds', () async {
      final from = DateTime(2000);
      final to = DateTime.now().add(const Duration(days: 1));
      for (final kind in ['financial_summary', ...reportKinds]) {
        final s = await reportSections(kind, from, to);
        expect(s, isNotEmpty, reason: kind);
        expect(isPdf(await reportPdf(reportTitle(kind, from, to), s)), isTrue, reason: kind);
      }
      final pr = rowsOf(await reportSections('projects_report', from, to));
      expect(pr.keys.any((k) => k.startsWith('${tr('by_project')}/P-0001 Villa Al Nakheel')), isTrue);
      final ins = rowsOf(await reportSections('inspections_report', from, to));
      expect(ins['${tr('material_tests')}/${tr('is_passed')}'], '1');
    });

    test('records with history are not deleted', () async {
      expect(await Db.deleteParty(company), isFalse);
      final temp = await Db.saveParty(Party(kind: 'C', name: 'Temp'));
      expect(await Db.deleteParty(temp), isTrue);
      expect(await Db.deleteProject(project), isFalse, reason: 'it has invoices');
      await Db.saveSiteReport(SiteReport(date: DateTime.now(), projectId: project2, staffId: worker, workers: 3));
      expect(await Db.deleteProject(project2), isTrue);
      expect(await Db.siteReports(projectId: project2), isEmpty);
    });

    test('deleting a site report keeps tests with a result', () async {
      final r = (await Db.lastSiteReport(project))!;
      await Db.deleteSiteReport(r.id!);
      expect(await Db.siteReport(r.id!), isNull);
      final left = await Db.inspections(projectId: project);
      expect(left.map((o) => o.name), ['Concrete cube test (28 days)'], reason: 'a test with a result stays');
      expect(left.single.reportId, isNull);
    });
  });
}

Map<String, String> rowsOf(List<Section> sections) => {
      for (final s in sections)
        for (final r in s.$2) '${s.$1}/${r.$1}': r.$2,
    };
