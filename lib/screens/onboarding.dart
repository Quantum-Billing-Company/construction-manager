import 'package:flutter/material.dart';

import '../app_state.dart';
import '../db.dart';
import '../models.dart';
import '../strings.dart';
import '../widgets.dart';
import 'home.dart';
import 'settings.dart' show countries;

/// First run: the company, its engineer (or that there are several) and sample data.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _name = TextEditingController();
  final _engineer = TextEditingController();
  final _specialty = TextEditingController();
  final _license = TextEditingController();
  final _currency = TextEditingController(text: app.currency);
  String _country = app.lang == 'ar' ? 'SA' : '';
  bool _multi = false;
  bool _sample = true;
  bool _busy = false;

  Future<void> _start() async {
    if (_busy) return;
    if (_engineer.text.trim().isEmpty) {
      toast(context, tr('engineer_name_needed'));
      return;
    }
    setState(() => _busy = true);
    await app.set('store_name', _name.text.trim());
    await app.set('currency', _currency.text.trim().isEmpty ? app.currency : _currency.text.trim());
    await app.set('country', _country);
    await app.set('multi_engineer', _multi ? '1' : '0');
    // Saudi contractors charge 15% VAT on top of contract prices.
    if (_country == 'SA' && app.taxMode == TaxMode.none) {
      await app.set('tax_mode', 'exclusive');
      await app.set('tax_rate', '15');
    }
    final eng = Staff(
      name: _engineer.text.trim(),
      specialty: _specialty.text.trim(),
      license: _license.text.trim(),
    );
    await Db.saveStaff(eng);
    await app.set('engineer_id', '${eng.id}');
    if (_sample) await _addSamples();
    await app.set('onboarded', '1');
    if (!mounted) return;
    Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => const HomeScreen()));
  }

  /// A few materials, services and rate-book items to try the app with.
  Future<void> _addSamples() async {
    final ar = app.rtl;
    final materials = ar ? 'مواد بناء' : 'Building materials';
    final services = ar ? 'خدمات' : 'Services';
    final hire = ar ? 'تأجير معدات' : 'Equipment hire';
    final items = [
      (ar ? 'خرسانة جاهزة C30' : 'Ready-mix concrete C30', materials, ar ? 'م³' : 'm³', 260.0, 220.0, true),
      (ar ? 'حديد تسليح 16 مم' : 'Rebar 16 mm', materials, ar ? 'طن' : 'ton', 2900.0, 2650.0, true),
      (ar ? 'بلوك أسمنتي 20 سم' : 'Concrete block 20 cm', materials, ar ? 'حبة' : 'no.', 3.5, 2.6, true),
      (ar ? 'أسمنت بورتلاندي' : 'Portland cement', materials, ar ? 'كيس' : 'bag', 18.0, 15.0, true),
      (ar ? 'حفار مع مشغل' : 'Excavator with operator', hire, ar ? 'يوم' : 'day', 1800.0, 1400.0, false),
      (ar ? 'رافعة شوكية' : 'Forklift', hire, ar ? 'يوم' : 'day', 650.0, 500.0, false),
      (ar ? 'إشراف هندسي' : 'Engineering supervision', services, ar ? 'شهر' : 'month', 8000.0, 0.0, false),
      (ar ? 'تصميم معماري' : 'Architectural design', services, ar ? 'مقطوعية' : 'lump sum', 15000.0, 0.0, false),
    ];
    for (final i in items) {
      await Db.saveProduct(Product(
        name: i.$1,
        category: i.$2,
        unit: i.$3,
        price: i.$4,
        cost: i.$5,
        trackStock: i.$6,
        stock: i.$6 ? 50 : 0,
        lowStock: i.$6 ? 5 : 0,
      ));
    }
    String p(String k) => app.tIn(app.printLang, k);
    final civil = ar ? 'أعمال مدنية' : 'Civil works';
    final finishing = ar ? 'تشطيبات' : 'Finishing';
    final mep = ar ? 'كهرباء وسباكة' : 'MEP';
    final book = [
      WorkItem(name: ar ? 'حفر وردم' : 'Excavation and backfill', unit: p('unit_m3'), rate: 35, category: civil),
      WorkItem(name: ar ? 'خرسانة مسلحة للأساسات' : 'Reinforced concrete footings', unit: p('unit_m3'), rate: 1150, category: civil),
      WorkItem(name: ar ? 'خرسانة مسلحة للأعمدة والأسقف' : 'Reinforced concrete columns and slabs', unit: p('unit_m3'), rate: 1350, category: civil),
      WorkItem(name: ar ? 'مباني بلوك 20 سم' : 'Blockwork 20 cm', unit: p('unit_m2'), rate: 75, category: civil),
      WorkItem(name: ar ? 'عزل مائي للأسطح' : 'Roof waterproofing', unit: p('unit_m2'), rate: 55, category: finishing),
      WorkItem(name: ar ? 'لياسة داخلية' : 'Internal plaster', unit: p('unit_m2'), rate: 28, category: finishing),
      WorkItem(name: ar ? 'دهانات داخلية' : 'Internal painting', unit: p('unit_m2'), rate: 22, category: finishing),
      WorkItem(name: ar ? 'بلاط بورسلان' : 'Porcelain tiling', unit: p('unit_m2'), rate: 95, category: finishing),
      WorkItem(name: ar ? 'تمديدات كهربائية' : 'Electrical wiring', unit: p('unit_ls'), rate: 25000, category: mep),
      WorkItem(name: ar ? 'تمديدات سباكة' : 'Plumbing installation', unit: p('unit_ls'), rate: 18000, category: mep),
    ];
    for (final w in book) {
      await Db.saveWorkItem(w);
    }
    await Db.saveParty(Party(kind: 'S', name: ar ? 'مصنع الخرسانة الجاهزة (مثال)' : 'Ready-mix plant (sample)'));
    await Db.saveParty(Party(
        kind: 'B', name: ar ? 'مقاول الكهرباء (مثال)' : 'Electrical subcontractor (sample)', trade: ar ? 'كهرباء' : 'Electrical'));
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    const gap = SizedBox(height: 12);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(padding: const EdgeInsets.all(24), children: [
              const SizedBox(height: 16),
              const Center(child: IconBadge(Icons.foundation_rounded, Color(0xFFE65100), size: 96)),
              const SizedBox(height: 12),
              Text(tr('welcome'), textAlign: TextAlign.center, style: Theme.of(context).textTheme.headlineMedium),
              Text(tr('tagline'), textAlign: TextAlign.center, style: TextStyle(color: cs.primary)),
              const SizedBox(height: 8),
              Text(tr('welcome_text'), textAlign: TextAlign.center),
              const SizedBox(height: 24),
              DropdownButtonFormField<String>(
                initialValue: app.lang,
                decoration: InputDecoration(labelText: tr('language'), prefixIcon: const Icon(Icons.language_rounded)),
                items: [for (final e in S.names.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
                onChanged: (v) async {
                  if (v == null) return;
                  await app.set('lang', v);
                  _currency.text = app.currency;
                  setState(() {});
                },
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _name,
                decoration: InputDecoration(labelText: tr('store_name'), prefixIcon: const Icon(Icons.business_rounded)),
              ),
              gap,
              TextField(
                controller: _engineer,
                decoration:
                    InputDecoration(labelText: tr('engineer_name'), prefixIcon: const Icon(Icons.engineering_rounded)),
              ),
              gap,
              Row(children: [
                Expanded(
                    child: TextField(
                        controller: _specialty,
                        decoration: InputDecoration(labelText: tr('discipline'), hintText: tr('discipline_hint')))),
                const SizedBox(width: 8),
                Expanded(child: TextField(controller: _license, decoration: InputDecoration(labelText: tr('license_no')))),
              ]),
              gap,
              SegmentedButton<bool>(
                segments: [
                  ButtonSegment(value: false, label: Text(tr('one_engineer')), icon: const Icon(Icons.person_rounded)),
                  ButtonSegment(value: true, label: Text(tr('several_engineers')), icon: const Icon(Icons.groups_rounded)),
                ],
                selected: {_multi},
                onSelectionChanged: (s) => setState(() => _multi = s.first),
              ),
              if (_multi)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(tr('several_engineers_hint'), style: TextStyle(fontSize: 12, color: cs.outline)),
                ),
              gap,
              Row(children: [
                Expanded(
                  flex: 3,
                  child: DropdownButtonFormField<String>(
                    initialValue: _country,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: tr('country'), prefixIcon: const Icon(Icons.flag_rounded)),
                    items: [
                      for (final c in countries.keys)
                        DropdownMenuItem(value: c, child: Text('${countries[c]}  ${tr('country_$c')}')),
                    ],
                    onChanged: (v) => setState(() => _country = v ?? ''),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(flex: 2, child: TextField(controller: _currency, decoration: InputDecoration(labelText: tr('currency')))),
              ]),
              const SizedBox(height: 4),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _sample,
                title: Text(tr('sample_data')),
                onChanged: (v) => setState(() => _sample = v),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : _start,
                child: Padding(padding: const EdgeInsets.all(12), child: Text(tr('start'))),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
