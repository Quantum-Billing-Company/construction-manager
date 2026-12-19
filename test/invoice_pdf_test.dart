import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:construction_manager/models.dart';
import 'package:construction_manager/receipt.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // In the app, Flutter's localizations load the date formats.
  setUpAll(() => initializeDateFormatting());

  // No id and no customer: the PDF is built without touching the database.
  Sale sale(int lines) => Sale(
        date: DateTime(2026, 12, 7, 10, 30),
        subtotal: 100,
        discount: 5,
        tax: 14.25,
        total: 109.25,
        paid: 100,
        note: 'Deliver after 5 pm',
        items: [
          for (var i = 0; i < lines; i++)
            SaleItem(name: 'Item ${i + 1} — قهوة عربية', qty: 2, price: 10, cost: 6),
        ],
      );

  bool isPdf(List<int> b) => latin1.decode(b.sublist(0, 5)) == '%PDF-';

  // The receipt paper is unset in tests, so this is the roll receipt.
  test('A4 invoice and the receipt both build', () async {
    expect(isPdf(await invoiceA4Pdf(sale(3))), isTrue);
    expect(isPdf(await receiptPdf(sale(3))), isTrue);
  });

  test('a progress invoice with retention builds', () async {
    final s = Sale(
      date: DateTime(2026, 12, 7, 10, 30),
      subtotal: 100000,
      tax: 15000,
      total: 115000,
      paid: 50000,
      staffName: 'Eng. Huda',
      partyName: 'Al Noor Real Estate',
      projectName: 'P-0001 Villa Al Nakheel',
      retention: 11500,
      items: [SaleItem(name: 'دفعة إنجاز 25% - Progress payment 25%', qty: 1, price: 100000, cost: 0)],
    );
    expect(s.heldRetention, 11500);
    expect(s.billed, 103500);
    expect(s.due, 53500);
    expect(isPdf(await invoiceA4Pdf(s)), isTrue);
    expect(isPdf(await receiptPdf(s)), isTrue);
    s.retentionReleased = true;
    expect(s.due, 65000, reason: 'released retention is owed too');
  });

  // 120 lines need several pages: MultiPage throws if a row cannot be placed.
  test('A long A4 invoice builds', () async {
    final many = await invoiceA4Pdf(sale(120));
    expect(isPdf(many), isTrue);
    expect(many.length, greaterThan((await invoiceA4Pdf(sale(3))).length));
  });
}
