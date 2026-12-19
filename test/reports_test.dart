import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:construction_manager/app_state.dart';
import 'package:construction_manager/db.dart';
import 'package:construction_manager/models.dart';
import 'package:construction_manager/receipt.dart';
import 'package:construction_manager/reports_data.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Every report runs its SQL against a real SQLite file with a little data.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime.now();
  final from = DateTime(now.year, now.month);
  final to = DateTime(now.year, now.month + 1);

  setUpAll(() async {
    await initializeDateFormatting();
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final f = File(await Db.path());
    if (f.existsSync()) f.deleteSync();
    await app.set('lang', 'en');

    await Db.saveProduct(Product(name: 'Cement bag', category: 'Cement', price: 10, cost: 6, stock: 20, lowStock: 5));
    await Db.saveProduct(Product(name: 'Rebar 12 mm', price: 5, cost: 4, stock: 2, lowStock: 50));
    final ali = await Db.saveParty(Party(kind: 'C', name: 'Ali', phone: '0500000000'));
    final supplier = await Db.saveParty(Party(kind: 'S', name: 'Saudi Readymix'));
    final staff = await Db.saveStaff(Staff(name: 'Sara', commission: 10));
    final day = DateTime(now.year, now.month, 1, 10);
    // Tax inclusive at 15 %: 115 total of which 15 tax; Ali pays 100 and owes 15.
    await Db.saveSale(Sale(
      date: day,
      partyId: ali,
      subtotal: 115,
      tax: 15,
      total: 115,
      paid: 100,
      method: 'card',
      items: [
        SaleItem(productId: 1, name: 'Cement bag', qty: 10, price: 10, cost: 6, staffId: staff, commissionPct: 10),
        SaleItem(productId: 2, name: 'Rebar 12 mm', qty: 3, price: 5, cost: 4),
      ],
    ));
    final voided = await Db.saveSale(Sale(date: day, subtotal: 10, total: 10, paid: 10, items: [
      SaleItem(productId: 1, name: 'Cement bag', qty: 1, price: 10, cost: 6),
    ]));
    await Db.voidSale(voided);
    await Db.saveExpense(Expense(date: day, category: 'Site rent', amount: 50, note: 'Site office'));
    await Db.savePurchase(
        Purchase(date: day, partyId: supplier, total: 40, paid: 30, items: [PurchaseItem(productId: 2, name: 'Rebar 12 mm', qty: 10, cost: 4)]),
        updateCost: false);
  });

  Map<String, String> rows(List<Section> sections) => {
        for (final s in sections)
          for (final r in s.$2) '${s.$1}/${r.$1}': r.$2,
      };

  test('every report builds, with a PDF', () async {
    for (final kind in ['financial_summary', ...reportKinds]) {
      final s = await reportSections(kind, from, to);
      expect(s, isNotEmpty, reason: kind);
      final pdf = await reportPdf(reportTitle(kind, from, to), s);
      expect(latin1.decode(pdf.sublist(0, 5)), '%PDF-', reason: kind);
    }
  });

  test('sales report leaves out voided invoices', () async {
    final r = rows(await reportSections('sales_report', from, to));
    expect(r['${tr('sales')}/${tr('invoices_count')}'], '1');
    expect(r['${tr('sales')}/${tr('due')}'], contains('15'));
    expect(r.keys, contains('${tr('by_method')}/${tr('card')} (1)'));
    expect(r.keys, contains('${tr('by_customer')}/Ali (1)'));
    expect(r['${tr('voided')}/${tr('invoices_count')}'], '1');
  });

  test('profit by product uses sale lines without tax', () async {
    final r = rows(await reportSections('product_profit', from, to));
    // Revenue without tax is 100; cost 60 + 12.
    expect(r['${tr('profit')}/${tr('revenue')}'], contains('100.00'));
    expect(r['${tr('profit')}/${tr('cogs')}'], contains('72.00'));
    expect(r['${tr('profit')}/${tr('gross_profit')}'], contains('28.00'));
    expect(r.keys.any((k) => k.endsWith('Cement bag (10)')), isTrue);
  });

  test('tax, balances, expenses, purchases and stock', () async {
    final tax = rows(await reportSections('tax_report', from, to));
    expect(tax.values, contains(contains('15')));
    final recv = rows(await reportSections('receivables', from, to));
    expect(recv.keys.any((k) => k.contains('Ali · 0500000000')), isTrue);
    final pay = rows(await reportSections('payables', from, to));
    expect(pay.keys.any((k) => k.contains('Saudi Readymix')), isTrue);
    final exp = rows(await reportSections('expense_report', from, to));
    expect(exp.keys.any((k) => k.contains('/Site rent (1)')), isTrue);
    final pur = rows(await reportSections('purchase_report', from, to));
    expect(pur.keys.any((k) => k.contains('Saudi Readymix (1)')), isTrue);
    final inv = rows(await reportSections('inventory_report', from, to));
    expect(inv.keys.any((k) => k.endsWith('/Rebar 12 mm')), isTrue, reason: 'low stock');
  });
}
