// Store and website screenshots: fills a demo construction company and opens
// the main screens. Run by .github/workflows/screenshots.yml with
// --dart-define=SHOT_LANG=en or ar.
import 'dart:io';

import 'package:construction_manager/app_state.dart';
import 'package:construction_manager/db.dart';
import 'package:construction_manager/main.dart';
import 'package:construction_manager/models.dart';
import 'package:construction_manager/update_check.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

const lang = String.fromEnvironment('SHOT_LANG', defaultValue: 'en');

Future<void> seed() async {
  final ar = lang == 'ar';
  String s(String en, String a) => ar ? a : en;
  await app.set('lang', lang);
  await app.set('store_name', s('Al Bina Contracting', 'البناء للمقاولات'));
  await app.set('country', 'SA');
  await app.set('currency', s('SAR', 'ر.س'));
  await app.set('tax_mode', 'exclusive');
  await app.set('tax_rate', '15');
  await app.set('multi_engineer', '1');
  final eng = Staff(name: s('Eng. Sara Al-Harbi', 'م. سارة الحربي'), specialty: s('Civil', 'مدني'), license: 'SCE-48211');
  final eng2 = Staff(name: s('Eng. Khalid Al-Dosari', 'م. خالد الدوسري'), specialty: s('Electrical', 'كهرباء'));
  await Db.saveStaff(eng);
  await Db.saveStaff(eng2);
  await Db.saveStaff(Staff(name: s('Salem Ahmed', 'سالم أحمد'), role: 'foreman', rate: 300));
  await Db.saveStaff(Staff(name: s('Rafiq Islam', 'رفيق إسلام'), role: 'worker', rate: 150));
  await app.set('engineer_id', '${eng.id}');

  final supplier = Party(kind: 'S', name: s('Saudi Readymix', 'الخرسانة الجاهزة السعودية'));
  await Db.saveParty(supplier);
  await Db.saveParty(Party(kind: 'B', name: s('Spark Electrical', 'سبارك للأعمال الكهربائية'), trade: s('Electrical', 'كهرباء')));
  for (final w in [
    WorkItem(name: s('Excavation', 'حفر'), unit: 'unit_m3', rate: 25, category: s('Earthworks', 'أعمال ترابية')),
    WorkItem(name: s('Reinforced concrete C35', 'خرسانة مسلحة C35'), unit: 'unit_m3', rate: 950, category: s('Concrete', 'خرسانة')),
    WorkItem(name: s('Blockwork 20 cm', 'بلوك 20 سم'), unit: 'unit_m2', rate: 55, category: s('Masonry', 'مباني')),
  ]) {
    await Db.saveWorkItem(w);
  }

  final clients = [
    (s('Al Noor Real Estate', 'النور للتطوير العقاري'), '0551234567', '300000000000003', s('Omar Al-Qahtani', 'عمر القحطاني'), 10.0),
    (s('Fatimah Al-Zahrani', 'فاطمة الزهراني'), '0559876543', null, null, 5.0),
    (s('Gulf Retail Co.', 'شركة الخليج للتجزئة'), '0503344556', '310122393500003', s('Noura Al-Otaibi', 'نورة العتيبي'), 10.0),
    (s('Khalid Al-Shehri', 'خالد الشهري'), '0541122334', null, null, 0.0),
  ];
  final parties = <Party>[];
  for (final x in clients) {
    final p = Party(kind: 'C', name: x.$1, phone: x.$2, vatNo: x.$3, contact: x.$4, retention: x.$5);
    await Db.saveParty(p);
    parties.add(p);
  }

  final now = DateTime.now();
  final day = DateTime(now.year, now.month, now.day);
  final projects = [
    Project(name: s('Villa Al Nakheel', 'فيلا النخيل'), partyId: parties[0].id, location: s('Riyadh, Al Nakheel', 'الرياض، النخيل'),
        status: 'active', managerId: eng.id, start: day.subtract(const Duration(days: 90)), end: day.add(const Duration(days: 150)),
        contractValue: 1250000, progress: 42),
    Project(name: s('Duplex renovation', 'ترميم دوبلكس'), partyId: parties[1].id, type: 'renovation', status: 'active',
        managerId: eng2.id, start: day.subtract(const Duration(days: 40)), end: day.subtract(const Duration(days: 2)),
        contractValue: 180000, progress: 85),
    Project(name: s('Showroom fit-out', 'تشطيب معرض'), partyId: parties[2].id, type: 'fitout', status: 'planning',
        managerId: eng.id, start: day.add(const Duration(days: 10)), end: day.add(const Duration(days: 70)), contractValue: 460000),
    Project(name: s('Warehouse slab', 'بلاطة مستودع'), partyId: parties[3].id, type: 'industrial', status: 'completed',
        managerId: eng2.id, contractValue: 95000, progress: 100),
  ];
  for (final p in projects) {
    await Db.saveProject(p);
  }
  final villa = projects.first;

  final kinds = ['site_visit', 'meeting', 'inspection', 'delivery'];
  for (final (i, p) in projects.take(3).indexed) {
    await Db.saveAppointment(Appointment(
      start: day.add(Duration(hours: 8 + 2 * i)),
      partyId: p.partyId,
      name: parties[i].name,
      projectId: p.id,
      staffId: p.managerId,
      kind: kinds[i],
      title: [s('Slab pour level 2', 'صب سقف الدور الثاني'), s('Progress review', 'مراجعة الإنجاز'), s('Site handover', 'استلام الموقع')][i],
    ));
  }
  await Db.saveAppointment(Appointment(
      start: day.add(const Duration(days: 1, hours: 9)), name: parties[0].name, partyId: parties[0].id, projectId: villa.id,
      staffId: eng.id, kind: 'delivery', title: s('Rebar delivery', 'توريد حديد')));

  for (var i = 6; i >= 0; i -= 2) {
    await Db.saveSiteReport(SiteReport(
      date: day.subtract(Duration(days: i)).add(const Duration(hours: 15)),
      projectId: villa.id!,
      staffId: eng.id,
      weather: i == 0 ? 'hot' : 'sunny',
      workDone: s('Level 2 columns and slab formwork', 'أعمدة الدور الثاني وشدة السقف'),
      materials: s('Rebar 16 mm, 12 t', 'حديد 16 مم، 12 طن'),
      safety: s('Toolbox talk held', 'تم عقد اجتماع السلامة'),
      workers: 22.0 + i,
      engineers: 2,
      equipment: 3,
      hours: 9,
      temp: 39,
      concrete: i == 0 ? 64 : null,
      progress: 42.0 - i,
    ));
  }
  await Db.saveInspection(Inspection(
      date: day, projectId: villa.id!, name: 'Concrete cube test (28 days)', location: s('Level 1 slab', 'سقف الدور الأول')));
  await Db.saveInspection(Inspection(
      date: day.subtract(const Duration(days: 1)), projectId: villa.id!, kind: 'inspection', name: 'Slab rebar before pour',
      status: 'passed', result: s('Approved by consultant', 'معتمد من الاستشاري'), resultDate: day));
  await Db.saveInspection(Inspection(
      date: day.subtract(const Duration(days: 3)), projectId: projects[1].id!, name: 'Pressure test (plumbing)', status: 'failed',
      result: s('Leak at the second floor', 'تسريب في الدور الثاني')));

  await Db.saveQuotation(Quotation(date: day.subtract(const Duration(days: 5)), partyId: parties[2].id!, projectId: projects[2].id,
      title: s('Showroom fit-out', 'تشطيب معرض'), status: 'sent', items: [
    QuoteItem(description: s('Gypsum ceiling', 'أسقف جبس'), unit: 'unit_m2', qty: 620, rate: 85),
    QuoteItem(description: s('Porcelain flooring', 'أرضيات بورسلان'), unit: 'unit_m2', qty: 580, rate: 140),
  ]));
  await Db.saveQuotation(Quotation(date: day.subtract(const Duration(days: 20)), partyId: parties[0].id!, projectId: villa.id,
      title: s('Annex works', 'أعمال الملحق'), status: 'accepted', items: [
    QuoteItem(description: s('Excavation', 'حفر'), unit: 'unit_m3', qty: 300, rate: 25),
    QuoteItem(description: s('Reinforced concrete C35', 'خرسانة مسلحة C35'), unit: 'unit_m3', qty: 180, rate: 950),
  ]));

  await Db.saveSale(Sale(
    date: day.subtract(const Duration(days: 10)),
    partyId: parties[0].id,
    projectId: villa.id,
    staffId: eng.id,
    subtotal: 375000,
    tax: 56250,
    total: 431250,
    paid: 388125,
    method: 'transfer',
    retention: 43125,
    items: [SaleItem(name: s('Progress payment 30%', 'دفعة إنجاز 30%'), qty: 1, price: 375000, cost: 0)],
  ));
  await Db.savePurchase(
      Purchase(date: day.subtract(const Duration(days: 6)), partyId: supplier.id, projectId: villa.id, total: 18400, paid: 18400,
          items: [PurchaseItem(name: 'Readymix C35', qty: 64, cost: 287.5)]),
      updateCost: false);
  await Db.saveExpense(Expense(date: day.subtract(const Duration(days: 2)), category: s('Equipment rent', 'إيجار معدات'),
      amount: 3500, projectId: villa.id));
  await app.set('onboarded', '1');
}

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('store screens $lang', (t) async {
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/store_shots_$lang.db');
    if (f.existsSync()) f.deleteSync();
    Db.overridePath = f.path;
    await app.load();
    await seed();

    await t.pumpWidget(const ConstructionApp());
    await binding.convertFlutterSurfaceToImage();

    Future<void> settle() async {
      for (var i = 0; i < 20; i++) {
        await t.pump(const Duration(milliseconds: 150));
      }
    }

    var n = 0;
    Future<void> shot(String name) async {
      await settle();
      n++;
      await binding.takeScreenshot('${lang}_${n.toString().padLeft(2, '0')}_$name');
    }

    Future<void> home() async {
      navKey.currentState?.popUntil((r) => r.isFirst);
      await settle();
    }

    Future<bool> open(String label) async {
      final f = find.text(label);
      if (f.evaluate().isEmpty) return false;
      await t.tap(f.last);
      return true;
    }

    await shot('home');
    if (await open(tr('projects'))) {
      await shot('projects');
      if (await open('${lang == 'ar' ? 'فيلا النخيل' : 'Villa Al Nakheel'}  ·  P-0001')) await shot('project');
    }
    await home();
    for (final (k, name) in [
      ('site_reports', 'site_report'),
      ('quotations', 'quotations'),
      ('schedule', 'schedule'),
      ('tests_inspections', 'inspections'),
      ('clients', 'clients'),
      ('reports', 'reports'),
    ]) {
      if (await open(tr(k))) await shot(name);
      await home();
    }
  });
}
