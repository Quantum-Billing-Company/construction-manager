import 'dart:io';

import 'package:construction_manager/app_state.dart';
import 'package:construction_manager/db.dart';
import 'package:construction_manager/models.dart';
import 'package:construction_manager/screens/appointments.dart';
import 'package:construction_manager/screens/clients.dart';
import 'package:construction_manager/screens/expenses.dart';
import 'package:construction_manager/screens/home.dart';
import 'package:construction_manager/screens/inspections.dart';
import 'package:construction_manager/screens/invoices.dart';
import 'package:construction_manager/screens/onboarding.dart';
import 'package:construction_manager/screens/parties.dart';
import 'package:construction_manager/screens/projects.dart';
import 'package:construction_manager/screens/purchases.dart';
import 'package:construction_manager/screens/quotations.dart';
import 'package:construction_manager/screens/reports.dart';
import 'package:construction_manager/screens/sell.dart';
import 'package:construction_manager/screens/settings.dart';
import 'package:construction_manager/screens/site_reports.dart';
import 'package:construction_manager/screens/staff.dart';
import 'package:construction_manager/screens/work_items.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Opens every main screen, in English and Arabic, on a phone and a wide
/// screen, with data in the database: a layout overflow or an exception
/// while building fails the test.
void main() {
  late Party client;
  late Staff engineer;
  late Project project;
  late int saleId, reportId, quoteId;
  late Cart cart;

  setUpAll(() async {
    await initializeDateFormatting();
    PackageInfo.setMockInitialValues(
        appName: 'Quantum Construction', packageName: 'construction_manager', version: '1.0.0', buildNumber: '1', buildSignature: '');
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = Directory.systemTemp.createTempSync('screens');
    Db.overridePath = '${dir.path}/screens.db';
    await app.load();
    await app.set('store_name', 'Al Bina Contracting');
    await app.set('onboarded', '1');
    await app.set('sound', '0');
    await app.set('country', 'SA');
    await app.set('multi_engineer', '1');
    engineer = Staff(name: 'Huda Alharbi', specialty: 'Civil engineering', license: 'SCE-12345', commission: 5);
    await Db.saveStaff(engineer);
    await Db.saveStaff(Staff(name: 'Khalid', specialty: 'Electrical'));
    await Db.saveStaff(Staff(name: 'Salem', role: 'worker', rate: 180));
    await app.set('engineer_id', '${engineer.id}');
    client = Party(
      kind: 'C',
      name: 'Al Noor Real Estate Development Company',
      phone: '0500000001',
      crNo: '1010101010',
      vatNo: '300000000000003',
      contact: 'Omar Abdullah Alqahtani',
      address: 'King Fahd Road, Riyadh',
      retention: 10,
    );
    await Db.saveParty(client);
    final supplier = await Db.saveParty(Party(kind: 'S', name: 'Saudi Readymix'));
    await Db.saveParty(Party(kind: 'B', name: 'Spark Electrical Contracting', trade: 'Electrical'));
    await Db.saveProduct(Product(name: 'Rebar 16 mm (ton)', price: 3200, cost: 2800, stock: 12));
    await Db.saveWorkItem(WorkItem(name: 'Reinforced concrete C35 for columns and slabs', unit: 'unit_m3', rate: 950, category: 'Concrete'));
    final now = DateTime.now();
    project = Project(
      name: 'Villa Al Nakheel, two floors and annex',
      partyId: client.id,
      location: 'Riyadh, Al Nakheel district',
      managerId: engineer.id,
      status: 'active',
      start: now.subtract(const Duration(days: 60)),
      end: now.add(const Duration(days: 120)),
      contractValue: 1250000,
      progress: 28,
      permitNo: '4410-23',
    );
    await Db.saveProject(project);
    final visit = Appointment(start: now, name: client.name, partyId: client.id, staffId: engineer.id, projectId: project.id, title: 'Slab pour level 1');
    await Db.saveAppointment(visit);
    await Db.saveAppointment(Appointment(start: now.add(const Duration(hours: 2)), name: 'Mona', staffId: engineer.id, kind: 'meeting'));
    reportId = await Db.saveSiteReport(SiteReport(
      date: now,
      projectId: project.id!,
      staffId: engineer.id,
      weather: 'hot',
      workDone: 'Level 1 slab poured, 64 m³',
      issues: 'Pump arrived an hour late',
      workers: 24,
      engineers: 2,
      equipment: 3,
      hours: 10,
      temp: 41,
      concrete: 64,
      progress: 30,
    ));
    await Db.saveInspection(Inspection(date: now, projectId: project.id!, reportId: reportId, name: 'Concrete cube test (28 days)', location: 'Level 1 slab'));
    await Db.saveInspection(Inspection(
        date: now, projectId: project.id!, kind: 'inspection', name: 'Slab rebar before pour', status: 'passed', result: 'Approved by consultant'));
    quoteId = await Db.saveQuotation(Quotation(date: now, partyId: client.id!, projectId: project.id, title: 'Annex works', items: [
      QuoteItem(description: 'Excavation', unit: 'unit_m3', qty: 300, rate: 25),
      QuoteItem(description: 'Reinforced concrete C35', unit: 'unit_m3', qty: 180, rate: 950, note: 'Including formwork'),
    ]));
    saleId = await Db.saveSale(Sale(
      date: now,
      partyId: client.id,
      projectId: project.id,
      staffId: engineer.id,
      subtotal: 250000,
      tax: 37500,
      total: 287500,
      paid: 200000,
      retention: 28750,
      items: [SaleItem(name: 'Progress payment 20%', qty: 1, price: 250000, cost: 0)],
    ));
    await Db.savePurchase(
        Purchase(date: now, partyId: supplier, projectId: project.id, total: 18400, paid: 10000,
            items: [PurchaseItem(name: 'Readymix C35', qty: 64, cost: 287.5)]),
        updateCost: false);
    await Db.saveExpense(Expense(date: now, category: 'Equipment rent', amount: 3500, projectId: project.id, note: 'Concrete pump'));
    await app.set('tax_mode', 'exclusive');
    await app.set('tax_rate', '15');
    cart = Cart();
    await cart.setProject(project);
    cart.setStaff(engineer);
    cart.add(Product(name: 'Site supervision - December', price: 200, trackStock: false));
  });

  final screens = <String, Widget Function()>{
    'home': () => const HomeScreen(),
    'onboarding': () => const OnboardingScreen(),
    'clients': () => const ClientsScreen(),
    'client': () => ClientScreen(id: client.id!),
    'client form': () => ClientForm(client: client),
    'projects': () => const ProjectsScreen(),
    'project': () => ProjectScreen(id: project.id!),
    'project form': () => ProjectForm(project: project),
    'site reports': () => const SiteReportsScreen(),
    'site report': () => SiteReportScreen(project: project, reportId: reportId),
    'new site report': () => SiteReportScreen(project: project),
    'inspections': () => const InspectionsScreen(),
    'inspection form': () => InspectionForm(project: project, reportId: reportId),
    'quotations': () => const QuotationsScreen(),
    'quotation': () => QuotationScreen(id: quoteId),
    'new quotation': () => QuotationScreen(client: client, project: project),
    'rate book': () => const WorkItemsScreen(),
    'schedule': () => const AppointmentsScreen(),
    'booking form': () => AppointmentForm(day: DateTime.now(), client: client, project: project),
    'bill': () => SellScreen(customer: client, staff: engineer, project: project),
    'checkout': () => CheckoutScreen(cart: cart),
    'invoice': () => InvoiceScreen(id: saleId),
    'invoices': () => const InvoicesScreen(),
    'purchase form': () => PurchaseForm(project: project),
    'expenses': () => const ExpensesScreen(),
    'staff': () => const StaffScreen(),
    'staff form': () => StaffForm(staff: engineer),
    'suppliers': () => const PartiesScreen(kind: 'S'),
    'subcontractors': () => const PartiesScreen(kind: 'B'),
    'reports': () => const ReportsScreen(),
    'settings': () => const SettingsScreen(),
  };

  for (final lang in ['en', 'ar']) {
    for (final size in [const Size(400, 860), const Size(1280, 860)]) {
      for (final e in screens.entries) {
        testWidgets('${e.key} • $lang • ${size.width.toInt()}', (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.runAsync(() async {
            await app.set('lang', lang);
            await tester.pumpWidget(MaterialApp(
              locale: Locale(lang),
              supportedLocales: const [Locale('en'), Locale('ar')],
              localizationsDelegates: const [
                GlobalMaterialLocalizations.delegate,
                GlobalWidgetsLocalizations.delegate,
                GlobalCupertinoLocalizations.delegate,
              ],
              home: e.value(),
            ));
            // Let the screen's database reads finish.
            for (var i = 0; i < 6; i++) {
              await Future<void>.delayed(const Duration(milliseconds: 60));
              await tester.pump();
            }
          });
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(find.byType(Scaffold), findsWidgets);
        });
      }
    }
  }

  test('the bill: the project brings its client and the client holds back retention', () {
    // 200 + 15% VAT = 230; the client holds back 10% (23) until handover.
    expect(cart.customer?.id, client.id);
    expect(cart.project?.id, project.id);
    expect(cart.tax, 30);
    expect(cart.total, 230);
    expect(cart.retention, 23);
    expect(cart.dueNow, 207);
    cart.retentionPct = 0;
    expect(cart.dueNow, 230);
    cart.retentionPct = 10;
  });

  Future<void> openTabs(WidgetTester tester, Widget screen, int tabs) async {
    tester.view.physicalSize = const Size(400, 860);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await app.set('lang', 'en');
      await tester.pumpWidget(MaterialApp(home: screen));
      for (var i = 0; i < 8; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 60));
        await tester.pump();
      }
    });
    expect(find.byType(Tab), findsNWidgets(tabs));
    for (var tab = 1; tab < tabs; tab++) {
      await tester.ensureVisible(find.byType(Tab).at(tab));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Tab).at(tab));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: 'tab $tab');
    }
  }

  testWidgets('the project opens each tab', (tester) => openTabs(tester, ProjectScreen(id: project.id!), 7));
  testWidgets('the client opens each tab', (tester) => openTabs(tester, ClientScreen(id: client.id!), 5));
}
